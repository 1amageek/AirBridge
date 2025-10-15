import AirBridgeCore

/// グローバル AirBridge アプリケーション
/// シングルトンマネージャーを提供
@MainActor
public final class AirBridgeApp {
    /// シングルトンインスタンス
    public static let shared = AirBridgeApp()

    /// AirBridge マネージャー
    public let manager = AirBridgeManager()

    /// プライベート初期化
    private init() {}
}
