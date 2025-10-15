# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Project AirBridge** is a Swift-native, decentralized, peer-to-peer SSH relay framework that enables secure remote connections from iPhone to macOS without VPN configuration or external dependencies.

**Vision**: "Bridge your Apple devices securely through the air" - enabling SSH connections as seamlessly as AirDrop, using QR code-based key exchange and P2P networking.

**Key Goals**:
- 🔒 Secure P2P communication with NAT traversal (STUN + UDP hole punching)
- 📡 QR code-based information sharing (public keys, STUN info, connection details)
- 💻 SSH relay over encrypted tunnel
- 🧱 Zero external dependencies (no VPN/Tailscale/ngrok)
- 🪶 Apple-native (iOS/macOS with SwiftPM)

## Swift 6.2 Requirements

This project **MUST** use Swift 6.2 with full concurrency features:

### Language Mode
- Swift 6.2 language mode with strict concurrency checking enabled
- Complete data-race safety guarantees

### Sendable Conformance
- **All public types must conform to `Sendable` where applicable**
- Value types (structs/enums) should be `Sendable` by default
- Reference types (classes) must use `@unchecked Sendable` with careful documentation OR be actors
- Document any `@unchecked Sendable` usage with thread-safety justification

### Concurrency
- **All APIs must use async/await** (no completion handlers)
- Use actors for state isolation and mutable shared state
- Use structured concurrency (TaskGroup, async let) over unstructured Tasks
- Prefer `MainActor` isolation for UI-related code
- No unsafe thread operations (locks, semaphores) unless absolutely necessary

### Latest Libraries
- Use latest stable versions of:
  - **SwiftNIO** (for networking)
  - **CryptoKit** (for cryptography)
  - **Swift Argument Parser** (for CLI)
- All dependencies must support Swift 6 concurrency

## Development Commands

### Building
```bash
swift build                    # Build all targets
swift build -c release         # Release build
```

### Testing
```bash
swift test                     # Run all tests
swift test --filter <TestName> # Run specific test
swift test --parallel          # Parallel test execution
```

### Cleaning
```bash
swift package clean            # Clean build artifacts
rm -rf .build                  # Deep clean
```

### Xcode
```bash
open Package.swift             # Open in Xcode
```

## Architecture Overview

### Planned Module Structure

The project is designed as a multi-module Swift Package:

```
AirBridge/
├── Sources/
│   ├── AirBridgeCore/       # Session management, QR integration, state machine
│   ├── AirBridgeCrypto/     # Noise Protocol, key generation, E2E encryption
│   ├── AirBridgeTransport/  # STUN, NAT traversal, P2P connection (SwiftNIO)
│   ├── AirBridgeQR/         # QR code generation/parsing (CoreImage, libqrencode)
│   ├── AirBridgeCLI/        # Command-line tool (macOS)
│   └── AirBridgeKit/        # Shared utilities (Bonjour, iCloud, logging)
└── Tests/
```

### Module Responsibilities

**AirBridgeCore**
- Central session management (`BridgeSession`, `AirBridgeManager`)
- State machine: waiting → connecting → connected → closed
- Coordinates crypto, transport, and QR modules
- Actor-based session isolation

**AirBridgeCrypto**
- Noise Protocol Framework implementation (Curve25519 + AES-GCM)
- Key generation and ephemeral session keys
- Encrypt/decrypt operations
- **All crypto/key material must remain isolated in this module**
- Thread-safe key handling with actors

**AirBridgeTransport**
- STUN server communication for NAT traversal
- UDP hole punching for P2P connection
- SwiftNIO-based networking
- Connection state management with actors

**AirBridgeQR**
- QR code generation (CoreImage for iOS, libqrencode for CLI)
- QR code parsing/decoding
- URL scheme: `ssh://user@host?stun=...&pubkey=...`

**AirBridgeCLI**
- Terminal interface using Swift Argument Parser
- Commands: `up`, `connect`, `info`, `stop`
- ANSI QR code rendering

**AirBridgeKit**
- Bonjour/mDNS integration
- iCloud Drive integration (config only)
- Structured logging with OSLog

### Connection Flow

1. Mac runs `airbridge up` → generates QR code with public key + STUN info
2. iPhone scans QR → receives peer information
3. Both peers perform STUN discovery and UDP hole punching
4. Noise Protocol handshake establishes E2E encrypted channel
5. SSH client connects through encrypted tunnel

## Key Design Principles

### Security
- **E2E Encryption**: Noise Protocol with Curve25519 + AES-GCM
- **Ephemeral Keys**: Session keys exist only in memory (never written to disk)
- **No Secrets on Disk**: All sensitive material is volatile
- **Public Info Only in QR**: Only public keys, STUN endpoints, and connection info

### Concurrency
- **Actors Everywhere**: Use actors for all mutable state
- **Structured Concurrency**: Prefer TaskGroup over detached Tasks
- **Sendable by Default**: All types crossing actor boundaries must be Sendable
- **No Global Mutable State**: All state must be actor-isolated

### API Design
- **Async/Await Only**: No completion handlers or callbacks
- **Throwing Functions**: Use `throws` for recoverable errors
- **Strongly Typed**: Leverage Swift's type system for safety
- **Protocol-Oriented**: Define protocols for testability

### Testing
- All modules must have comprehensive unit tests
- Use Swift Testing framework (not XCTest)
- Mock actors for isolation testing
- Test Sendable conformance with `@preconcurrency`

## Code Style

### Naming Conventions
- Types: `PascalCase` (e.g., `BridgeSession`, `CryptoSession`)
- Functions/variables: `camelCase` (e.g., `startHostSession`)
- Actors: `PascalCase` with `Actor` suffix (e.g., `SessionActor`)
- Protocols: `PascalCase`, use `-able` suffix for capabilities (e.g., `Sendable`, `Connectable`)

### Documentation
- All public APIs must have documentation comments (`///`)
- Document thread-safety guarantees
- Document Sendable conformance rationale for complex types
- Include example usage in doc comments

### Error Handling
```swift
// Define specific error types
enum BridgeError: Error, Sendable {
    case connectionFailed(reason: String)
    case cryptoError(underlying: Error)
    case invalidQRCode
}

// Use throwing functions
func startSession() async throws -> BridgeSession
```

### Actor Usage
```swift
// Isolate mutable state
actor SessionManager {
    private var sessions: [UUID: BridgeSession] = [:]

    func addSession(_ session: BridgeSession) {
        sessions[session.id] = session
    }

    func getSession(id: UUID) -> BridgeSession? {
        sessions[id]
    }
}
```

## Security Considerations

- **Never log sensitive data** (keys, decrypted content, session secrets)
- **Validate all QR input** before parsing
- **Rate-limit connection attempts** to prevent DoS
- **Timeout inactive sessions** automatically
- **Verify Noise handshake** before allowing data transfer

## Common Patterns

### Session Lifecycle
```swift
// Host side
let manager = AirBridgeManager()
let qrData = try await manager.startHostSession()
// Display QR code
let session = try await manager.waitForConnection()

// Client side
let qrData = try QRManager.parse(from: scannedString)
let session = try await manager.acceptConnection(from: qrData)
```

### Error Handling
```swift
do {
    let session = try await manager.startSession()
} catch BridgeError.connectionFailed(let reason) {
    print("Connection failed: \(reason)")
} catch {
    print("Unexpected error: \(error)")
}
```

## Important Notes

- This is a v1 implementation focused on core functionality
- Future versions may add: iCloud relay fallback, multi-device support, connection persistence
- The project must remain completely self-contained (no external infrastructure)
- All network communication must be encrypted end-to-end
- QR codes are the primary method for initial key exchange (out-of-band)
