# 🛠️ AirBridge v1 実装プラン

> Project AirBridge の段階的実装計画書
> 各フェーズごとの成果物・依存関係・テスト基準を明記

---

## 📋 目次

1. [実装の全体フロー](#実装の全体フロー)
2. [フェーズ0: 環境構築](#フェーズ0-環境構築)
3. [フェーズ1: 基盤モジュール](#フェーズ1-基盤モジュール)
4. [フェーズ2: 暗号化層](#フェーズ2-暗号化層)
5. [フェーズ3: トランスポート層](#フェーズ3-トランスポート層)
6. [フェーズ4: QRコード統合](#フェーズ4-qrコード統合)
7. [フェーズ5: コアロジック](#フェーズ5-コアロジック)
8. [フェーズ6: CLI実装](#フェーズ6-cli実装)
9. [フェーズ7: 統合テスト](#フェーズ7-統合テスト)
10. [フェーズ8: リリース準備](#フェーズ8-リリース準備)

---

## 実装の全体フロー

```
Phase 0: 環境構築
    ↓
Phase 1: 基盤モジュール (AirBridgeKit)
    ↓
Phase 2: 暗号化層 (AirBridgeCrypto)
    ↓
Phase 3: トランスポート層 (AirBridgeTransport)
    ↓
Phase 4: QRコード統合 (AirBridgeQR)
    ↓
Phase 5: コアロジック (AirBridgeCore)
    ↓
Phase 6: CLI実装 (AirBridgeCLI)
    ↓
Phase 7: 統合テスト
    ↓
Phase 8: リリース準備
```

---

## フェーズ0: 環境構築

### 目的
Swift 6.2 対応のマルチモジュールプロジェクト基盤を構築する。

### 成果物
- ✅ `Package.swift` (マルチモジュール構成)
- ✅ ディレクトリ構造
- ✅ 基本的な `.gitignore`
- ✅ `README.md`

### タスク

#### T0.1: Package.swift 作成
```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AirBridge",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "AirBridgeCore", targets: ["AirBridgeCore"]),
        .library(name: "AirBridgeCrypto", targets: ["AirBridgeCrypto"]),
        .library(name: "AirBridgeTransport", targets: ["AirBridgeTransport"]),
        .library(name: "AirBridgeQR", targets: ["AirBridgeQR"]),
        .library(name: "AirBridgeKit", targets: ["AirBridgeKit"]),
        .executable(name: "airbridge", targets: ["AirBridgeCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
    ],
    targets: [
        // Kit: 共通ユーティリティ
        .target(
            name: "AirBridgeKit",
            dependencies: [],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // Crypto: 暗号化
        .target(
            name: "AirBridgeCrypto",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                "AirBridgeKit"
            ],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // Transport: ネットワーク
        .target(
            name: "AirBridgeTransport",
            dependencies: [
                .product(name: "NIO", package: "swift-nio"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                "AirBridgeKit"
            ],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // QR: QRコード生成・パース
        .target(
            name: "AirBridgeQR",
            dependencies: ["AirBridgeKit"],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // Core: セッション管理
        .target(
            name: "AirBridgeCore",
            dependencies: [
                "AirBridgeCrypto",
                "AirBridgeTransport",
                "AirBridgeQR",
                "AirBridgeKit"
            ],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // CLI: コマンドラインツール
        .executableTarget(
            name: "AirBridgeCLI",
            dependencies: [
                "AirBridgeCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),

        // Tests
        .testTarget(name: "AirBridgeKitTests", dependencies: ["AirBridgeKit"]),
        .testTarget(name: "AirBridgeCryptoTests", dependencies: ["AirBridgeCrypto"]),
        .testTarget(name: "AirBridgeTransportTests", dependencies: ["AirBridgeTransport"]),
        .testTarget(name: "AirBridgeQRTests", dependencies: ["AirBridgeQR"]),
        .testTarget(name: "AirBridgeCoreTests", dependencies: ["AirBridgeCore"]),
    ]
)
```

#### T0.2: ディレクトリ構造生成
```bash
mkdir -p Sources/{AirBridgeCore,AirBridgeCrypto,AirBridgeTransport,AirBridgeQR,AirBridgeCLI,AirBridgeKit}
mkdir -p Tests/{AirBridgeCoreTests,AirBridgeCryptoTests,AirBridgeTransportTests,AirBridgeQRTests,AirBridgeKitTests}
```

#### T0.3: 基本ファイル作成
各モジュールに基本構造ファイルを配置:
- `Sources/*/ModuleName.swift` (空のpublic構造体)
- `Tests/*/ModuleNameTests.swift` (基本テスト)

### 完了条件
- ✅ `swift build` が成功
- ✅ `swift test` が実行可能（テストがなくてもOK）
- ✅ Xcode で開ける

---

## フェーズ1: 基盤モジュール

### 目的
全モジュールから使用される共通機能を実装する。

### 成果物
- `AirBridgeKit/Logger.swift`
- `AirBridgeKit/Types.swift`
- `AirBridgeKit/Errors.swift`

### タスク

#### T1.1: ロガー実装
```swift
// Sources/AirBridgeKit/Logger.swift
import OSLog

/// 構造化ロガー（Actor ベース）
public actor Logger {
    private let logger: os.Logger

    public init(subsystem: String, category: String) {
        self.logger = os.Logger(subsystem: subsystem, category: category)
    }

    public func debug(_ message: String) {
        logger.debug("\(message)")
    }

    public func info(_ message: String) {
        logger.info("\(message)")
    }

    public func warning(_ message: String) {
        logger.warning("\(message)")
    }

    public func error(_ message: String) {
        logger.error("\(message)")
    }
}
```

#### T1.2: 共通型定義
```swift
// Sources/AirBridgeKit/Types.swift

/// ピア情報
public struct PeerInfo: Sendable, Codable, Hashable {
    public let id: UUID
    public let name: String
    public let publicKey: Data

    public init(id: UUID, name: String, publicKey: Data) {
        self.id = id
        self.name = name
        self.publicKey = publicKey
    }
}

/// 接続状態
public enum ConnectionState: Sendable {
    case idle
    case discovering
    case connecting
    case connected
    case disconnected
    case failed(Error)
}

// Error を Sendable にするための wrapper
public struct SendableError: Error, Sendable {
    public let message: String

    public init(_ error: Error) {
        self.message = "\(error)"
    }
}
```

#### T1.3: エラー定義
```swift
// Sources/AirBridgeKit/Errors.swift

public enum AirBridgeError: Error, Sendable {
    case invalidConfiguration(String)
    case networkError(String)
    case cryptoError(String)
    case timeout
    case unauthorized
    case unknown(String)
}
```

### 完了条件
- ✅ `swift build` 成功
- ✅ `swift test --filter AirBridgeKitTests` 成功
- ✅ 全型が Sendable に準拠

---

## フェーズ2: 暗号化層

### 目的
Noise Protocol ベースの暗号化セッションを実装する。

### 成果物
- `AirBridgeCrypto/KeyPair.swift`
- `AirBridgeCrypto/CryptoSession.swift`
- `AirBridgeCrypto/NoiseProtocol.swift`

### タスク

#### T2.1: 鍵ペア管理
```swift
// Sources/AirBridgeCrypto/KeyPair.swift
import Crypto

/// 鍵ペア（Curve25519）
public struct KeyPair: Sendable {
    public let publicKey: Data
    internal let privateKey: Curve25519.KeyAgreement.PrivateKey

    public init() {
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        self.privateKey = privateKey
        self.publicKey = privateKey.publicKey.rawRepresentation
    }

    public init(publicKey: Data) throws {
        // 公開鍵のみの場合（相手の鍵を保持）
        self.publicKey = publicKey
        // privateKey は使用しないためダミーを生成
        self.privateKey = Curve25519.KeyAgreement.PrivateKey()
    }
}
```

#### T2.2: Noise Protocol 実装
```swift
// Sources/AirBridgeCrypto/NoiseProtocol.swift
import Crypto

/// Noise Protocol の簡易実装（Noise_XX パターン）
public actor NoiseProtocol {
    private let keyPair: KeyPair
    private var sharedSecret: SymmetricKey?
    private var isInitiator: Bool

    public init(keyPair: KeyPair, isInitiator: Bool) {
        self.keyPair = keyPair
        self.isInitiator = isInitiator
    }

    /// ハンドシェイクメッセージを生成
    public func createHandshakeMessage() async throws -> Data {
        // TODO: Noise XX パターンの実装
        return keyPair.publicKey
    }

    /// ハンドシェイクメッセージを処理
    public func processHandshakeMessage(_ message: Data) async throws {
        // TODO: 鍵交換と共有秘密の生成
        let remotePublicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: message)
        self.sharedSecret = try keyPair.privateKey.sharedSecretFromKeyAgreement(with: remotePublicKey)
    }

    /// ハンドシェイク完了確認
    public func isHandshakeComplete() async -> Bool {
        return sharedSecret != nil
    }
}
```

#### T2.3: 暗号化セッション
```swift
// Sources/AirBridgeCrypto/CryptoSession.swift
import Crypto

/// 暗号化セッション（Actor ベース）
public actor CryptoSession {
    private let noiseProtocol: NoiseProtocol
    private var encryptionKey: SymmetricKey?

    public init(keyPair: KeyPair, isInitiator: Bool) {
        self.noiseProtocol = NoiseProtocol(keyPair: keyPair, isInitiator: isInitiator)
    }

    /// ハンドシェイク開始
    public func beginHandshake() async throws -> Data {
        return try await noiseProtocol.createHandshakeMessage()
    }

    /// ハンドシェイク応答
    public func completeHandshake(_ message: Data) async throws {
        try await noiseProtocol.processHandshakeMessage(message)
    }

    /// データ暗号化
    public func encrypt(_ plaintext: Data) async throws -> Data {
        guard let key = encryptionKey else {
            throw AirBridgeError.cryptoError("Handshake not complete")
        }

        let sealedBox = try AES.GCM.seal(plaintext, using: key)
        return sealedBox.combined!
    }

    /// データ復号化
    public func decrypt(_ ciphertext: Data) async throws -> Data {
        guard let key = encryptionKey else {
            throw AirBridgeError.cryptoError("Handshake not complete")
        }

        let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
        return try AES.GCM.open(sealedBox, using: key)
    }
}
```

### 完了条件
- ✅ 鍵ペア生成が成功
- ✅ ハンドシェイクが相互に完了
- ✅ 暗号化→復号化で元データが復元される
- ✅ 全型が Sendable に準拠

---

## フェーズ3: トランスポート層

### 目的
STUN・UDP ホールパンチング・P2P接続を実装する。

### 成果物
- `AirBridgeTransport/STUNClient.swift`
- `AirBridgeTransport/P2PConnector.swift`
- `AirBridgeTransport/Connection.swift`

### タスク

#### T3.1: STUN クライアント
```swift
// Sources/AirBridgeTransport/STUNClient.swift
import NIOCore
import NIOPosix

/// STUN サーバとの通信
public actor STUNClient {
    private let stunServer: String
    private let stunPort: Int

    public init(server: String = "stun.l.google.com", port: Int = 19302) {
        self.stunServer = server
        self.stunPort = port
    }

    /// 公開アドレスを取得
    public func getPublicAddress() async throws -> (String, UInt16) {
        // TODO: STUN Binding Request の実装
        // 仮実装: ローカルアドレスを返す
        return ("127.0.0.1", 12345)
    }
}
```

#### T3.2: P2P コネクタ
```swift
// Sources/AirBridgeTransport/P2PConnector.swift
import Network

public struct PeerEndpoint: Sendable, Codable {
    public let addresses: [String]
    public let port: UInt16

    public init(addresses: [String], port: UInt16) {
        self.addresses = addresses
        self.port = port
    }
}

public actor P2PConnector {
    private let stunClient: STUNClient

    public init() {
        self.stunClient = STUNClient()
    }

    /// STUN で候補を収集
    public func gatherCandidates() async throws -> PeerEndpoint {
        let (address, port) = try await stunClient.getPublicAddress()
        return PeerEndpoint(addresses: [address], port: port)
    }

    /// ピアとの接続確立
    public func establishConnection(to peer: PeerEndpoint) async throws -> Connection {
        // TODO: UDP ホールパンチングの実装
        let connection = Connection(peer: peer)
        try await connection.connect()
        return connection
    }
}
```

#### T3.3: Connection 実装
```swift
// Sources/AirBridgeTransport/Connection.swift
import Network

public actor Connection {
    private let peer: PeerEndpoint
    private var nwConnection: NWConnection?

    internal init(peer: PeerEndpoint) {
        self.peer = peer
    }

    /// 接続開始
    internal func connect() async throws {
        // TODO: NWConnection での実装
    }

    /// データ送信
    public func send(_ data: Data) async throws {
        // TODO: 実装
    }

    /// データ受信ストリーム
    public func receiveStream() -> AsyncStream<Data> {
        // TODO: 実装
        return AsyncStream { continuation in
            continuation.finish()
        }
    }

    /// 接続クローズ
    public func close() async {
        nwConnection?.cancel()
    }
}
```

### 完了条件
- ✅ STUN で公開アドレス取得成功
- ✅ P2P 接続確立（ローカルネットワークでOK）
- ✅ データ送受信が成功

---

## フェーズ4: QRコード統合

### 目的
接続情報をQRコードにエンコード/デコードする。

### 成果物
- `AirBridgeQR/QRCodeData.swift`
- `AirBridgeQR/QRGenerator.swift`
- `AirBridgeQR/QRParser.swift`

### タスク

#### T4.1: QRCodeData 定義
```swift
// Sources/AirBridgeQR/QRCodeData.swift
import Foundation

public struct QRCodeData: Sendable, Codable {
    public let sessionId: UUID
    public let user: String
    public let host: String
    public let publicKey: Data
    public let endpoint: PeerEndpoint
    public let timestamp: Date

    public init(
        sessionId: UUID,
        user: String,
        host: String,
        publicKey: Data,
        endpoint: PeerEndpoint
    ) {
        self.sessionId = sessionId
        self.user = user
        self.host = host
        self.publicKey = publicKey
        self.endpoint = endpoint
        self.timestamp = Date()
    }

    /// URL形式にエンコード
    public func toURLString() throws -> String {
        let encoder = JSONEncoder()
        let jsonData = try encoder.encode(self)
        let base64 = jsonData.base64EncodedString()
        return "airbridge://connect?data=\(base64)"
    }

    /// URL形式からデコード
    public static func fromURLString(_ urlString: String) throws -> QRCodeData {
        guard let url = URL(string: urlString),
              url.scheme == "airbridge",
              url.host == "connect",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let dataParam = components.queryItems?.first(where: { $0.name == "data" })?.value,
              let jsonData = Data(base64Encoded: dataParam) else {
            throw AirBridgeError.invalidConfiguration("Invalid QR URL")
        }

        let decoder = JSONDecoder()
        return try decoder.decode(QRCodeData.self, from: jsonData)
    }
}
```

#### T4.2: QR生成（ANSI for CLI）
```swift
// Sources/AirBridgeQR/QRGenerator.swift

public struct QRGenerator {
    /// ANSI形式でQRコードを生成（CLI用）
    public static func generateANSI(from data: QRCodeData) throws -> String {
        let urlString = try data.toURLString()

        // TODO: qrencode ライブラリまたは手動実装
        // 仮実装: URL文字列をそのまま返す
        return """
        ┌─────────────────────────────┐
        │  Scan this QR code          │
        │  (ASCII representation)     │
        │                             │
        │  \(urlString.prefix(25))    │
        └─────────────────────────────┘
        """
    }
}
```

#### T4.3: QRパーサー
```swift
// Sources/AirBridgeQR/QRParser.swift

public struct QRParser {
    /// QRコード文字列をパース
    public static func parse(_ string: String) throws -> QRCodeData {
        return try QRCodeData.fromURLString(string)
    }
}
```

### 完了条件
- ✅ QRCodeData ↔ URL 変換が成功
- ✅ エンコード→デコードで元データが復元
- ✅ ANSI QR表示が可能

---

## フェーズ5: コアロジック

### 目的
セッション管理・接続フローを統合する。

### 成果物
- `AirBridgeCore/BridgeSession.swift`
- `AirBridgeCore/AirBridgeManager.swift`

### タスク

#### T5.1: BridgeSession 定義
```swift
// Sources/AirBridgeCore/BridgeSession.swift

public struct BridgeSession: Sendable, Identifiable {
    public enum State: Sendable {
        case waiting
        case connecting
        case connected
        case closed
    }

    public let id: UUID
    public var state: State
    public var peer: PeerInfo?

    public init(id: UUID = UUID()) {
        self.id = id
        self.state = .waiting
    }
}
```

#### T5.2: AirBridgeManager 実装
```swift
// Sources/AirBridgeCore/AirBridgeManager.swift
import AirBridgeCrypto
import AirBridgeTransport
import AirBridgeQR

public actor AirBridgeManager {
    private var sessions: [UUID: BridgeSession] = [:]
    private let connector = P2PConnector()

    public init() {}

    /// ホスト側セッション開始
    public func startHostSession(user: String, host: String) async throws -> QRCodeData {
        let session = BridgeSession()
        sessions[session.id] = session

        // 鍵生成
        let keyPair = KeyPair()

        // STUN候補収集
        let endpoint = try await connector.gatherCandidates()

        // QRコード生成
        let qrData = QRCodeData(
            sessionId: session.id,
            user: user,
            host: host,
            publicKey: keyPair.publicKey,
            endpoint: endpoint
        )

        return qrData
    }

    /// クライアント側接続
    public func acceptConnection(from qr: QRCodeData) async throws -> BridgeSession {
        var session = BridgeSession(id: qr.sessionId)
        session.state = .connecting
        sessions[session.id] = session

        // P2P接続確立
        let connection = try await connector.establishConnection(to: qr.endpoint)

        // 暗号化セッション確立
        let keyPair = KeyPair()
        let cryptoSession = CryptoSession(keyPair: keyPair, isInitiator: true)
        let handshakeMsg = try await cryptoSession.beginHandshake()
        try await connection.send(handshakeMsg)

        session.state = .connected
        sessions[session.id] = session

        return session
    }

    /// セッション一覧
    public func getSessions() async -> [BridgeSession] {
        Array(sessions.values)
    }

    /// セッション停止
    public func stopSession(id: UUID) async throws {
        sessions[id]?.state = .closed
        sessions.removeValue(forKey: id)
    }
}
```

### 完了条件
- ✅ ホスト側でQRコード生成成功
- ✅ クライアント側で接続確立
- ✅ セッション状態が正しく遷移

---

## フェーズ6: CLI実装

### 目的
コマンドラインインターフェースを実装する。

### 成果物
- `AirBridgeCLI/AirBridgeCLI.swift`
- `AirBridgeCLI/Commands/`

### タスク

#### T6.1: メインコマンド
```swift
// Sources/AirBridgeCLI/AirBridgeCLI.swift
import ArgumentParser

@main
struct AirBridgeCLI: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        commandName: "airbridge",
        abstract: "Secure P2P SSH relay via QR codes",
        version: "1.0.0",
        subcommands: [Up.self, Connect.self, Info.self, Stop.self]
    )
}
```

#### T6.2: Up コマンド
```swift
// Sources/AirBridgeCLI/Commands/Up.swift
import ArgumentParser
import AirBridgeCore
import AirBridgeQR

struct Up: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Start host session and generate QR code"
    )

    @Option(name: .shortAndLong, help: "Username")
    var user: String = NSUserName()

    @Option(name: .shortAndLong, help: "Hostname")
    var host: String = ProcessInfo.processInfo.hostName

    func run() async throws {
        let manager = AirBridgeManager()
        let qrData = try await manager.startHostSession(user: user, host: host)
        let qrString = try QRGenerator.generateANSI(from: qrData)

        print("✅ Host session started")
        print(qrString)
        print("\nConnection URL:")
        print(try qrData.toURLString())
    }
}
```

#### T6.3: Connect コマンド
```swift
// Sources/AirBridgeCLI/Commands/Connect.swift
import ArgumentParser
import AirBridgeCore
import AirBridgeQR

struct Connect: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Connect to host using QR code"
    )

    @Argument(help: "QR code URL string")
    var qrURL: String

    func run() async throws {
        let qrData = try QRParser.parse(qrURL)
        let manager = AirBridgeManager()
        let session = try await manager.acceptConnection(from: qrData)

        print("✅ Connected to \(qrData.user)@\(qrData.host)")
        print("Session ID: \(session.id)")
    }
}
```

#### T6.4: Info / Stop コマンド
```swift
// Sources/AirBridgeCLI/Commands/Info.swift
import ArgumentParser
import AirBridgeCore

struct Info: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Show active sessions"
    )

    func run() async throws {
        let manager = AirBridgeManager()
        let sessions = await manager.getSessions()

        print("Active sessions: \(sessions.count)")
        for session in sessions {
            print("  - \(session.id): \(session.state)")
        }
    }
}

struct Stop: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Stop a session"
    )

    @Argument(help: "Session ID")
    var sessionId: UUID

    func run() async throws {
        let manager = AirBridgeManager()
        try await manager.stopSession(id: sessionId)
        print("✅ Session stopped: \(sessionId)")
    }
}
```

### 完了条件
- ✅ `swift run airbridge up` が動作
- ✅ QRコードが表示される
- ✅ `airbridge connect <url>` で接続成功

---

## フェーズ7: 統合テスト

### 目的
E2Eでの動作確認を行う。

### タスク
- T7.1: ローカルでホスト→クライアント接続テスト
- T7.2: 暗号化通信の検証
- T7.3: セッション管理の検証
- T7.4: エラーハンドリングの検証

### 完了条件
- ✅ Mac→Mac でP2P接続成功
- ✅ 暗号化データの送受信成功
- ✅ 異常系でも適切にエラーハンドリング

---

## フェーズ8: リリース準備

### 目的
ドキュメント整備とリリース準備。

### タスク
- T8.1: README.md 更新
- T8.2: API ドキュメント生成
- T8.3: CHANGELOG.md 作成
- T8.4: LICENSE 追加
- T8.5: リリースビルド

### 完了条件
- ✅ ドキュメントが整備されている
- ✅ `swift build -c release` が成功
- ✅ 動作デモが可能

---

## 📊 進捗管理

| フェーズ | 状態 | 開始日 | 完了日 |
|---------|------|--------|--------|
| Phase 0 | ⏸️ Pending | - | - |
| Phase 1 | ⏸️ Pending | - | - |
| Phase 2 | ⏸️ Pending | - | - |
| Phase 3 | ⏸️ Pending | - | - |
| Phase 4 | ⏸️ Pending | - | - |
| Phase 5 | ⏸️ Pending | - | - |
| Phase 6 | ⏸️ Pending | - | - |
| Phase 7 | ⏸️ Pending | - | - |
| Phase 8 | ⏸️ Pending | - | - |

---

## 🔄 依存関係グラフ

```
Kit ──┐
      ├──> Crypto ──┐
      │             ├──> Core ──> CLI
      └──> Transport ┤             ↑
           QR ───────┘             │
                                   └─ (uses all)
```

---

## ✅ まとめ

この実装プランに従うことで、AirBridge v1 を段階的に構築できます。
各フェーズは独立してテスト可能であり、問題の早期発見が可能です。
