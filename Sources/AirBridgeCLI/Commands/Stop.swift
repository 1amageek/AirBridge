import ArgumentParser
import AirBridgeCore
import AirBridgeKit
import Foundation

/// Stop コマンド
/// セッションを停止
struct Stop: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Stop a session"
    )

    @Argument(help: "Session ID (UUID format)", transform: { sessionIdString in
        // エラーハンドリング改善: ValidationErrorでユーザーフレンドリーに
        guard let uuid = UUID(uuidString: sessionIdString) else {
            throw ValidationError("Invalid session ID format. Expected UUID (e.g., 12345678-1234-1234-1234-123456789ABC)")
        }
        return uuid
    })
    var sessionId: UUID

    func run() async throws {
        let manager = await AirBridgeApp.shared.manager

        // セッション存在確認
        let sessions = await manager.getSessions()
        guard sessions.contains(where: { $0.id == sessionId }) else {
            throw ValidationError("Session not found: \(sessionId)")
        }

        try await manager.stopSession(id: sessionId)
        print("✅ Session stopped: \(sessionId)")
    }
}
