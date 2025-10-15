import Foundation
import NIOCore
import NIOPosix
import AirBridgeKit

/// STUN クライアント
/// SwiftNIO DatagramBootstrap でSTUN サーバと通信して公開アドレスを取得
/// ByteBuffer によるゼロコピー最適化
public actor STUNClient {
    /// STUN サーバアドレス
    private let stunServer: String

    /// STUN サーバポート
    private let stunPort: Int

    /// SwiftNIO EventLoopGroup
    private let eventLoopGroup: MultiThreadedEventLoopGroup

    /// 初期化
    /// - Parameters:
    ///   - server: STUN サーバアドレス（デフォルト: Google STUN）
    ///   - port: STUN サーバポート（デフォルト: 19302）
    public init(server: String = "stun.l.google.com", port: Int = 19302) {
        self.stunServer = server
        self.stunPort = port
        self.eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    }

    /// クリーンアップ
    deinit {
        try? eventLoopGroup.syncShutdownGracefully()
    }

    /// 公開アドレスを取得
    /// STUN Binding Request を送信して公開 IP とポートを取得
    /// - Returns: (公開IPアドレス, ポート番号)
    /// - Throws: ネットワークエラーまたはタイムアウト
    public func getPublicAddress() async throws -> (String, UInt16) {
        // STUN Binding Request を構築（ByteBuffer使用）
        let transactionId = (0..<12).map { _ in UInt8.random(in: 0...255) }

        let bootstrap = DatagramBootstrap(group: eventLoopGroup)
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)

        // STUN サーバーに接続
        let serverAddress = try SocketAddress(ipAddress: stunServer, port: stunPort)
        let channel = try await bootstrap.connect(to: serverAddress).get()

        // ByteBufferでSTUN リクエストを構築
        var requestBuffer = channel.allocator.buffer(capacity: 20)
        requestBuffer.writeBytes([
            0x00, 0x01,  // Binding Request
            0x00, 0x00   // Length: 0
        ])
        requestBuffer.writeBytes([0x21, 0x12, 0xA4, 0x42])  // Magic Cookie
        requestBuffer.writeBytes(transactionId)

        // リクエストを送信
        let envelope = AddressedEnvelope(remoteAddress: serverAddress, data: requestBuffer)
        try await channel.writeAndFlush(envelope).get()

        // レスポンスを受信（タイムアウト5秒）
        let result = try await withThrowingTaskGroup(of: (String, UInt16).self) { group in
            group.addTask {
                try await self.receiveSTUNResponse(channel: channel, transactionId: transactionId)
            }

            group.addTask {
                try await Task.sleep(for: .seconds(5))
                throw AirBridgeError.timeout("STUN request")
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }

        // チャンネルをクローズ
        try await channel.close().get()

        return result
    }

    /// STUN レスポンスを受信
    /// - Parameters:
    ///   - channel: チャンネル
    ///   - transactionId: トランザクションID
    /// - Returns: (IPアドレス, ポート番号)
    /// - Throws: 受信エラー
    private func receiveSTUNResponse(channel: Channel, transactionId: [UInt8]) async throws -> (String, UInt16) {
        try await withCheckedThrowingContinuation { continuation in
            let handler = STUNResponseHandler(transactionId: transactionId) { result in
                continuation.resume(with: result)
            }
            _ = channel.pipeline.addHandler(handler)
        }
    }
}

/// STUN レスポンス受信用ChannelHandler
private final class STUNResponseHandler: ChannelInboundHandler, RemovableChannelHandler, @unchecked Sendable {
    typealias InboundIn = AddressedEnvelope<ByteBuffer>

    private let transactionId: [UInt8]
    private let completion: @Sendable (Result<(String, UInt16), Error>) -> Void

    init(transactionId: [UInt8], completion: @escaping @Sendable (Result<(String, UInt16), Error>) -> Void) {
        self.transactionId = transactionId
        self.completion = completion
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let envelope = self.unwrapInboundIn(data)
        var buffer = envelope.data

        do {
            // ByteBufferからSTUNレスポンスをパース
            let (ip, port) = try parseSTUNResponse(buffer: &buffer, transactionId: transactionId)
            context.pipeline.removeHandler(self, promise: nil)
            completion(.success((ip, port)))
        } catch {
            context.pipeline.removeHandler(self, promise: nil)
            completion(.failure(error))
        }
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        context.pipeline.removeHandler(self, promise: nil)
        completion(.failure(AirBridgeError.networkError(error.localizedDescription)))
    }

    /// STUN レスポンスをパース（ByteBufferから直接）
    /// - Parameters:
    ///   - buffer: レスポンスデータのByteBuffer
    ///   - transactionId: トランザクションID
    /// - Returns: (IPアドレス, ポート番号)
    /// - Throws: パースエラー
    private func parseSTUNResponse(buffer: inout ByteBuffer, transactionId: [UInt8]) throws -> (String, UInt16) {
        // STUN レスポンスの最小サイズチェック
        guard buffer.readableBytes >= 20 else {
            throw AirBridgeError.networkError("Invalid STUN response: too short")
        }

        // ヘッダー確認
        guard let messageType = buffer.readInteger(as: UInt16.self) else {
            throw AirBridgeError.networkError("Failed to read message type")
        }
        guard messageType == 0x0101 else {  // Binding Success Response
            throw AirBridgeError.networkError("Invalid STUN response type: \(String(format: "0x%04X", messageType))")
        }

        // 長さフィールドをスキップ
        _ = buffer.readInteger(as: UInt16.self)

        // Magic Cookie確認
        guard let magicCookie = buffer.readInteger(as: UInt32.self), magicCookie == 0x2112A442 else {
            throw AirBridgeError.networkError("Invalid magic cookie")
        }

        // トランザクションID確認
        guard let responseTransactionId = buffer.readBytes(length: 12) else {
            throw AirBridgeError.networkError("Failed to read transaction ID")
        }
        guard responseTransactionId == transactionId else {
            throw AirBridgeError.networkError("Transaction ID mismatch")
        }

        // 属性をパース
        while buffer.readableBytes >= 4 {
            guard let attrType = buffer.readInteger(as: UInt16.self),
                  let attrLength = buffer.readInteger(as: UInt16.self) else {
                break
            }

            // XOR-MAPPED-ADDRESS (0x0020) を探す
            if attrType == 0x0020 {
                guard let attrBytes = buffer.readBytes(length: Int(attrLength)) else {
                    throw AirBridgeError.networkError("Failed to read attribute data")
                }
                return try parseXORMappedAddress(Data(attrBytes))
            }

            // 次の属性へ（4バイトアライメント）
            let paddedLength = (Int(attrLength) + 3) & ~3
            _ = buffer.readBytes(length: paddedLength - Int(attrLength))
        }

        throw AirBridgeError.networkError("XOR-MAPPED-ADDRESS not found in STUN response")
    }

    /// XOR-MAPPED-ADDRESS をパース
    /// - Parameter data: 属性データ
    /// - Returns: (IPアドレス, ポート番号)
    /// - Throws: パースエラー
    private func parseXORMappedAddress(_ data: Data) throws -> (String, UInt16) {
        guard data.count >= 8 else {
            throw AirBridgeError.networkError("Invalid XOR-MAPPED-ADDRESS: too short")
        }

        let family = data[1]
        guard family == 0x01 else {  // IPv4
            throw AirBridgeError.networkError("Only IPv4 is supported")
        }

        // ポートを XOR で復元
        let xPort = (UInt16(data[2]) << 8) | UInt16(data[3])
        let port = xPort ^ 0x2112  // Magic Cookie の上位16ビット

        // IPアドレスを XOR で復元
        let magicCookie: UInt32 = 0x2112A442
        var ipBytes: [UInt8] = [0, 0, 0, 0]
        let magicBytes = [
            UInt8((magicCookie >> 24) & 0xFF),
            UInt8((magicCookie >> 16) & 0xFF),
            UInt8((magicCookie >> 8) & 0xFF),
            UInt8(magicCookie & 0xFF)
        ]

        for i in 0..<4 {
            ipBytes[i] = data[4 + i] ^ magicBytes[i]
        }

        let ipAddress = "\(ipBytes[0]).\(ipBytes[1]).\(ipBytes[2]).\(ipBytes[3])"

        return (ipAddress, port)
    }
}
