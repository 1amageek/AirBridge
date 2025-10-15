import ArgumentParser
import AirBridgeCore

/// Info コマンド
/// アクティブなセッション一覧を表示
struct Info: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Show active sessions"
    )

    func run() async throws {
        let manager = await AirBridgeApp.shared.manager
        let sessions = await manager.getSessions()

        print("Active sessions: \(sessions.count)")
        for session in sessions {
            print("  - \(session.id): \(session.state)")
        }
    }
}
