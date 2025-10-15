import Foundation

/// STUN で取得したエンドポイント情報
/// ホストとポート番号を保持
public struct PeerEndpoint: Codable, Sendable {
    /// ホスト名または IP アドレス（IPv4/IPv6）
    public let host: String

    /// ポート番号（1-65535）
    public let port: UInt16

    /// 初期化
    /// - Parameters:
    ///   - host: ホスト名または IP アドレス
    ///   - port: ポート番号
    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }
}
