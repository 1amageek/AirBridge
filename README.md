# 🪶 AirBridge

> *"Bridge your Apple devices securely through the air."*

[![Swift](https://img.shields.io/badge/Swift-6.2-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20iOS-lightgrey.svg)](https://developer.apple.com)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**AirBridge** is a Swift-native, decentralized, peer-to-peer SSH relay framework that enables secure remote connections from iPhone to macOS without VPN configuration or external dependencies.

## ✨ Features

- 🔒 **Secure P2P Communication** - NAT traversal with STUN + UDP hole punching
- 📡 **QR Code Key Exchange** - Share connection info by scanning a QR code
- 💻 **SSH Relay** - Transparent SSH communication over encrypted tunnel
- 🧱 **Zero External Dependencies** - No VPN, Tailscale, or ngrok required
- 🪶 **Apple-Native** - Built with SwiftPM for iOS and macOS
- ⚡ **Swift 6.2** - Full concurrency support with Sendable conformance
- 🚀 **High Performance** (v1.1) - SwiftNIO + ByteBuffer + optimized crypto

## 🎯 Vision

AirBridge aims to make SSH connections as seamless as AirDrop. Connect your Apple devices securely without worrying about network configuration.

## 🏗️ Architecture

AirBridge is built as a modular Swift Package with the following components:

```
AirBridge/
├── AirBridgeCore         # Session management & orchestration
├── AirBridgeCrypto       # Noise Protocol E2E encryption
├── AirBridgeTransport    # STUN & P2P networking
├── AirBridgeQR           # QR code generation & parsing
├── AirBridgeCLI          # Command-line interface
└── AirBridgeKit          # Shared utilities
```

## 🚀 Quick Start

### Requirements

- Swift 6.2+
- macOS 14+ (for CLI)
- iOS 17+ (for mobile app)

### Installation

#### Clone the repository

```bash
git clone https://github.com/yourusername/AirBridge.git
cd AirBridge
```

#### Build

```bash
swift build
```

#### Run tests

```bash
swift test
```

### Usage (Planned)

**On macOS (Host):**

```bash
# Start host session and display QR code
airbridge up

# This will display:
# ✅ Host session started
# [QR Code]
# Connection URL: airbridge://connect?data=...
```

**On iPhone (Client):**

1. Open AirBridge app
2. Tap "Scan QR Code"
3. Point camera at QR code
4. Connection established automatically

**Connect via SSH:**

```bash
ssh user@localhost -p <forwarded-port>
```

## 📖 Documentation

- [Technical Specification](docs/specification_v1.md) - Complete technical spec
- [Implementation Plan](docs/implementation_plan.md) - Phased development plan
- [CLAUDE.md](CLAUDE.md) - Development guide for Claude Code

## 🛠️ Development

### Building

```bash
swift build                    # Debug build
swift build -c release         # Release build
```

### Testing

```bash
swift test                     # Run all tests
swift test --filter ModuleName # Run specific module tests
```

### Opening in Xcode

```bash
open Package.swift
```

## 🔐 Security

AirBridge uses:

- **Noise Protocol Framework** for E2E encryption (Curve25519 + AES-GCM)
- **Ephemeral session keys** (never written to disk)
- **QR-based out-of-band key exchange**
- **No secrets in QR codes** (public keys only)
- **Replay attack prevention** (v1.1) - Nonce counter with monotonic validation

## ⚡ Performance (v1.1)

### SwiftNIO Integration

Migrated from Network.framework to SwiftNIO for superior UDP performance:

- **DatagramBootstrap**: High-performance UDP channel management
- **ByteBuffer**: Zero-copy data handling with automatic memory management
- **ChannelHandler Pipeline**: Efficient packet processing with modular handlers
- **Optimized Options**:
  - `datagramVectorReadMessageCount`: 30 (batch reading)
  - `recvAllocator`: 65KB fixed-size buffers
  - Hardware offload support (when available)

### Crypto Optimizations

Enhanced AES-GCM implementation with replay protection:

- **Counter-based Nonces**: Deterministic 96-bit counter (vs random)
- **Replay Protection**: Monotonic nonce validation prevents replay attacks
- **UInt96 Type**: Custom type with overflow-safe arithmetic
- **Hardware Acceleration**: Leverages platform crypto (AES-NI, ARMv8 PMULL)

### Benefits

- **Lower Latency**: SwiftNIO's event-driven architecture reduces overhead
- **Higher Throughput**: Zero-copy ByteBuffer eliminates memory allocations
- **Better Security**: Nonce counter prevents replay attacks
- **Resource Efficient**: Reduced CPU usage with hardware acceleration

## 🗺️ Roadmap

### v1.0 (✅ Complete)

- [x] Project setup
- [x] Technical specification
- [x] Implementation plan
- [x] Core modules implementation (6 modules)
- [x] CLI tool (4 commands: up, connect, info, stop)
- [x] Integration testing (83 passing tests)
- [x] Data relay foundation
- [x] Swift 6.2 strict concurrency compliance

### v1.1 (✅ Complete - Performance Optimizations)

- [x] **SwiftNIO Migration**: Replaced Network.framework with SwiftNIO DatagramBootstrap
  - `DatagramBootstrap` for UDP P2P networking
  - `ByteBuffer` for zero-copy data handling
  - `ChannelHandler` pipeline for efficient packet processing
  - Performance options: vector reads, receive buffer optimization
- [x] **Crypto Enhancements**: AES-GCM with nonce counter
  - Counter-based nonce generation (replay attack prevention)
  - UInt96 nonce counter with overflow protection
  - Maintains swift-crypto's hardware acceleration
- [x] **CLI Improvements**: Enhanced ArgumentParser usage
  - Detailed help text with discussion sections
  - Better validation error messages
  - Default subcommand (up) for convenience
  - Version display with optimization info
- [x] **All tests passing** (83 tests)

### v1.2 (Future)

- [ ] iOS app
- [ ] iCloud relay fallback
- [ ] Multi-device support
- [ ] Connection persistence

## 🤝 Contributing

Contributions are welcome! Please read our contributing guidelines before submitting PRs.

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Apple's [swift-nio](https://github.com/apple/swift-nio) for networking
- Apple's [swift-crypto](https://github.com/apple/swift-crypto) for cryptography
- Apple's [swift-argument-parser](https://github.com/apple/swift-argument-parser) for CLI

---

Built with ❤️ using Swift 6.2
