import Foundation
import AirBridgeKit

/// AirBridge セッション情報
/// 接続の状態とピア情報を保持
public struct BridgeSession: Sendable {
    /// セッションの一意識別子
    public let id: UUID

    /// 接続先ピアの情報
    public let peerInfo: PeerInfo

    /// 現在の接続状態
    public let state: ConnectionState

    /// 初期化
    /// - Parameters:
    ///   - id: セッションID
    ///   - peerInfo: ピア情報
    ///   - state: 接続状態
    public init(id: UUID, peerInfo: PeerInfo, state: ConnectionState) {
        self.id = id
        self.peerInfo = peerInfo
        self.state = state
    }
}
