import Foundation
import NIOCore
import NIOPosix
import AirBridgeKit

/// P2P 接続
/// SwiftNIO DatagramChannel を使用したピア間の双方向通信
/// ByteBuffer によるゼロコピー最適化
public actor Connection {
    /// 接続先ピアのエンドポイント
    private let peer: PeerEndpoint?

    /// SwiftNIO EventLoopGroup
    private let eventLoopGroup: MultiThreadedEventLoopGroup

    /// SwiftNIO DatagramChannel
    private var channel: Channel?

    /// 受信データバッファ
    private var receiveBuffer: [ByteBuffer] = []

    /// クライアント側コンストラクタ（接続を開始する側）
    /// - Parameter peer: 接続先ピアのエンドポイント
    internal init(peer: PeerEndpoint) {
        self.peer = peer
        self.eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    }

    /// サーバー側コンストラクタ（接続を受け入れる側）
    /// - Parameters:
    ///   - channel: 受け入れた DatagramChannel
    ///   - eventLoopGroup: 既存の EventLoopGroup
    internal init(channel: Channel, eventLoopGroup: MultiThreadedEventLoopGroup) {
        self.peer = nil
        self.channel = channel
        self.eventLoopGroup = eventLoopGroup
    }

    /// 接続を開始（クライアント側）
    /// - Throws: 接続エラー
    internal func connect() async throws {
        guard let peer = peer else {
            throw AirBridgeError.invalidConfiguration("No peer specified")
        }

        let bootstrap = DatagramBootstrap(group: eventLoopGroup)
            // SwiftNIO推奨: ベクトルリード最適化（複数データグラムを一度に読み取り）
            .channelOption(ChannelOptions.datagramVectorReadMessageCount, value: 30)
            // SwiftNIO推奨: 適応型バッファアロケーターでメモリ使用を最適化
            .channelOption(ChannelOptions.recvAllocator, value: AdaptiveRecvByteBufferAllocator())
            // SwiftNIO推奨: 最大メッセージ数を設定して1イベントループで処理する数を制御
            .channelOption(ChannelOptions.maxMessagesPerRead, value: 16)
            // SwiftNIO推奨: ソケットの再利用を許可
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)

        // リモートアドレスに接続
        let socketAddress = try SocketAddress(ipAddress: peer.host, port: Int(peer.port))
        let channel = try await bootstrap.connect(to: socketAddress).get()
        self.channel = channel
    }

    /// データを送信（ByteBuffer使用でゼロコピー）
    /// - Parameter data: 送信するデータ
    /// - Throws: 送信エラー
    public func send(_ data: Data) async throws {
        guard let channel = channel else {
            throw AirBridgeError.networkError("Not connected")
        }

        // SwiftNIO推奨: ByteBufferアロケーターでゼロコピー最適化
        var buffer = channel.allocator.buffer(capacity: data.count)
        buffer.writeBytes(data)

        // AddressedEnvelopeでラップして送信
        guard let remoteAddress = channel.remoteAddress else {
            throw AirBridgeError.networkError("No remote address")
        }
        let envelope = AddressedEnvelope(remoteAddress: remoteAddress, data: buffer)

        // SwiftNIO推奨: writeAndFlushで即座に送信
        // バッチ送信が必要な場合は write() のみを複数回呼んでから flush() を1回実行
        try await channel.writeAndFlush(envelope).get()
    }

    /// データを1回受信（ByteBuffer使用でゼロコピー）
    /// - Returns: 受信したデータ（接続が閉じられた場合は nil）
    /// - Throws: 受信エラー
    public func receiveOnce() async throws -> Data? {
        guard let channel = channel else {
            throw AirBridgeError.networkError("Not connected")
        }

        // チャンネルから直接読み取り
        return try await withCheckedThrowingContinuation { continuation in
            // InboundHandlerを動的に追加
            let handler = ReceiveOnceHandler { result in
                switch result {
                case .success(let data):
                    continuation.resume(returning: data)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }

            _ = channel.pipeline.addHandler(handler)
        }
    }

    /// 接続をクローズ
    public func close() async {
        _ = try? await channel?.close().get()
        try? await eventLoopGroup.shutdownGracefully()
        channel = nil
    }
}

/// 1回限りの受信用ChannelHandler
private final class ReceiveOnceHandler: ChannelInboundHandler, RemovableChannelHandler, @unchecked Sendable {
    typealias InboundIn = AddressedEnvelope<ByteBuffer>

    private let completion: @Sendable (Result<Data?, Error>) -> Void

    init(completion: @escaping @Sendable (Result<Data?, Error>) -> Void) {
        self.completion = completion
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let envelope = self.unwrapInboundIn(data)
        var buffer = envelope.data

        // ByteBufferからDataに変換（readBytesを使用）
        guard let bytes = buffer.readBytes(length: buffer.readableBytes) else {
            completion(.failure(AirBridgeError.networkError("Failed to read buffer")))
            return
        }
        let data = Data(bytes)

        // ハンドラーを削除してクリーンアップ
        context.pipeline.removeHandler(self, promise: nil)
        completion(.success(data))
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        context.pipeline.removeHandler(self, promise: nil)
        completion(.failure(AirBridgeError.networkError(error.localizedDescription)))
    }
}
