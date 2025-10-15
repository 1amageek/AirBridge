import Foundation
import AirBridgeKit

/// P2P コネクタ
/// STUN を使用して候補を収集し、P2P 接続を確立
public actor P2PConnector {
    /// STUN クライアント
    public let stunClient: STUNClient

    /// 初期化
    /// - Parameter stunClient: STUN クライアント（デフォルト: Google STUN）
    public init(stunClient: STUNClient = STUNClient()) {
        self.stunClient = stunClient
    }

    /// STUN で候補を収集
    /// - Returns: 公開エンドポイント情報
    /// - Throws: STUN エラー
    public func gatherCandidates() async throws -> PeerEndpoint {
        let (address, port) = try await stunClient.getPublicAddress()
        return PeerEndpoint(host: address, port: port)
    }

    /// リスニングソケットを開始（ホスト側）
    /// - Returns: 接続リスナー
    /// - Throws: リスナー作成エラー
    public func startListening() async throws -> ConnectionListener {
        return ConnectionListener()
    }

    /// ピアとの接続を確立（クライアント側・UDP hole punching）
    /// - Parameter peer: 接続先ピアのエンドポイント
    /// - Returns: 確立された接続
    /// - Throws: 接続エラー
    public func establishConnection(to peer: PeerEndpoint) async throws -> Connection {
        let connection = Connection(peer: peer)
        try await connection.connect()
        return connection
    }
}
