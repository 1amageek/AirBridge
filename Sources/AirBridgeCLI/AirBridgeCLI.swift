import ArgumentParser

/// AirBridge CLI
///
/// コマンドラインインターフェース
@main
struct AirBridgeCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "airbridge",
        abstract: "🪶 Secure P2P SSH relay via QR codes",
        discussion: """
        AirBridge enables secure peer-to-peer SSH connections between Apple devices
        without VPN configuration or external dependencies.

        Key Features:
        • 🔒 End-to-end encryption using Noise Protocol Framework
        • 📡 QR code-based key exchange (scan and connect)
        • 💻 NAT traversal with STUN + UDP hole punching
        • 🧱 Zero external dependencies (no VPN, Tailscale, or ngrok)
        • ⚡ Built with SwiftNIO for high performance

        Typical Workflow:
        1. Host runs: airbridge up
        2. Client scans the displayed QR code
        3. Secure P2P tunnel established
        4. SSH over encrypted connection

        Performance Optimizations (v1.1):
        • SwiftNIO DatagramBootstrap for UDP networking
        • ByteBuffer zero-copy data handling
        • AES-GCM with nonce counter for replay protection
        • Hardware-accelerated cryptography (when available)

        New in v1.2:
        • SSH relay over encrypted P2P tunnel
        • Connection resilience with exponential backoff
        • Session timeout management
        • Automatic SSH relay in up/connect commands

        For detailed help on any command, run:
          airbridge <command> --help
        """,
        version: "1.2.0 (SSH Relay)",
        subcommands: [Up.self, Connect.self, SSHRelayCommand.self, Info.self, Stop.self],
        defaultSubcommand: Up.self
    )
}
