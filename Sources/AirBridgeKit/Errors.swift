import Foundation

/// AirBridge のエラー型定義
/// 全てのエラーケースを集約
public enum AirBridgeError: Error, Sendable {
    /// 暗号化関連のエラー
    /// - Parameter underlying: 元となる暗号化エラー
    case cryptoError(Error)

    /// ネットワークエラー
    /// - Parameter reason: エラーの理由
    case networkError(String)

    /// 設定が無効
    /// - Parameter reason: 無効な理由
    case invalidConfiguration(String)

    /// 接続失敗
    /// - Parameter reason: 失敗の理由
    case connectionFailed(String)

    /// ハンドシェイク失敗
    /// - Parameter reason: 失敗の理由
    case handshakeFailed(String)

    /// セッションが見つからない
    /// - Parameter sessionId: 見つからなかったセッションID
    case sessionNotFound(UUID)

    /// タイムアウト
    /// - Parameter operation: タイムアウトした操作
    case timeout(String)

    /// QRコードが無効
    /// - Parameter reason: 無効な理由
    case invalidQRCode(String)
}

// MARK: - LocalizedError Conformance

extension AirBridgeError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .cryptoError(let error):
            return "Cryptography error: \(error.localizedDescription)"
        case .networkError(let reason):
            return "Network error: \(reason)"
        case .invalidConfiguration(let reason):
            return "Invalid configuration: \(reason)"
        case .connectionFailed(let reason):
            return "Connection failed: \(reason)"
        case .handshakeFailed(let reason):
            return "Handshake failed: \(reason)"
        case .sessionNotFound(let sessionId):
            return "Session not found: \(sessionId.uuidString)"
        case .timeout(let operation):
            return "Timeout: \(operation)"
        case .invalidQRCode(let reason):
            return "Invalid QR code: \(reason)"
        }
    }
}
