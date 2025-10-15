import Foundation
import NIOCore
import NIOPosix
import AirBridgeKit

/// 接続リスナー（ホスト側）
/// SwiftNIO DatagramBootstrap で接続を受け入れる
/// パフォーマンス最適化オプション適用
public actor ConnectionListener {
    /// SwiftNIO EventLoopGroup
    private let eventLoopGroup: MultiThreadedEventLoopGroup

    /// SwiftNIO DatagramChannel
    private var channel: Channel?

    /// 接続受け入れハンドラー
    private var connectionHandler: ((Channel) -> Void)?

    /// 内部初期化
    internal init() {
        self.eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    }

    /// リスニングを開始
    /// - Parameter port: リスニングするポート番号
    /// - Throws: リスニング開始エラー
    public func start(on port: UInt16) async throws {
        let bootstrap = DatagramBootstrap(group: eventLoopGroup)
            // パフォーマンス最適化
            .channelOption(ChannelOptions.datagramVectorReadMessageCount, value: 30)
            .channelOption(ChannelOptions.recvAllocator, value: FixedSizeRecvByteBufferAllocator(capacity: 65536))
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in
                // ConnectionAcceptHandlerを追加
                channel.pipeline.addHandler(ConnectionAcceptHandler { [weak self] remoteAddress in
                    guard let self = self else { return }
                    Task {
                        await self.handleNewConnection(from: remoteAddress, on: channel)
                    }
                })
            }

        // 指定ポートでバインド
        let channel = try await bootstrap.bind(host: "0.0.0.0", port: Int(port)).get()
        self.channel = channel
    }

    /// 新しい接続を処理
    /// - Parameters:
    ///   - remoteAddress: リモートアドレス
    ///   - channel: チャンネル
    private func handleNewConnection(from remoteAddress: SocketAddress, on channel: Channel) {
        // 接続ハンドラーが設定されている場合、通知
        connectionHandler?(channel)
    }

    /// クライアントからの接続を受け入れ
    /// - Returns: 確立された接続
    /// - Throws: 接続受け入れエラー
    public func acceptConnection() async throws -> Connection {
        guard channel != nil else {
            throw AirBridgeError.networkError("Listener not started")
        }

        return try await withCheckedThrowingContinuation { continuation in
            connectionHandler = { [weak self] channel in
                guard let self = self else { return }
                let connection = Connection(channel: channel, eventLoopGroup: self.eventLoopGroup)
                continuation.resume(returning: connection)
            }
        }
    }

    /// リスナーを停止
    public func stop() async {
        _ = try? await channel?.close().get()
        try? await eventLoopGroup.shutdownGracefully()
        channel = nil
    }
}

/// 接続受け入れ用ChannelHandler
private final class ConnectionAcceptHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = AddressedEnvelope<ByteBuffer>

    private let onNewConnection: @Sendable (SocketAddress) -> Void

    init(onNewConnection: @escaping @Sendable (SocketAddress) -> Void) {
        self.onNewConnection = onNewConnection
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let envelope = self.unwrapInboundIn(data)
        let remoteAddress = envelope.remoteAddress

        // 新しい接続として通知
        onNewConnection(remoteAddress)

        // データを次のハンドラーへ転送
        context.fireChannelRead(data)
    }
}
