# 🪶 Project AirBridge v1 技術仕様書（改訂版・正式版）

> *"Bridge your Apple devices securely through the air."*
> Swift-native, decentralized, peer-to-peer SSH relay framework.

---

## 🎯 1. 目的（Purpose）

**Project AirBridge** は、「iPhone から macOS への安全でシームレスなリモート接続を、VPN設定や外部依存なしで可能にする」ことを目的としています。

Apple エコシステム（iCloud / Bonjour / CoreImage）を活用し、ユーザーが **QRコードをスキャンするだけで端末間が直接接続される**、次世代のセキュア通信基盤を Swift で実現します。

---

## 🚀 2. 達成目標（Goals）

AirBridge v1 の最終成果は、以下の状態を満たすことです。

| #      | 目標              | 詳細説明                                |
| ------ | --------------- | ----------------------------------- |
| **G1** | 🔒 安全なピアツーピア通信  | NAT越えを含むP2P接続を、STUN＋UDPホールパンチングで実現。 |
| **G2** | 📡 QRコードによる情報共有 | 公開鍵・STUN情報・接続先をQRコードでエンコード／デコード。    |
| **G3** | 💻 SSH通信の中継     | 暗号化トンネル上でSSH通信を透過的に実行可能にする。         |
| **G4** | 🧱 外部依存ゼロ       | VPN/Tailscale/ngrok等に依存しない完全自立構造。   |
| **G5** | 🪶 Appleネイティブ   | SwiftPMで構築され、iOS/macOS両対応のコード構成。    |
| **G6** | 🧩 再利用性         | 暗号・通信・QRモジュールが他プロジェクトにも再利用可能。       |

---

## 🧠 3. ビジョン

AirBridge は、

> 「AirDropのように自然にSSHが繋がる世界」を目指します。

Apple製デバイス同士がネットワーク環境に依存せず、セキュアな暗号チャネルを自動形成し、プログラマやエンジニアが"設定を意識せず"リモート操作できる未来を構築します。

---

## 🏗️ 4. システム構成概要

```
+----------------------+            +----------------------+
| iPhone (Client)      |            | Mac (Host)           |
|----------------------|            |----------------------|
| AirBridgeMobile      |  ← QR →    | AirBridgeCLI         |
| STUN / Noise / SSH   |   NAT越え  | STUN / Noise / SSH   |
|                      |  E2E暗号化 |                      |
+----------------------+            +----------------------+
```

### 接続手順

1️⃣ Mac上で `airbridge up` → QRコード生成
2️⃣ iPhoneがQRをスキャン → 公開鍵／STUN情報受信
3️⃣ ピア発見・鍵交換 → E2E暗号化チャネル確立
4️⃣ SSHクライアントが `ssh://user@host` に接続

---

## 🧩 5. モジュール構成（SPMパッケージ構造）

```
AirBridge/
├── Package.swift
├── Sources/
│   ├── AirBridgeCore/
│   ├── AirBridgeCrypto/
│   ├── AirBridgeTransport/
│   ├── AirBridgeQR/
│   ├── AirBridgeCLI/
│   └── AirBridgeKit/
└── Tests/
    ├── AirBridgeCoreTests/
    ├── AirBridgeCryptoTests/
    ├── AirBridgeTransportTests/
    └── AirBridgeQRTests/
```

---

## ⚙️ 6. 各モジュール仕様詳細

### 6.1 AirBridgeCore

**目的:** セッション管理・QR統合・状態遷移制御。
**責務:** 鍵生成・ピア情報保持・トンネル初期化。

```swift
/// セッション状態を表す
public struct BridgeSession: Sendable, Identifiable {
    public enum State: Sendable {
        case waiting, connecting, connected, closed
    }
    public let id: UUID
    public var state: State
    public var peer: PeerInfo?
}

/// AirBridge のメイン管理クラス（Actor ベース）
public actor AirBridgeManager {
    /// ホスト側セッションを開始し、QRコードデータを生成
    public func startHostSession(user: String, host: String) async throws -> QRCodeData

    /// ホスト側でクライアントからの接続を待機（タイムアウト付き）
    public func waitForClientConnection(sessionId: UUID, timeout: TimeInterval) async throws -> BridgeSession

    /// クライアント側からQRコードを使って接続（タイムアウト付き）
    public func acceptConnection(from qr: QRCodeData, timeout: TimeInterval) async throws -> BridgeSession

    /// 暗号化してデータを送信
    public func send(_ data: Data, sessionId: UUID) async throws

    /// データを受信して復号化
    public func receive(sessionId: UUID) async throws -> Data

    /// セッション一覧取得
    public func getSessions() async -> [BridgeSession]

    /// セッション停止
    public func stopSession(id: UUID) async throws
}
```

---

### 6.2 AirBridgeCrypto

**目的:** 鍵生成、Noiseプロトコルによる暗号化、復号化。
**方式:** Curve25519 / AES-GCM / SHA256。
**特徴:** 鍵はセッション単位（揮発的）、公開鍵のみ共有。

```swift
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
}

/// Noise Protocol XX パターン実装
public actor NoiseProtocol {
    /// ハンドシェイクメッセージを生成
    public func createHandshakeMessage() async throws -> Data

    /// ハンドシェイクメッセージを処理
    public func processHandshakeMessage(_ message: Data) async throws

    /// ハンドシェイク完了確認
    public func isHandshakeComplete() async -> Bool

    /// HKDF による暗号化キーの派生
    public func deriveEncryptionKey() async throws -> SymmetricKey

    /// 送信用キーの派生
    public func deriveSendKey() async throws -> SymmetricKey

    /// 受信用キーの派生
    public func deriveReceiveKey() async throws -> SymmetricKey
}

/// 暗号化セッション（Actor ベース）
public actor CryptoSession {
    public init(keyPair: KeyPair, isInitiator: Bool)

    /// Noise ハンドシェイクを開始
    public func beginHandshake() async throws -> Data

    /// ハンドシェイクを完了（自動的に暗号化キーを派生）
    public func completeHandshake(_ message: Data) async throws

    /// データを暗号化（AES-GCM）
    public func encrypt(_ message: Data) async throws -> Data

    /// データを復号化（AES-GCM）
    public func decrypt(_ ciphertext: Data) async throws -> Data

    /// ハンドシェイク完了済みか
    public func isHandshakeComplete() async -> Bool
}
```

---

### 6.3 AirBridgeTransport

**目的:** NAT越えおよびソケット通信。
**実装:** STUNによる候補収集、UDPホールパンチング、NWConnection fallback。

```swift
import Network

/// ピアのエンドポイント情報
public struct PeerEndpoint: Sendable, Codable {
    public let addresses: [String]  // STUN で取得した公開アドレス
    public let port: UInt16

    public init(addresses: [String], port: UInt16) {
        self.addresses = addresses
        self.port = port
    }
}

/// STUN クライアント
public actor STUNClient {
    public init(server: String, port: Int)

    /// STUN Binding Request を送信し、公開アドレスを取得
    public func getPublicAddress() async throws -> (String, UInt16)
}

/// P2P接続を確立するコネクタ（Actor ベース）
public actor P2PConnector {
    /// STUN サーバを使って候補を収集
    public func gatherCandidates() async throws -> PeerEndpoint

    /// リスニングソケットを開始
    public func startListening() async throws -> ConnectionListener

    /// ピアとの接続を確立（UDP hole punching）
    public func establishConnection(to peer: PeerEndpoint) async throws -> Connection
}

/// 接続リスナー（ホスト側）
public actor ConnectionListener {
    /// クライアントからの接続を受け入れ
    public func acceptConnection() async throws -> Connection
}

/// 確立された接続
public actor Connection {
    /// データ送信
    public func send(_ data: Data) async throws

    /// データを1回受信
    public func receiveOnce() async throws -> Data?

    /// 接続クローズ
    public func close() async
}
```

---

### 6.4 AirBridgeQR

**目的:** 接続情報の可視化と受け渡し。
**仕様:** `ssh://` URL拡張形式で情報を格納。
**利用:** CLIではANSI出力／iOSではCoreImage出力。

```swift
import Foundation

/// QRコードに含める接続情報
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

    /// URL形式にエンコード（Base64）
    public func toURLString() throws -> String

    /// URL形式からデコード
    public static func fromURLString(_ urlString: String) throws -> QRCodeData
}

/// QRコード生成・パース管理
public enum QRCodeFormat {
    case ansi       // CLI用（ANSI文字列）
    case image      // iOS用（CGImage）
}

public struct QRGenerator {
    /// ANSI形式でQRコードを生成（CLI用）
    public static func generateANSI(from data: QRCodeData) throws -> String

    /// CoreImage形式でQRコードを生成（iOS用）
    public static func generateImage(from data: QRCodeData) throws -> CGImage
}

public struct QRParser {
    /// QRコード文字列をパース
    public static func parse(_ string: String) throws -> QRCodeData
}
```

---

### 6.5 AirBridgeCLI

**目的:** ターミナル操作用インターフェース。

**コマンド:**
- `airbridge up [--user USER] [--host HOST]` … ホスト側QR生成＋接続待機
- `airbridge connect <qr-url>` … クライアント接続
- `airbridge info` … セッション情報表示
- `airbridge stop [session-id]` … セッション停止

**使用例:**
```bash
# ホスト側（Mac）
$ airbridge up
✅ Host session started
[QR Code ASCII Art]
Connection URL: airbridge://connect?data=...
Waiting for client connection...

# クライアント側（iPhone/Mac）
$ airbridge connect "airbridge://connect?data=..."
✅ Connected to user@hostname
Session ID: 12345678-1234-1234-1234-123456789012
```

```swift
import ArgumentParser

@main
struct AirBridgeCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "airbridge",
        abstract: "🪶 Secure P2P SSH relay via QR codes",
        version: "1.0.0",
        subcommands: [Up.self, Connect.self, Info.self, Stop.self]
    )
}
```

---

### 6.6 AirBridgeKit

**目的:** 共通ユーティリティ（Bonjour / iCloud統合 / ログ）。
**使用技術:** `Network.framework`, `OSLog`.

```swift
import OSLog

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
    case failed(SendableError)
}

/// Sendable なエラーラッパー
public struct SendableError: Error, Sendable {
    public let message: String

    public init(_ error: Error) {
        self.message = "\(error)"
    }
}

/// AirBridge エラー
public enum AirBridgeError: Error, Sendable {
    case invalidConfiguration(String)
    case networkError(String)
    case cryptoError(String)
    case timeout
    case unauthorized
    case unknown(String)
}

/// 構造化ロガー（Actor ベース）
public actor Logger {
    private let logger: os.Logger

    public init(subsystem: String, category: String) {
        self.logger = os.Logger(subsystem: subsystem, category: category)
    }

    public func debug(_ message: String)
    public func info(_ message: String)
    public func warning(_ message: String)
    public func error(_ message: String)
}
```

---

## 🔐 7. セキュリティ要件

| 項目      | 内容                                             |
| ------- | ---------------------------------------------- |
| 暗号化     | Noise Protocol Framework（AES-GCM）              |
| 鍵寿命     | 1セッション（揮発性）                                    |
| 公開情報    | QRコードに含むのは `pubkey`, `stun`, `user`, `host` のみ |
| 機密保持    | 鍵・チャネル情報はディスク書き込み禁止                            |
| トンネル保護  | 双方向E2E暗号化、鍵交換完了後のみ通信有効                         |
| Apple連携 | iCloud Drive は設定ファイルのみに使用可能                    |

---

## 🧪 8. テスト項目

| 種類    | テスト内容                                          |
| ----- | ---------------------------------------------- |
| 単体テスト | 各モジュールAPIの入出力確認                                |
| 統合テスト | `startHostSession` → `acceptConnection` のE2E実行 |
| 暗号テスト | 暗号化／復号の相互一致                                    |
| QRテスト | `generate` と `parse` の対称性確認                    |
| 負荷テスト | 連続セッション接続（100回）での安定性確認                         |

---

## 🧱 9. 完成条件（v1.0 完全実装基準）

### 機能要件
- ✅ QRコードを介したP2P鍵交換が成立する
- ✅ STUN Binding Request/Response の完全実装
- ✅ UDP hole punching でNAT越え接続成功
- ✅ 異なるネットワーク間での接続確立
- ✅ Noise Protocol（XX pattern）完全実装（HKDF鍵派生含む）
- ✅ 双方向E2Eハンドシェイク成功
- ✅ 暗号化データの送受信成功
- ✅ SSHトンネル上での通信確立

### セキュリティ要件
- ✅ 秘密鍵はメモリ上のみ（ディスクに書き込まない）
- ✅ セッション終了時に鍵を完全破棄
- ✅ QRコードに機密情報を含めない（公開鍵・エンドポイント情報のみ）

### CLI要件
- ✅ `airbridge up` でホスト起動＋QR表示＋接続待機
- ✅ `airbridge connect` でクライアント接続
- ✅ `airbridge info` でセッション一覧表示
- ✅ `airbridge stop` でセッション終了
- ✅ タイムアウト・エラーハンドリング完備

### 技術要件
- ✅ SPM構成がmacOS/iOSでビルド通過
- ✅ 全パブリック型が Sendable に準拠
- ✅ Swift 6.2 厳格並行性チェックで警告ゼロ
- ✅ 全モジュールに単体テスト実装
- ✅ E2E統合テスト成功

---

## 🧩 10. 技術スタック

| 分野   | 技術                                      |
| ---- | --------------------------------------- |
| 言語   | Swift 6.2（厳格並行性チェック有効）                  |
| 暗号   | CryptoKit, Noise Protocol (SwiftNIO SSH) |
| 通信   | SwiftNIO / Network.framework            |
| QR生成 | CoreImage (iOS), ANSI rendering (CLI)   |
| ビルド  | Swift Package Manager                   |
| CLI  | Swift Argument Parser                   |
| テスト  | Swift Testing                           |

---

## 🧭 11. 開発ポリシー

- すべてのAPIは async/await 構文で記述する。
- 可変状態は Actor で分離する。
- 暗号・鍵素材は `AirBridgeCrypto` 以外のモジュールから直接アクセス禁止。
- 全パブリック型は Sendable に準拠する。
- ドキュメントコメント（`///`）をすべてのPublic APIに付与。
- SwiftLint・swift-format に準拠。

---

## ✅ 12. まとめ

> AirBridge v1 は、Appleプラットフォーム上で **VPNや外部サーバを必要としないSSH接続基盤** を QRコードとP2P通信で実現する。

この仕様書は、開発・レビュー・リリース管理の基準文書として使用します。
