import ArgumentParser
import AirBridgeCore
import AirBridgeQR
import AirBridgeKit
import Foundation
import Darwin

/// Up コマンド
/// ホストセッションを開始し、QR コードを生成
struct Up: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "up",
        abstract: "Start host session and generate QR code",
        discussion: """
        Starts a host session and generates a QR code for secure P2P connection.

        The host will:
        1. Perform STUN discovery to determine its public IP address
        2. Start listening for incoming P2P connections
        3. Generate a QR code containing connection information
        4. Wait for a client to scan the QR code and establish connection

        The QR code contains:
        - Host's public key (for E2E encryption)
        - Public IP address and port (for NAT traversal)
        - Connection metadata

        All communication is end-to-end encrypted using the Noise Protocol Framework.
        """,
        version: "1.0.0"
    )

    /// ArgumentParser推奨: @OptionGroupで共通オプションを再利用
    @OptionGroup var connectionOptions: ConnectionOptions
    @OptionGroup var timeoutOptions: TimeoutOptions

    @Option(name: .long, help: ArgumentHelp(
        "Automatically start SSH relay after connection.",
        discussion: """
        If specified, starts SSH relay on the given port after client connects.
        Default: disabled (SSH relay must be started manually)
        """,
        valueName: "port"
    ))
    var sshRelay: UInt16?

    func run() async throws {
        let manager = await AirBridgeApp.shared.manager
        let (sessionId, qrData) = try await manager.startHostSession(
            user: connectionOptions.user,
            host: connectionOptions.host
        )
        let qrString = try QRGenerator.generateANSI(from: qrData)

        print("✅ Host session started")
        print(qrString)
        print("\nConnection URL:")
        print(try qrData.toURLString())
        print("\nSession ID: \(sessionId)")
        print("\nWaiting for client connection (timeout: \(Int(timeoutOptions.timeout))s)...")

        let session = try await manager.waitForClientConnection(
            sessionId: sessionId,
            timeout: timeoutOptions.timeout
        )

        print("✅ Client connected!")
        print("Session ID: \(session.id)")
        print("Status: \(session.state)")

        // SSHリレーの自動開始（オプション）
        if let relayPort = sshRelay {
            print("\n🚀 Starting SSH relay on port \(relayPort)...")
            _ = try await manager.startSSHRelay(sessionId: sessionId, localPort: relayPort)

            print("✅ SSH relay started!")
            print("\n📡 Connect with:")
            print("   ssh \(connectionOptions.user)@localhost -p \(relayPort)")
            print("\nPress Ctrl+C to stop...")

            // シグナルハンドリング
            let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
            signalSource.setEventHandler {
                Task {
                    print("\n\n🛑 Stopping session...")
                    try? await manager.stopSession(id: sessionId)
                    print("✅ Session stopped")
                    Darwin.exit(0)
                }
            }
            signal(SIGINT, SIG_IGN)
            signalSource.resume()

            // リレー稼働中は待機
            try await Task.sleep(for: .seconds(.infinity))
        } else {
            print("\nTo start SSH relay:")
            print("   airbridge ssh-relay \(sessionId)")
        }
    }
}
