import Foundation
import AirBridgeKit

/// セッションタイムアウト管理
/// アイドル状態のセッションを自動的にクローズする
public actor SessionTimeout {
    /// タイムアウト設定
    public struct TimeoutPolicy: Sendable {
        /// アイドルタイムアウト（秒）
        public let idleTimeout: TimeInterval

        /// 絶対タイムアウト（セッション開始からの最大時間、秒）
        public let absoluteTimeout: TimeInterval

        /// ハートビート間隔（秒）
        public let heartbeatInterval: TimeInterval

        /// デフォルトポリシー
        public static let `default` = TimeoutPolicy(
            idleTimeout: 300,      // 5分
            absoluteTimeout: 3600, // 1時間
            heartbeatInterval: 30  // 30秒
        )

        /// 長時間セッション用ポリシー
        public static let extended = TimeoutPolicy(
            idleTimeout: 1800,     // 30分
            absoluteTimeout: 28800, // 8時間
            heartbeatInterval: 60   // 1分
        )

        /// 短時間セッション用ポリシー
        public static let short = TimeoutPolicy(
            idleTimeout: 60,       // 1分
            absoluteTimeout: 600,  // 10分
            heartbeatInterval: 10  // 10秒
        )

        public init(
            idleTimeout: TimeInterval,
            absoluteTimeout: TimeInterval,
            heartbeatInterval: TimeInterval
        ) {
            self.idleTimeout = idleTimeout
            self.absoluteTimeout = absoluteTimeout
            self.heartbeatInterval = heartbeatInterval
        }
    }

    /// タイムアウト状態
    private struct State {
        var sessionStart: Date
        var lastActivity: Date
        var isMonitoring: Bool = false
        var heartbeatTask: Task<Void, Never>?
    }

    private let policy: TimeoutPolicy
    private var state: State
    private let logger = Logger(subsystem: "com.airbridge", category: "Timeout")
    private let onTimeout: @Sendable () async -> Void

    /// 初期化
    /// - Parameters:
    ///   - policy: タイムアウトポリシー
    ///   - onTimeout: タイムアウト時に呼ばれるハンドラー
    public init(
        policy: TimeoutPolicy = .default,
        onTimeout: @escaping @Sendable () async -> Void
    ) {
        self.policy = policy
        self.state = State(sessionStart: Date(), lastActivity: Date())
        self.onTimeout = onTimeout
    }

    /// タイムアウト監視を開始
    public func startMonitoring() {
        guard !state.isMonitoring else { return }

        state.isMonitoring = true
        state.sessionStart = Date()
        state.lastActivity = Date()

        // ハートビートタスクを開始
        state.heartbeatTask = Task { [weak self] in
            await self?.heartbeatLoop()
        }

        Task {
            await logger.info("Session timeout monitoring started")
        }
    }

    /// タイムアウト監視を停止
    public func stopMonitoring() {
        state.isMonitoring = false
        state.heartbeatTask?.cancel()
        state.heartbeatTask = nil

        Task {
            await logger.info("Session timeout monitoring stopped")
        }
    }

    /// アクティビティを記録（タイムアウトをリセット）
    public func recordActivity() {
        state.lastActivity = Date()
    }

    /// ハートビートループ
    private func heartbeatLoop() async {
        while state.isMonitoring {
            do {
                try await Task.sleep(for: .seconds(policy.heartbeatInterval))

                // タイムアウトチェック
                await checkTimeout()
            } catch {
                // タスクがキャンセルされた
                break
            }
        }
    }

    /// タイムアウトをチェック
    private func checkTimeout() async {
        let now = Date()

        // アイドルタイムアウトチェック
        let timeSinceActivity = now.timeIntervalSince(state.lastActivity)
        if timeSinceActivity > policy.idleTimeout {
            await logger.warning("Idle timeout reached (\(timeSinceActivity)s)")
            await triggerTimeout(reason: "Idle timeout")
            return
        }

        // 絶対タイムアウトチェック
        let sessionDuration = now.timeIntervalSince(state.sessionStart)
        if sessionDuration > policy.absoluteTimeout {
            await logger.warning("Absolute timeout reached (\(sessionDuration)s)")
            await triggerTimeout(reason: "Absolute timeout")
            return
        }
    }

    /// タイムアウトをトリガー
    /// - Parameter reason: タイムアウト理由
    private func triggerTimeout(reason: String) async {
        await logger.error("Session timeout: \(reason)")

        stopMonitoring()

        await onTimeout()
    }

    /// セッション統計を取得
    public func getStatistics() -> (
        sessionDuration: TimeInterval,
        timeSinceActivity: TimeInterval,
        remainingIdleTime: TimeInterval,
        remainingAbsoluteTime: TimeInterval
    ) {
        let now = Date()
        let sessionDuration = now.timeIntervalSince(state.sessionStart)
        let timeSinceActivity = now.timeIntervalSince(state.lastActivity)
        let remainingIdleTime = max(0, policy.idleTimeout - timeSinceActivity)
        let remainingAbsoluteTime = max(0, policy.absoluteTimeout - sessionDuration)

        return (sessionDuration, timeSinceActivity, remainingIdleTime, remainingAbsoluteTime)
    }
}
