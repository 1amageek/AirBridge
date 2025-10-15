import ArgumentParser
import AirBridgeCore
import AirBridgeKit
import Foundation
import Darwin

/// SSH Relay コマンド
/// 確立済みのP2P接続上でSSHリレーを開始
struct SSHRelayCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "ssh-relay",
        abstract: "Start SSH relay over established P2P connection",
        discussion: """
        Starts an SSH relay that forwards SSH connections through the encrypted P2P tunnel.

        This command:
        1. Uses an existing P2P session (from 'up' or 'connect' command)
        2. Starts a local SSH relay on the specified port
        3. Forwards all SSH traffic through the encrypted tunnel
        4. Allows you to connect with: ssh user@localhost -p <port>

        Example workflow:
        Host side:
        1. airbridge up
        2. (In another terminal) airbridge ssh-relay --session <session-id>

        Client side:
        1. airbridge connect <qr-url>
        2. (In another terminal) airbridge ssh-relay --session <session-id>
        3. ssh user@localhost -p 2222

        The relay will run until interrupted (Ctrl+C) or the session times out.
        """,
        version: "1.2.0"
    )

    @Argument(help: ArgumentHelp(
        "Session ID to use for SSH relay.",
        discussion: """
        The UUID of an active P2P session.
        Get this from 'airbridge info' or from the output of 'up'/'connect' commands.
        """,
        valueName: "session-id"
    ))
    var sessionId: String

    @Option(name: .shortAndLong, help: ArgumentHelp(
        "Local port for SSH relay.",
        discussion: """
        The local port where the SSH relay will listen.
        Default: 2222

        Connect with: ssh user@localhost -p <port>
        """,
        valueName: "port"
    ))
    var port: UInt16 = 2222

    @Flag(name: .long, help: ArgumentHelp(
        "Enable verbose logging.",
        discussion: "Shows detailed relay activity including data transfer statistics."
    ))
    var verbose: Bool = false

    /// バリデーション
    func validate() throws {
        // Session IDのフォーマット検証
        guard UUID(uuidString: sessionId) != nil else {
            throw ValidationError("Invalid session ID format. Must be a valid UUID.")
        }

        // ポート番号の検証
        guard port >= 1024 else {
            throw ValidationError("Port must be 1024 or higher (privileged ports not allowed)")
        }

        guard port <= 65535 else {
            throw ValidationError("Port must be 65535 or lower")
        }
    }

    func run() async throws {
        guard let sessionUUID = UUID(uuidString: sessionId) else {
            throw ValidationError("Invalid session ID")
        }

        let manager = await AirBridgeApp.shared.manager

        // セッションの存在確認
        let sessions = await manager.getSessions()
        guard let session = sessions.first(where: { $0.id == sessionUUID }) else {
            print("❌ Error: Session not found")
            print("\nAvailable sessions:")
            if sessions.isEmpty {
                print("  (none)")
                print("\nStart a session with:")
                print("  airbridge up        # Host side")
                print("  airbridge connect   # Client side")
            } else {
                for s in sessions {
                    print("  • \(s.id) (\(s.state))")
                }
            }
            throw ExitCode.failure
        }

        // セッションが接続済みか確認
        guard session.state == .connected else {
            print("❌ Error: Session is not connected (state: \(session.state))")
            print("\nSession must be in 'connected' state to start SSH relay.")
            throw ExitCode.failure
        }

        print("🚀 Starting SSH relay...")
        print("Session ID: \(sessionUUID)")
        print("Local port: \(port)")
        if verbose {
            print("Verbose logging: enabled")
        }

        // SSHリレーを開始
        do {
            let relay = try await manager.startSSHRelay(sessionId: sessionUUID, localPort: port)

            print("\n✅ SSH relay started!")
            print("\n📡 You can now connect with:")
            print("   ssh user@localhost -p \(port)")
            print("\nPress Ctrl+C to stop the relay...")

            // シグナルハンドリング（Ctrl+Cで終了）
            let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
            signalSource.setEventHandler {
                Task {
                    print("\n\n🛑 Stopping SSH relay...")
                    try? await manager.stopSSHRelay(sessionId: sessionUUID)
                    print("✅ SSH relay stopped")
                    Darwin.exit(0)
                }
            }
            signal(SIGINT, SIG_IGN)
            signalSource.resume()

            // リレーが動作し続けるように待機
            if verbose {
                // 定期的にステータスを表示
                while true {
                    try await Task.sleep(for: .seconds(10))
                    let state = await relay.getState()
                    print("Status: \(state)")
                }
            } else {
                // 無限待機
                try await Task.sleep(for: .seconds(.infinity))
            }
        } catch let error as AirBridgeError {
            print("\n❌ Error: \(error.localizedDescription)")

            switch error {
            case .sessionNotFound:
                print("\nThe session may have been closed.")
            case .networkError(let message):
                print("\nNetwork error: \(message)")
            case .invalidConfiguration(let message):
                print("\nConfiguration error: \(message)")
            default:
                print("\nCheck session status with: airbridge info")
            }

            throw ExitCode.failure
        }
    }
}
