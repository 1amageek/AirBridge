import Foundation
import CryptoKit
import AirBridgeCrypto
import AirBridgeTransport
import AirBridgeQR
import AirBridgeKit

/// AirBridge マネージャー
/// セッション管理、暗号化通信、P2P 接続のオーケストレーション
public actor AirBridgeManager {
    // セッション管理
    private var sessions: [UUID: BridgeSession] = [:]

    // 暗号化関連の管理
    private var sessionKeys: [UUID: KeyPair] = [:]
    private var cryptoSessions: [UUID: CryptoSession] = [:]
    private var connections: [UUID: Connection] = [:]
    private var listeners: [UUID: ConnectionListener] = [:]

    // SSHリレー管理
    private var sshRelays: [UUID: SSHRelay] = [:]

    private let connector = P2PConnector()
    private let logger = Logger(subsystem: "com.airbridge", category: "Manager")

    /// 初期化
    public init() {}

    /// ホスト側セッション開始
    /// - Parameters:
    ///   - user: ユーザー名
    ///   - host: ホスト名
    /// - Returns: (セッションID, QR コードデータ)
    /// - Throws: セッション開始エラー
    public func startHostSession(user: String, host: String) async throws -> (UUID, QRCodeData) {
        let sessionId = UUID()
        let keyPair = KeyPair()

        // セッション作成
        let session = BridgeSession(
            id: sessionId,
            peerInfo: PeerInfo(peerId: sessionId, publicKey: keyPair.publicKey, timestamp: Date()),
            state: .idle
        )

        // セッションIDと紐づけて保存
        sessions[sessionId] = session
        sessionKeys[sessionId] = keyPair

        await logger.info("Starting host session: \(sessionId)")

        // ステップ1: リスニング開始して実際のポート番号を取得
        let listener = try await connector.startListening()

        // STUN で公開IPアドレスを取得
        let (publicIP, _) = try await connector.stunClient.getPublicAddress()

        // リスニング開始（ポート番号を指定せずランダムポートを使用）
        // 実際のアプリケーションでは、確定したポート番号を取得する必要がある
        // ここでは簡易実装として、固定ポート19302を使用
        let listeningPort: UInt16 = 19302
        try await listener.start(on: listeningPort)
        listeners[sessionId] = listener

        // ステップ2: 確定したポート番号でエンドポイントを作成
        let endpoint = PeerEndpoint(host: publicIP, port: listeningPort)

        // ステップ3: QRコード生成（実際のリスニングポートを含める）
        let qrData = QRCodeData(
            peerInfo: PeerInfo(peerId: sessionId, publicKey: keyPair.publicKey, timestamp: Date()),
            endpoint: endpoint
        )

        return (sessionId, qrData)
    }

    /// ホスト側でクライアント接続を待機
    /// - Parameters:
    ///   - sessionId: セッションID
    ///   - timeout: タイムアウト（秒）
    /// - Returns: 接続されたセッション
    /// - Throws: 接続待機エラー
    public func waitForClientConnection(sessionId: UUID, timeout: TimeInterval = 300) async throws -> BridgeSession {
        guard let keyPair = sessionKeys[sessionId],
              var session = sessions[sessionId],
              let listener = listeners[sessionId] else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        session = BridgeSession(id: session.id, peerInfo: session.peerInfo, state: .connecting)
        sessions[sessionId] = session

        await logger.info("Waiting for client connection: \(sessionId)")

        // タイムアウト付きで接続を待つ（リスニングは既に開始済み）
        let connection = try await withThrowingTaskGroup(of: Connection.self) { group in
            group.addTask {
                try await listener.acceptConnection()
            }

            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw AirBridgeError.timeout("Client connection")
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }

        connections[sessionId] = connection
        await logger.info("Client connected: \(sessionId)")

        // Noise ハンドシェイク（ホストは Responder）
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .responder)

        // クライアントからの最初のメッセージを受信
        guard let clientHandshake = try await connection.receiveOnce() else {
            throw AirBridgeError.handshakeFailed("Failed to receive handshake")
        }

        // ハンドシェイク処理
        _ = try await noiseProtocol.processHandshakeMessage(clientHandshake)

        // レスポンスを送信
        let responseHandshake = try await noiseProtocol.createHandshakeMessage()
        try await connection.send(responseHandshake)

        // 暗号化キーを派生
        let sendKey = try await noiseProtocol.deriveSendKey()
        let receiveKey = try await noiseProtocol.deriveReceiveKey()

        let finalCryptoSession = CryptoSession(sendKey: sendKey, receiveKey: receiveKey)
        cryptoSessions[sessionId] = finalCryptoSession

        session = BridgeSession(id: session.id, peerInfo: session.peerInfo, state: .connected)
        sessions[sessionId] = session

        await logger.info("Handshake completed: \(sessionId)")

        return session
    }

    /// クライアント側接続
    /// - Parameters:
    ///   - qr: QR コードデータ
    ///   - timeout: タイムアウト（秒）
    /// - Returns: 接続されたセッション
    /// - Throws: 接続エラー
    public func acceptConnection(from qr: QRCodeData, timeout: TimeInterval = 60) async throws -> BridgeSession {
        let sessionId = qr.peerInfo.peerId
        var session = BridgeSession(
            id: sessionId,
            peerInfo: qr.peerInfo,
            state: .connecting
        )
        sessions[sessionId] = session

        await logger.info("Connecting to host: \(sessionId)")

        // P2P接続確立（タイムアウト付き）
        let connection = try await withThrowingTaskGroup(of: Connection.self) { group in
            group.addTask {
                try await self.connector.establishConnection(to: qr.endpoint)
            }

            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw AirBridgeError.timeout("Connection")
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }

        connections[sessionId] = connection

        // 暗号化セッション確立（クライアントは Initiator）
        // QRコードからホストの公開鍵を取得して事前共有
        let keyPair = KeyPair()
        sessionKeys[sessionId] = keyPair

        let noiseProtocol = NoiseProtocol(
            keyPair: keyPair,
            role: .initiator(remotePublicKey: qr.peerInfo.publicKey)
        )

        // ハンドシェイク開始（自分の公開鍵を送信）
        let handshakeMsg = try await noiseProtocol.createHandshakeMessage()
        try await connection.send(handshakeMsg)

        // ホストからのレスポンス（ホストの公開鍵）を待つ
        guard let hostResponse = try await connection.receiveOnce() else {
            throw AirBridgeError.handshakeFailed("Failed to receive handshake response")
        }

        // ホストの公開鍵を検証して共有秘密を計算
        // processHandshakeMessage() 内でQRコードの公開鍵と一致するか検証される
        _ = try await noiseProtocol.processHandshakeMessage(hostResponse)

        // 暗号化キーを派生
        let sendKey = try await noiseProtocol.deriveSendKey()
        let receiveKey = try await noiseProtocol.deriveReceiveKey()

        let cryptoSession = CryptoSession(sendKey: sendKey, receiveKey: receiveKey)
        cryptoSessions[sessionId] = cryptoSession

        session = BridgeSession(id: session.id, peerInfo: session.peerInfo, state: .connected)
        sessions[sessionId] = session

        await logger.info("Connection established: \(sessionId)")

        return session
    }

    /// データ送信（暗号化）
    /// - Parameters:
    ///   - data: 送信するデータ
    ///   - sessionId: セッションID
    /// - Throws: 送信エラー
    public func send(_ data: Data, sessionId: UUID) async throws {
        guard let cryptoSession = cryptoSessions[sessionId],
              let connection = connections[sessionId] else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        let encrypted = try await cryptoSession.encrypt(data)
        try await connection.send(encrypted)
    }

    /// データ受信（復号化）
    /// - Parameter sessionId: セッションID
    /// - Returns: 受信したデータ
    /// - Throws: 受信エラー
    public func receive(sessionId: UUID) async throws -> Data {
        guard let cryptoSession = cryptoSessions[sessionId],
              let connection = connections[sessionId] else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        guard let encrypted = try await connection.receiveOnce() else {
            throw AirBridgeError.networkError("Connection closed")
        }

        return try await cryptoSession.decrypt(encrypted)
    }

    /// セッション一覧を取得
    /// - Returns: セッションの配列
    public func getSessions() async -> [BridgeSession] {
        Array(sessions.values)
    }

    /// セッション停止
    /// - Parameter id: セッションID
    /// - Throws: 停止エラー
    public func stopSession(id: UUID) async throws {
        await logger.info("Stopping session: \(id)")

        // SSHリレーを停止
        if let relay = sshRelays[id] {
            await relay.stop()
            sshRelays.removeValue(forKey: id)
        }

        if let connection = connections[id] {
            await connection.close()
        }

        if let listener = listeners[id] {
            await listener.stop()
        }

        var session = sessions[id]
        session = session.map { BridgeSession(id: $0.id, peerInfo: $0.peerInfo, state: .closed) }
        sessions[id] = session

        sessionKeys.removeValue(forKey: id)
        cryptoSessions.removeValue(forKey: id)
        connections.removeValue(forKey: id)
        listeners.removeValue(forKey: id)
    }

    // MARK: - SSH Relay

    /// SSHリレーを開始（クライアント側）
    /// ローカルポートでSSH接続を受け付け、P2P暗号化トンネル経由でリモートSSHサーバーへリレーする
    /// - Parameters:
    ///   - sessionId: セッションID
    ///   - localPort: ローカルリスニングポート（デフォルト: 2222）
    /// - Returns: SSHRelayインスタンス
    /// - Throws: リレー開始エラー
    public func startSSHRelay(sessionId: UUID, localPort: UInt16 = 2222) async throws -> SSHRelay {
        guard sessions[sessionId] != nil,
              cryptoSessions[sessionId] != nil,
              connections[sessionId] != nil else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        await logger.info("Starting SSH relay for session: \(sessionId) on port \(localPort)")

        // SSHRelayインスタンスを作成
        let relay = SSHRelay(
            sessionId: sessionId,
            tunnelSendHandler: { [weak self] data in
                guard let self = self else { return }
                try await self.send(data, sessionId: sessionId)
            },
            tunnelReceiveHandler: { [weak self] in
                guard let self = self else { return nil }
                return try await self.receive(sessionId: sessionId)
            }
        )

        // リレーを開始
        try await relay.startListening(on: localPort)

        // 保存
        sshRelays[sessionId] = relay

        await logger.info("SSH relay started on localhost:\(localPort)")

        return relay
    }

    /// SSHリレーを停止
    /// - Parameter sessionId: セッションID
    /// - Throws: セッションが見つからない場合
    public func stopSSHRelay(sessionId: UUID) async throws {
        guard let relay = sshRelays[sessionId] else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        await logger.info("Stopping SSH relay for session: \(sessionId)")

        await relay.stop()
        sshRelays.removeValue(forKey: sessionId)

        await logger.info("SSH relay stopped")
    }

    // MARK: - Data Relay

    /// 双方向データリレーを開始
    /// 暗号化されたP2P接続上でデータをリレーする基盤機能
    /// - Parameters:
    ///   - sessionId: セッションID
    ///   - handler: 受信したデータを処理するハンドラー（返り値は送信するデータ）
    /// - Throws: リレーエラー
    public func startDataRelay(
        sessionId: UUID,
        handler: @escaping @Sendable (Data) async throws -> Data?
    ) async throws {
        guard sessions[sessionId] != nil else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        await logger.info("Starting data relay for session: \(sessionId)")

        // データ受信ループ
        while true {
            do {
                // データ受信
                guard let receivedData = try await receiveData(sessionId: sessionId) else {
                    await logger.info("Connection closed for session: \(sessionId)")
                    break
                }

                await logger.debug("Received \(receivedData.count) bytes")

                // ハンドラーで処理
                if let responseData = try await handler(receivedData) {
                    await logger.debug("Sending \(responseData.count) bytes")
                    try await send(responseData, sessionId: sessionId)
                }
            } catch {
                await logger.error("Relay error: \(error.localizedDescription)")
                throw error
            }
        }
    }

    /// データを受信（内部使用）
    /// - Parameter sessionId: セッションID
    /// - Returns: 受信したデータ（接続が閉じられた場合は nil）
    private func receiveData(sessionId: UUID) async throws -> Data? {
        guard let cryptoSession = cryptoSessions[sessionId],
              let connection = connections[sessionId] else {
            throw AirBridgeError.sessionNotFound(sessionId)
        }

        guard let encrypted = try await connection.receiveOnce() else {
            return nil
        }

        return try await cryptoSession.decrypt(encrypted)
    }
}
