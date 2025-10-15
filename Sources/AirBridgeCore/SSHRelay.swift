import Foundation
import Network
import AirBridgeKit

/// SSH接続のリレー処理を担当
/// P2P暗号化トンネル経由でSSH接続をローカルポートにリレーする
///
/// **重要**: このSSHRelayは1つのSSH接続のみをサポートします。
/// 1 P2Pセッション = 1 SSH接続
/// 複数のSSH接続が必要な場合は、複数のP2Pセッションを確立してください。
public actor SSHRelay {
    /// リレー状態
    public enum State: Sendable, Equatable {
        case idle
        case listening(port: UInt16)
        case relaying
        case closed
    }

    /// 現在の状態
    private(set) var state: State = .idle

    /// ローカルリスナー（クライアントからの接続を受け付ける）
    private var listener: NWListener?

    /// リスニング中のポート番号（状態復元用）
    private var listeningPort: UInt16?

    /// 現在リレー中のクライアント接続（1つのみ）
    private var activeClientConnection: NWConnection?

    /// リレータスク（キャンセル用）
    private var relayTask: Task<Void, Never>?

    /// ロガー
    private let logger = Logger(subsystem: "com.airbridge", category: "SSHRelay")

    /// セッションID（トラッキング用）
    private let sessionId: UUID

    /// データリレーハンドラー（暗号化トンネルへの送受信）
    private let tunnelSendHandler: @Sendable (Data) async throws -> Void
    private let tunnelReceiveHandler: @Sendable () async throws -> Data?

    /// 初期化
    /// - Parameters:
    ///   - sessionId: セッションID
    ///   - tunnelSendHandler: 暗号化トンネルへのデータ送信ハンドラー
    ///   - tunnelReceiveHandler: 暗号化トンネルからのデータ受信ハンドラー
    public init(
        sessionId: UUID,
        tunnelSendHandler: @escaping @Sendable (Data) async throws -> Void,
        tunnelReceiveHandler: @escaping @Sendable () async throws -> Data?
    ) {
        self.sessionId = sessionId
        self.tunnelSendHandler = tunnelSendHandler
        self.tunnelReceiveHandler = tunnelReceiveHandler
    }

    /// ローカルポートでリスニングを開始
    /// クライアントからの接続を受け付け、リモートSSHサーバーへリレーする
    /// - Parameter localPort: ローカルリスニングポート（デフォルト: 2222）
    /// - Throws: リスニング開始エラー
    public func startListening(on localPort: UInt16 = 2222) async throws {
        guard state == .idle else {
            throw AirBridgeError.invalidConfiguration("Relay already started")
        }

        await logger.info("Starting SSH relay on port \(localPort)")

        // NWListenerを作成
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true

        guard let listener = try? NWListener(using: params, on: NWEndpoint.Port(integerLiteral: localPort)) else {
            throw AirBridgeError.networkError("Failed to create listener on port \(localPort)")
        }

        self.listener = listener

        // 新しい接続を処理
        listener.newConnectionHandler = { [weak self] connection in
            Task {
                await self?.handleNewConnection(connection)
            }
        }

        // リスナーを開始
        listener.start(queue: .global())

        listeningPort = localPort
        state = .listening(port: localPort)
        await logger.info("SSH relay listening on port \(localPort)")
    }

    /// 新しいクライアント接続を処理
    /// - Parameter clientConnection: クライアントからの接続
    private func handleNewConnection(_ clientConnection: NWConnection) async {
        // 既に接続がある場合は拒否（1接続のみサポート）
        if activeClientConnection != nil {
            await logger.warning("Rejecting new connection - already relaying an active connection")
            clientConnection.cancel()
            return
        }

        let connectionId = UUID()
        await logger.info("New SSH client connection: \(connectionId)")

        // 接続を開始
        clientConnection.start(queue: .global())
        activeClientConnection = clientConnection

        // トンネル経由でリモートSSHサーバーへリレー開始
        await startRelay(clientConnection: clientConnection, connectionId: connectionId)
    }

    /// クライアントとリモートSSH間のデータリレーを開始
    /// - Parameters:
    ///   - clientConnection: クライアント接続
    ///   - connectionId: 接続ID
    private func startRelay(clientConnection: NWConnection, connectionId: UUID) async {
        state = .relaying

        // 双方向リレータスクを起動
        relayTask = Task {
            await withTaskGroup(of: Void.self) { group in
                // クライアント → トンネル → リモートSSH
                group.addTask {
                    await self.relayClientToTunnel(clientConnection: clientConnection, connectionId: connectionId)
                }

                // リモートSSH → トンネル → クライアント
                group.addTask {
                    await self.relayTunnelToClient(clientConnection: clientConnection, connectionId: connectionId)
                }

                // いずれかが終了したら全てキャンセル
                await group.next()
                group.cancelAll()
            }

            await self.logger.info("Relay ended for connection: \(connectionId)")

            // リレー終了後のクリーンアップ
            await self.cleanupConnection()
        }

        await relayTask?.value
    }

    /// 接続のクリーンアップ
    private func cleanupConnection() async {
        if let connection = activeClientConnection {
            connection.cancel()
            activeClientConnection = nil
        }

        // listeningに戻る（新しい接続を受け付ける）
        if listener != nil, let port = listeningPort {
            state = .listening(port: port)
            await logger.info("Connection closed, ready for new connection on port \(port)")
        }
    }

    /// クライアント → トンネルへのデータリレー
    /// - Parameters:
    ///   - clientConnection: クライアント接続
    ///   - connectionId: 接続ID
    private func relayClientToTunnel(clientConnection: NWConnection, connectionId: UUID) async {
        while true {
            do {
                // クライアントからデータを受信
                guard let data = try await receiveFromClient(clientConnection) else {
                    await logger.info("Client closed connection: \(connectionId)")
                    break
                }

                await logger.debug("Client → Tunnel: \(data.count) bytes")

                // トンネル経由でリモートSSHへ送信
                try await tunnelSendHandler(data)
            } catch {
                await logger.error("Relay error (client → tunnel): \(error.localizedDescription)")
                break
            }
        }
    }

    /// トンネル → クライアントへのデータリレー
    /// - Parameters:
    ///   - clientConnection: クライアント接続
    ///   - connectionId: 接続ID
    private func relayTunnelToClient(clientConnection: NWConnection, connectionId: UUID) async {
        while true {
            do {
                // トンネルからデータを受信
                guard let data = try await tunnelReceiveHandler() else {
                    await logger.info("Tunnel closed: \(connectionId)")
                    break
                }

                await logger.debug("Tunnel → Client: \(data.count) bytes")

                // クライアントへ送信
                try await sendToClient(clientConnection, data: data)
            } catch {
                await logger.error("Relay error (tunnel → client): \(error.localizedDescription)")
                break
            }
        }
    }

    /// クライアントからデータを受信
    /// - Parameter connection: クライアント接続
    /// - Returns: 受信したデータ（接続が閉じられた場合はnil）
    private func receiveFromClient(_ connection: NWConnection) async throws -> Data? {
        return try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                if let error = error {
                    continuation.resume(throwing: AirBridgeError.networkError(error.localizedDescription))
                    return
                }

                if isComplete {
                    continuation.resume(returning: nil)
                    return
                }

                continuation.resume(returning: data)
            }
        }
    }

    /// クライアントへデータを送信
    /// - Parameters:
    ///   - connection: クライアント接続
    ///   - data: 送信データ
    private func sendToClient(_ connection: NWConnection, data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error = error {
                    continuation.resume(throwing: AirBridgeError.networkError(error.localizedDescription))
                } else {
                    continuation.resume()
                }
            })
        }
    }

    /// リレーを停止
    public func stop() async {
        await logger.info("Stopping SSH relay")

        // リレータスクをキャンセル
        relayTask?.cancel()
        relayTask = nil

        // アクティブな接続をクローズ
        if let connection = activeClientConnection {
            connection.cancel()
            activeClientConnection = nil
            await logger.debug("Closed active client connection")
        }

        // リスナーを停止
        listener?.cancel()
        listener = nil

        state = .closed
        await logger.info("SSH relay stopped")
    }

    /// 現在の状態を取得
    public func getState() -> State {
        return state
    }
}
