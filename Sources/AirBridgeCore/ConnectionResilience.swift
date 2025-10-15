import Foundation
import AirBridgeKit

/// 接続の復元力を提供
/// リトライ、再接続、エラーリカバリーを管理
public actor ConnectionResilience {
    /// リトライ設定
    public struct RetryPolicy: Sendable {
        /// 最大リトライ回数
        public let maxRetries: Int

        /// 初期バックオフ時間（秒）
        public let initialBackoff: TimeInterval

        /// 最大バックオフ時間（秒）
        public let maxBackoff: TimeInterval

        /// バックオフ乗数
        public let backoffMultiplier: Double

        /// デフォルトポリシー
        public static let `default` = RetryPolicy(
            maxRetries: 5,
            initialBackoff: 1.0,
            maxBackoff: 30.0,
            backoffMultiplier: 2.0
        )

        /// アグレッシブポリシー（素早いリトライ）
        public static let aggressive = RetryPolicy(
            maxRetries: 10,
            initialBackoff: 0.5,
            maxBackoff: 10.0,
            backoffMultiplier: 1.5
        )

        /// コンサバティブポリシー（ゆっくりリトライ）
        public static let conservative = RetryPolicy(
            maxRetries: 3,
            initialBackoff: 5.0,
            maxBackoff: 60.0,
            backoffMultiplier: 3.0
        )

        public init(
            maxRetries: Int,
            initialBackoff: TimeInterval,
            maxBackoff: TimeInterval,
            backoffMultiplier: Double
        ) {
            self.maxRetries = maxRetries
            self.initialBackoff = initialBackoff
            self.maxBackoff = maxBackoff
            self.backoffMultiplier = backoffMultiplier
        }
    }

    /// リトライ状態
    private struct RetryState {
        var attempt: Int = 0
        var lastError: Error?
        var isRetrying: Bool = false
    }

    private let policy: RetryPolicy
    private var state = RetryState()
    private let logger = Logger(subsystem: "com.airbridge", category: "Resilience")

    /// 初期化
    /// - Parameter policy: リトライポリシー
    public init(policy: RetryPolicy = .default) {
        self.policy = policy
    }

    /// Exponential backoffでリトライ実行
    /// - Parameter operation: リトライする非同期操作
    /// - Returns: 操作の結果
    /// - Throws: 最大リトライ回数後のエラー
    public func withRetry<T>(
        _ operation: @Sendable @escaping () async throws -> T
    ) async throws -> T {
        state.attempt = 0
        state.isRetrying = false

        while true {
            do {
                let result = try await operation()

                // 成功した場合はリセット
                if state.attempt > 0 {
                    await logger.info("Operation succeeded after \(state.attempt) retries")
                }
                state = RetryState()

                return result
            } catch {
                state.attempt += 1
                state.lastError = error

                // 最大リトライ回数に達したか確認
                guard state.attempt <= policy.maxRetries else {
                    await logger.error("Max retries (\(policy.maxRetries)) reached")
                    throw AirBridgeError.connectionFailed(
                        "Failed after \(policy.maxRetries) retries: \(error.localizedDescription)"
                    )
                }

                // バックオフ時間を計算
                let backoff = calculateBackoff(attempt: state.attempt)

                await logger.warning("Operation failed (attempt \(state.attempt)/\(policy.maxRetries)), retrying in \(backoff)s: \(error.localizedDescription)")

                state.isRetrying = true

                // バックオフ待機
                try await Task.sleep(for: .seconds(backoff))

                state.isRetrying = false
            }
        }
    }

    /// Exponential backoff時間を計算
    /// - Parameter attempt: 現在の試行回数
    /// - Returns: バックオフ時間（秒）
    private func calculateBackoff(attempt: Int) -> TimeInterval {
        let exponential = policy.initialBackoff * pow(policy.backoffMultiplier, Double(attempt - 1))
        return min(exponential, policy.maxBackoff)
    }

    /// 現在のリトライ状態を取得
    public func getRetryState() -> (attempt: Int, isRetrying: Bool, lastError: Error?) {
        return (state.attempt, state.isRetrying, state.lastError)
    }

    /// リトライ状態をリセット
    public func reset() {
        state = RetryState()
    }
}

/// タイムアウト付き操作のヘルパー
public func withTimeout<T: Sendable>(
    _ timeout: TimeInterval,
    operation: @Sendable @escaping () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }

        group.addTask {
            try await Task.sleep(for: .seconds(timeout))
            throw AirBridgeError.timeout("Operation timed out after \(timeout)s")
        }

        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
