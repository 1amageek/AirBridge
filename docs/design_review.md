# 🔍 AirBridge v1 設計レビュー

> 実装プランと技術仕様書のロジック検証・矛盾点の洗い出し

---

## ✅ 概要

AirBridge v1 の設計を詳細にレビューし、以下の観点で検証しました：

1. **アーキテクチャ・モジュール依存関係**
2. **暗号化フローの論理的一貫性**
3. **トランスポート層の設計**
4. **QRコードデータフロー**
5. **セッション管理ロジック**

---

## ⚠️ 発見された問題点と推奨事項

### 🔴 重大な問題

#### 1. **暗号化キーの管理に矛盾**

**問題:**
- `AirBridgeCore/AirBridgeManager.swift` (T5.2) で、ホスト側が `KeyPair()` を生成するが、**その鍵ペアを保持していない**
- QRコード生成後、`keyPair` が破棄され、クライアントから接続を受けた際に秘密鍵が存在しない
- ホスト側は自分の秘密鍵でハンドシェイクを完了できない

**現在のコード (問題あり):**
```swift
public func startHostSession(user: String, host: String) async throws -> QRCodeData {
    let session = BridgeSession()
    sessions[session.id] = session

    let keyPair = KeyPair()  // ⚠️ ここで生成
    let endpoint = try await connector.gatherCandidates()

    let qrData = QRCodeData(
        sessionId: session.id,
        user: user,
        host: host,
        publicKey: keyPair.publicKey,  // 公開鍵をQRに含める
        endpoint: endpoint
    )

    return qrData
    // ⚠️ keyPair が破棄される！秘密鍵が失われる
}
```

**影響:**
- ホスト側でクライアントからのハンドシェイクメッセージを受信しても、対応する秘密鍵がないため暗号化セッションを確立できない
- これは **プロトコル全体が機能しない** 致命的な欠陥

**推奨修正:**
```swift
public actor AirBridgeManager {
    private var sessions: [UUID: BridgeSession] = [:]
    private var sessionKeys: [UUID: KeyPair] = [:]  // ✅ 鍵を保持
    private let connector = P2PConnector()

    public func startHostSession(user: String, host: String) async throws -> QRCodeData {
        let session = BridgeSession()
        let keyPair = KeyPair()

        // ✅ セッションIDと紐づけて鍵を保存
        sessions[session.id] = session
        sessionKeys[session.id] = keyPair

        let endpoint = try await connector.gatherCandidates()

        let qrData = QRCodeData(
            sessionId: session.id,
            user: user,
            host: host,
            publicKey: keyPair.publicKey,
            endpoint: endpoint
        )

        return qrData
    }

    /// ✅ ホスト側で接続を待ち受けるメソッドを追加
    public func waitForConnection(sessionId: UUID) async throws -> BridgeSession {
        guard let keyPair = sessionKeys[sessionId],
              var session = sessions[sessionId] else {
            throw AirBridgeError.invalidConfiguration("Session not found")
        }

        session.state = .connecting

        // クライアントからの接続を待つ
        // TODO: 接続リスナーの実装

        session.state = .connected
        sessions[sessionId] = session

        return session
    }
}
```

---

#### 2. **Noise Protocol の実装が不完全**

**問題:**
- `NoiseProtocol` (T2.2) の実装が簡易版すぎて、実際の Noise XX パターンを実現できない
- `sharedSecret` を直接 ECDH で生成しているが、Noise Protocol は複数ラウンドのハンドシェイクと複数の鍵から派生した暗号化キーを使用する
- `CryptoSession` (T2.3) で `encryptionKey` を設定する処理が **存在しない**

**現在のコード (問題あり):**
```swift
public actor CryptoSession {
    private let noiseProtocol: NoiseProtocol
    private var encryptionKey: SymmetricKey?  // ⚠️ 設定される場所がない

    public func encrypt(_ plaintext: Data) async throws -> Data {
        guard let key = encryptionKey else {  // ⚠️ 常にnil
            throw AirBridgeError.cryptoError("Handshake not complete")
        }
        // ...
    }
}
```

**推奨修正:**
```swift
public actor CryptoSession {
    private let noiseProtocol: NoiseProtocol
    private var encryptionKey: SymmetricKey?

    /// ハンドシェイク応答
    public func completeHandshake(_ message: Data) async throws {
        try await noiseProtocol.processHandshakeMessage(message)

        // ✅ ハンドシェイク完了後に暗号化キーを派生
        if await noiseProtocol.isHandshakeComplete() {
            self.encryptionKey = await noiseProtocol.deriveEncryptionKey()
        }
    }
}

// NoiseProtocol に追加
public actor NoiseProtocol {
    // ...

    /// ✅ 共有秘密から暗号化キーを派生
    public func deriveEncryptionKey() -> SymmetricKey? {
        guard let secret = sharedSecret else { return nil }
        // HKDF で鍵を派生
        let symmetricKey = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data("AirBridge-Encryption".utf8),
            outputByteCount: 32
        )
        return symmetricKey
    }
}
```

**または:**
既存の Noise Protocol 実装ライブラリを使用することを強く推奨します：
- [swift-noise](https://github.com/airgap-it/swift-noise) など

---

#### 3. **双方向通信の欠如**

**問題:**
- 仕様書では「双方向E2E暗号化」とあるが、実装プランには **ホスト側がクライアントからの接続を受け付ける処理** が存在しない
- `acceptConnection` はクライアント側の処理のみ
- ホスト側は QR を生成した後、何もしない

**推奨修正:**
```swift
// ✅ ホスト側の接続待機処理を追加
public actor AirBridgeManager {
    private var pendingSessions: [UUID: (KeyPair, PeerEndpoint)] = [:]

    public func startHostSession(...) async throws -> QRCodeData {
        // ... 既存の処理

        // ✅ 接続待機情報を保存
        pendingSessions[session.id] = (keyPair, endpoint)

        return qrData
    }

    /// ✅ ホスト側: クライアントからの接続を待機
    public func waitForClientConnection(sessionId: UUID) async throws -> BridgeSession {
        guard let (keyPair, hostEndpoint) = pendingSessions[sessionId],
              var session = sessions[sessionId] else {
            throw AirBridgeError.invalidConfiguration("Session not found")
        }

        session.state = .connecting

        // リスニングソケットを開く
        let listener = try await connector.startListening(on: hostEndpoint.port)

        // クライアントからの接続を待つ
        let connection = try await listener.acceptConnection()

        // 暗号化ハンドシェイク（ホストは Responder）
        let cryptoSession = CryptoSession(keyPair: keyPair, isInitiator: false)
        let clientHandshake = try await connection.receive()
        try await cryptoSession.completeHandshake(clientHandshake)

        let responseHandshake = try await cryptoSession.beginHandshake()
        try await connection.send(responseHandshake)

        session.state = .connected
        sessions[sessionId] = session
        pendingSessions.removeValue(forKey: sessionId)

        return session
    }
}
```

---

### 🟡 中程度の問題

#### 4. **QR コードに含まれる情報の不整合**

**問題:**
- 仕様書では「`pubkey`, `stun`, `user`, `host`」とあるが、実装プランでは `PeerEndpoint` 全体を含めている
- `PeerEndpoint` には `addresses` (複数) と `port` があり、QR コードのサイズが大きくなりすぎる可能性
- QR コードは情報量に制限があるため、最小限の情報に絞るべき

**推奨:**
```swift
public struct QRCodeData: Sendable, Codable {
    public let sessionId: UUID
    public let user: String
    public let host: String
    public let publicKey: String  // ✅ Base64エンコード
    public let stunAddress: String  // ✅ 単一のアドレス
    public let port: UInt16
    public let timestamp: Date
}
```

---

#### 5. **`BridgeSession` に `crypto` フィールドがあるが使用されていない**

**問題:**
- 仕様書の `BridgeSession` には `crypto: CryptoSession?` があるが、実装プランでは設定・使用されていない
- `CryptoSession` は Actor なので `Sendable` ではなく、struct に含めることができない

**推奨修正案1: Actorの参照を保持**
```swift
public struct BridgeSession: Sendable, Identifiable {
    public let id: UUID
    public var state: State
    public var peer: PeerInfo?
    // ⚠️ Actor は Sendable だが、値型に含めるのは推奨されない
}

// ✅ AirBridgeManager 側で CryptoSession を管理
public actor AirBridgeManager {
    private var sessions: [UUID: BridgeSession] = [:]
    private var cryptoSessions: [UUID: CryptoSession] = [:]
    private var connections: [UUID: Connection] = [:]
}
```

**推奨修正案2: 仕様書を修正**
```swift
// 仕様書を以下に修正
public struct BridgeSession: Sendable {
    public let id: UUID
    public var state: State
    public var peer: PeerInfo?
    // crypto フィールドを削除
}
```

---

#### 6. **`ConnectionState` の `failed(Error)` が Sendable 違反**

**問題:**
- `Error` 型は `Sendable` ではない
- `ConnectionState` を `Sendable` にするには `SendableError` を使う必要がある

**推奨修正:**
```swift
public enum ConnectionState: Sendable {
    case idle
    case discovering
    case connecting
    case connected
    case disconnected
    case failed(SendableError)  // ✅ SendableError を使用
}
```

---

### 🟢 軽微な問題・改善提案

#### 7. **`KeyPair` の設計問題**

**問題:**
```swift
public init(publicKey: Data) throws {
    self.publicKey = publicKey
    // ⚠️ privateKey は使用しないためダミーを生成
    self.privateKey = Curve25519.KeyAgreement.PrivateKey()
}
```
- 「公開鍵のみ」の `KeyPair` を作るためにダミーの秘密鍵を生成するのは不適切
- セキュリティリスク（不要な鍵が生成される）

**推奨修正:**
```swift
// ✅ 自分の鍵と相手の鍵を分離
public struct OwnKeyPair: Sendable {
    public let publicKey: Data
    internal let privateKey: Curve25519.KeyAgreement.PrivateKey

    public init() {
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        self.privateKey = privateKey
        self.publicKey = privateKey.publicKey.rawRepresentation
    }
}

public struct PeerPublicKey: Sendable {
    public let publicKey: Data

    public init(publicKey: Data) {
        self.publicKey = publicKey
    }
}
```

---

#### 8. **STUN 実装の TODO が多すぎる**

**問題:**
- `STUNClient.getPublicAddress()` が仮実装で `("127.0.0.1", 12345)` を返す
- P2P 接続の核心部分が未実装

**推奨:**
- STUN プロトコルの実装は複雑なので、既存ライブラリの使用を検討
- または、最初は同一ネットワーク内での接続（Bonjour）から始める

---

#### 9. **セッション管理の並行性問題**

**問題:**
- `AirBridgeManager` は Actor だが、複数のセッションを同時に管理する際の競合が考慮されていない
- 例: 同じ `sessionId` で複数回 `acceptConnection` が呼ばれた場合

**推奨:**
```swift
public actor AirBridgeManager {
    private var sessions: [UUID: BridgeSession] = [:]
    private var activeConnections: Set<UUID> = [:]  // ✅ 進行中の接続を追跡

    public func acceptConnection(from qr: QRCodeData) async throws -> BridgeSession {
        // ✅ 重複チェック
        guard !activeConnections.contains(qr.sessionId) else {
            throw AirBridgeError.invalidConfiguration("Connection already in progress")
        }

        activeConnections.insert(qr.sessionId)
        defer { activeConnections.remove(qr.sessionId) }

        // ... 既存の処理
    }
}
```

---

#### 10. **CLI コマンドで AirBridgeManager のインスタンス管理が不明**

**問題:**
```swift
struct Up: AsyncParsableCommand {
    func run() async throws {
        let manager = AirBridgeManager()  // ⚠️ 新規作成
        let qrData = try await manager.startHostSession(user: user, host: host)
        // ...
    }
    // ⚠️ ここで manager が破棄される
}

struct Connect: AsyncParsableCommand {
    func run() async throws {
        let manager = AirBridgeManager()  // ⚠️ 別のインスタンス
        // ...
    }
}
```

- 各コマンドで新しい `AirBridgeManager` を作成しているため、セッション情報が共有されない
- `Info` コマンドでセッション一覧を取得できない

**推奨修正:**
```swift
// ✅ グローバルなマネージャーインスタンスを保持
@MainActor
final class AirBridgeApp {
    static let shared = AirBridgeApp()
    let manager = AirBridgeManager()

    private init() {}
}

struct Up: AsyncParsableCommand {
    func run() async throws {
        let manager = await AirBridgeApp.shared.manager
        // ...
    }
}
```

または、永続化機構（ファイル、データベース）を使用してセッション情報を保存。

---

## 📊 問題の優先度まとめ

| 優先度 | 問題                              | 影響                  | 対応必須 |
| --- | ------------------------------- | ------------------- | ---- |
| 🔴  | 1. 暗号化キーの管理に矛盾                 | システム全体が動作しない      | ✅    |
| 🔴  | 2. Noise Protocol 実装不完全         | 暗号化が機能しない           | ✅    |
| 🔴  | 3. 双方向通信の欠如                    | ホスト側が接続を受けられない    | ✅    |
| 🟡  | 4. QR コード情報の不整合                | QRコードが大きくなりすぎる可能性  | ⚠️   |
| 🟡  | 5. `BridgeSession.crypto` 未使用   | 設計の不整合              | ⚠️   |
| 🟡  | 6. `ConnectionState` Sendable 違反 | コンパイルエラーの可能性        | ⚠️   |
| 🟢  | 7. `KeyPair` 設計問題                | セキュリティ上の懸念          | 推奨   |
| 🟢  | 8. STUN 実装が TODO                | 機能が動作しない            | 推奨   |
| 🟢  | 9. セッション管理の並行性                 | 競合状態の可能性            | 推奨   |
| 🟢  | 10. CLI マネージャーインスタンス管理          | セッション情報が共有されない      | 推奨   |

---

## ✅ 推奨アクション

### 即座に対応すべき項目

1. **暗号化キー管理の修正**
   - `AirBridgeManager` に `sessionKeys` を追加
   - `waitForConnection` メソッドを実装

2. **Noise Protocol の見直し**
   - 既存ライブラリの使用を検討
   - または、鍵派生処理を追加

3. **双方向通信の実装**
   - ホスト側の接続待機処理を追加
   - リスニングソケットの実装

4. **仕様書の修正**
   - `BridgeSession.crypto` を削除または設計変更
   - `ConnectionState` の `Error` → `SendableError` に修正

### フェーズ1開始前に確認すべき項目

5. **QRCodeData の最適化**
6. **KeyPair の設計見直し**
7. **CLI のインスタンス管理方針決定**

---

## 🎯 結論

全体的な設計思想は **優れており、実現可能** です。ただし、上記の問題（特に🔴項目）を修正しないと、実装してもプロトコルが機能しません。

**特に重要:**
- 暗号化キーのライフサイクル管理
- Noise Protocol の正確な実装
- ホスト・クライアント間の双方向ハンドシェイク

これらを修正した上で実装に進むことを強く推奨します。
