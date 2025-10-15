import Foundation

// MARK: - PeerInfo

/// P2P 接続におけるピア情報
/// QRコード経由で共有され、接続確立に使用される
public struct PeerInfo: Hashable, Codable, Sendable {
    /// ピアの一意識別子
    public let peerId: UUID

    /// Curve25519 公開鍵（32バイト）
    public let publicKey: Data

    /// QRコード生成時のタイムスタンプ
    public let timestamp: Date

    /// 初期化
    /// - Parameters:
    ///   - peerId: ピアの一意識別子
    ///   - publicKey: Curve25519 公開鍵（32バイト）
    ///   - timestamp: タイムスタンプ
    public init(peerId: UUID, publicKey: Data, timestamp: Date) {
        self.peerId = peerId
        self.publicKey = publicKey
        self.timestamp = timestamp
    }

    // Hashable conformance - peerId で識別
    public func hash(into hasher: inout Hasher) {
        hasher.combine(peerId)
    }

    public static func == (lhs: PeerInfo, rhs: PeerInfo) -> Bool {
        lhs.peerId == rhs.peerId
    }
}

// MARK: - ConnectionState

/// 接続状態を表す列挙型
public enum ConnectionState: String, Codable, Sendable, Equatable {
    /// アイドル状態（接続待機中）
    case idle

    /// 接続中（ハンドシェイク実行中）
    case connecting

    /// 接続完了
    case connected

    /// 接続失敗
    case failed

    /// 接続終了
    case closed
}

// MARK: - SendableError

/// Error を Sendable にするためのラッパー型
/// Actor 境界を越えてエラーを送信する際に使用
public struct SendableError: Error, Sendable {
    /// エラーメッセージ
    public let localizedDescription: String

    /// Error からの初期化
    /// - Parameter error: ラップする元のエラー
    public init(_ error: Error) {
        self.localizedDescription = error.localizedDescription
    }
}
