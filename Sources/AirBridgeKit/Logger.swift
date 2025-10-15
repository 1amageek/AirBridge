import OSLog

/// 構造化ロガー（Actor ベース）
/// OSLog を使用した構造化ログ出力
public actor Logger {
    private let logger: os.Logger

    /// 初期化
    /// - Parameters:
    ///   - subsystem: サブシステム名（例: "com.airbridge"）
    ///   - category: カテゴリ名（例: "Manager"）
    public init(subsystem: String, category: String) {
        self.logger = os.Logger(subsystem: subsystem, category: category)
    }

    /// デバッグレベルログ
    /// - Parameter message: ログメッセージ
    public func debug(_ message: String) {
        logger.debug("\(message)")
    }

    /// 情報レベルログ
    /// - Parameter message: ログメッセージ
    public func info(_ message: String) {
        logger.info("\(message)")
    }

    /// 警告レベルログ
    /// - Parameter message: ログメッセージ
    public func warning(_ message: String) {
        logger.warning("\(message)")
    }

    /// エラーレベルログ
    /// - Parameter message: ログメッセージ
    public func error(_ message: String) {
        logger.error("\(message)")
    }
}
