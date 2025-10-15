# 🎯 AirBridge コア機能テスト計画

> コア機能の特定とテスト戦略

---

## 📋 目的

AirBridge の**変更されにくいコア機能**を特定し、ユニットテストで保護する。
UI やフレキシブルな部分は除外し、**ビジネスロジック・暗号化・プロトコル**に焦点を当てる。

---

## 🔍 コア機能の定義

### ✅ コア機能（ユニットテスト必須）
**変更されにくく、システムの根幹を成す機能**

1. **暗号化ロジック**
   - 鍵生成
   - Noise Protocol ハンドシェイク
   - データ暗号化・復号化
   - HKDF 鍵派生

2. **データ構造・型変換**
   - QRCodeData のエンコード/デコード
   - PeerInfo の Codable 対応
   - エラー型の定義

3. **プロトコル実装**
   - Noise Protocol XX pattern
   - ハンドシェイクフロー

### ❌ コア機能ではない（ユニットテスト不要または後回し）
**変更される可能性が高い、または外部依存がある部分**

1. **UI関連**
   - CLI コマンド引数パース
   - QR コード表示（ANSI/CoreImage）
   - ログ出力フォーマット

2. **ネットワーク I/O**
   - STUN サーバ通信（外部依存）
   - UDP ソケット操作（OS依存）
   - 接続リスナー（統合テストで検証）

3. **セッション管理の状態遷移**
   - 統合テストで検証
   - モックが複雑になる

---

## 📊 モジュール別コア機能マップ

### AirBridgeKit
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| Logger | ❌ | ログ出力は実装詳細 | 低 |
| PeerInfo 型定義 | ✅ | データ構造、Codable | **高** |
| ConnectionState | ✅ | 型定義、Sendable | **高** |
| AirBridgeError | ✅ | エラー型定義 | **高** |
| SendableError | ✅ | エラーラッパー | 中 |

**テスト対象:** PeerInfo, ConnectionState, AirBridgeError, SendableError
**テスト除外:** Logger

---

### AirBridgeCrypto
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| KeyPair 生成 | ✅ | 暗号化の基礎 | **高** |
| NoiseProtocol ハンドシェイク | ✅ | プロトコル実装 | **最高** |
| HKDF 鍵派生 | ✅ | 暗号化ロジック | **最高** |
| CryptoSession 暗号化 | ✅ | コア機能 | **最高** |
| CryptoSession 復号化 | ✅ | コア機能 | **最高** |

**テスト対象:** 全て
**テスト除外:** なし

---

### AirBridgeTransport
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| PeerEndpoint 型定義 | ✅ | データ構造、Codable | **高** |
| STUNClient | ❌ | 外部依存（STUN サーバ） | 低（統合） |
| P2PConnector | ❌ | ネットワーク I/O | 低（統合） |
| Connection | ❌ | ネットワーク I/O | 低（統合） |
| ConnectionListener | ❌ | ネットワーク I/O | 低（統合） |

**テスト対象:** PeerEndpoint のみ
**テスト除外:** STUN, P2P, Connection（統合テストで検証）

---

### AirBridgeQR
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| QRCodeData 型定義 | ✅ | データ構造 | **高** |
| toURLString() | ✅ | エンコードロジック | **最高** |
| fromURLString() | ✅ | デコードロジック | **最高** |
| QRGenerator ANSI | ❌ | UI表示、変更される可能性 | 低 |
| QRGenerator Image | ❌ | UI表示 | 低 |
| QRParser | ✅ | デコードロジック | **高** |

**テスト対象:** QRCodeData, toURLString, fromURLString, QRParser
**テスト除外:** QRGenerator（UI関連）

---

### AirBridgeCore
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| BridgeSession 型定義 | ✅ | データ構造 | **高** |
| AirBridgeManager.startHostSession | ❌ | セッション管理、統合が必要 | 低（統合） |
| AirBridgeManager.waitForClientConnection | ❌ | ネットワーク依存 | 低（統合） |
| AirBridgeManager.acceptConnection | ❌ | ネットワーク依存 | 低（統合） |
| AirBridgeManager.send/receive | ❌ | ネットワーク依存 | 低（統合） |

**テスト対象:** BridgeSession のみ
**テスト除外:** AirBridgeManager（統合テストで検証）

---

### AirBridgeCLI
| 機能 | コア? | 理由 | テスト優先度 |
|------|-------|------|------------|
| 全コマンド | ❌ | UI、ユーザー入力処理 | 低（E2E） |

**テスト対象:** なし
**テスト除外:** 全て（E2Eテストで検証）

---

## 🎯 優先順位付きコア機能リスト

### 🔴 最優先（Priority 1: 最高）
**暗号化・プロトコル実装 - システムの心臓部**

1. **NoiseProtocol.createHandshakeMessage()**
   - ハンドシェイクメッセージ生成
   - 入力: KeyPair
   - 出力: Data（32バイト）

2. **NoiseProtocol.processHandshakeMessage()**
   - ハンドシェイクメッセージ処理
   - 入力: Data（リモート公開鍵）
   - 出力: SharedSecret

3. **NoiseProtocol.deriveEncryptionKey()**
   - HKDF による暗号化キー派生
   - 入力: SharedSecret
   - 出力: SymmetricKey（256bit）

4. **CryptoSession.encrypt()**
   - データ暗号化（AES-GCM）
   - 入力: Data（平文）
   - 出力: Data（暗号文）

5. **CryptoSession.decrypt()**
   - データ復号化（AES-GCM）
   - 入力: Data（暗号文）
   - 出力: Data（平文）

6. **QRCodeData.toURLString()**
   - QRコードデータをURL形式にエンコード
   - 入力: QRCodeData
   - 出力: String（Base64 URL）

7. **QRCodeData.fromURLString()**
   - URL形式からQRコードデータをデコード
   - 入力: String（URL）
   - 出力: QRCodeData

---

### 🟡 高優先度（Priority 2: 高）
**データ構造・型定義 - システムの骨格**

8. **KeyPair.init()**
   - Curve25519 鍵ペア生成
   - 入力: なし
   - 出力: KeyPair（公開鍵32バイト）

9. **PeerInfo Codable**
   - JSON シリアライズ・デシリアライズ
   - 入力: PeerInfo / JSON Data
   - 出力: JSON Data / PeerInfo

10. **PeerEndpoint Codable**
    - JSON シリアライズ・デシリアライズ
    - 入力: PeerEndpoint / JSON Data
    - 出力: JSON Data / PeerEndpoint

11. **AirBridgeError 型**
    - エラー型の各ケース
    - 入力: エラー情報
    - 出力: Error

12. **BridgeSession 型**
    - セッション状態の型定義
    - 入力: UUID, State
    - 出力: BridgeSession

---

### 🟢 中優先度（Priority 3: 中）
**補助的な機能**

13. **ConnectionState 型**
    - 接続状態の型定義

14. **SendableError**
    - Error のラッパー

---

## 📝 コア機能テスト計画

### Phase 1: 型定義とデータ構造（2-3時間）

**対象:**
- PeerInfo
- PeerEndpoint
- ConnectionState
- AirBridgeError
- SendableError
- BridgeSession

**テスト内容:**
- 初期化
- Codable 対応（encode/decode）
- Hashable 対応（PeerInfo）
- Sendable 対応
- エラーケース

**完了条件:**
- ✅ 全データ型のテストが通過
- ✅ JSON シリアライズ/デシリアライズが成功

---

### Phase 2: 暗号化基礎（4-6時間）

**対象:**
- KeyPair
- NoiseProtocol（ハンドシェイクのみ）

**テスト内容:**
- KeyPair 生成
- 公開鍵の一意性
- ハンドシェイクメッセージ生成
- ハンドシェイクメッセージ処理
- 双方向ハンドシェイク
- 不正な公開鍵のエラーハンドリング

**完了条件:**
- ✅ Initiator ↔ Responder のハンドシェイクが成功
- ✅ SharedSecret が両者で一致

---

### Phase 3: 鍵派生と暗号化（4-6時間）

**対象:**
- NoiseProtocol（鍵派生）
- CryptoSession

**テスト内容:**
- HKDF による暗号化キー派生
- 送信・受信キー派生
- データ暗号化
- データ復号化
- E2E 暗号化通信
- ハンドシェイク前のエラーハンドリング
- 不正なデータの復号化エラー

**完了条件:**
- ✅ 暗号化 → 復号化で元データが復元
- ✅ Initiator ↔ Responder で暗号化通信成功
- ✅ エラーケースが適切に処理される

---

### Phase 4: QRコードロジック（2-3時間）

**対象:**
- QRCodeData
- toURLString / fromURLString

**テスト内容:**
- QRCodeData の初期化
- URL エンコード
- URL デコード
- エンコード → デコードの対称性
- 不正なURL のエラーハンドリング
- タイムスタンプの検証

**完了条件:**
- ✅ QRCodeData ↔ URL の相互変換が成功
- ✅ 不正なURLでエラーが発生

---

## 🧪 テストケース数の見積もり

| Phase | モジュール | テストケース数 | 推定時間 |
|-------|-----------|--------------|----------|
| Phase 1 | Kit/Core | 15 | 2-3h |
| Phase 2 | Crypto（基礎） | 8 | 4-6h |
| Phase 3 | Crypto（完全） | 12 | 4-6h |
| Phase 4 | QR | 8 | 2-3h |
| **合計** | | **43** | **12-18h** |

---

## 🚀 実装順序

### ステップ1: Phase 1（型定義）
```
AirBridgeKit/
  ├── Types.swift          → テスト: TypesTests.swift
  └── Errors.swift         → テスト: ErrorsTests.swift

AirBridgeCore/
  └── BridgeSession.swift  → テスト: BridgeSessionTests.swift

AirBridgeTransport/
  └── PeerEndpoint.swift   → テスト: PeerEndpointTests.swift
```

### ステップ2: Phase 2（暗号化基礎）
```
AirBridgeCrypto/
  ├── KeyPair.swift        → テスト: KeyPairTests.swift
  └── NoiseProtocol.swift  → テスト: NoiseProtocolTests.swift（一部）
```

### ステップ3: Phase 3（暗号化完全）
```
AirBridgeCrypto/
  ├── NoiseProtocol.swift  → テスト: NoiseProtocolTests.swift（完全）
  └── CryptoSession.swift  → テスト: CryptoSessionTests.swift
```

### ステップ4: Phase 4（QRコード）
```
AirBridgeQR/
  └── QRCodeData.swift     → テスト: QRCodeDataTests.swift
```

---

## ⚠️ テスト対象外（統合テスト・E2Eテストで検証）

### ネットワーク関連
- STUNClient
- P2PConnector
- Connection
- ConnectionListener

**理由:**
- 外部依存（STUN サーバ）
- OS依存（ソケット）
- モックが複雑
- 統合テストで十分

### セッション管理
- AirBridgeManager の全メソッド

**理由:**
- 複数モジュールの統合が必要
- ネットワーク依存
- 統合テストで検証すべき

### CLI
- 全コマンド

**理由:**
- ユーザー入力処理
- E2Eテストで検証すべき

### UI表示
- Logger
- QRGenerator（ANSI/Image）

**理由:**
- 表示ロジックは変更される可能性が高い
- 手動検証で十分

---

## ✅ コア機能テスト計画まとめ

### テスト対象（43テストケース）

**最優先（25テスト）:**
- NoiseProtocol: 8テスト
- CryptoSession: 9テスト
- QRCodeData: 8テスト

**高優先度（15テスト）:**
- KeyPair: 4テスト
- PeerInfo: 4テスト
- PeerEndpoint: 3テスト
- BridgeSession: 2テスト
- AirBridgeError: 2テスト

**中優先度（3テスト）:**
- ConnectionState: 2テスト
- SendableError: 1テスト

### テスト対象外

**統合テストで検証:**
- ネットワーク関連（STUN, P2P, Connection）
- セッション管理（AirBridgeManager）

**E2Eテストで検証:**
- CLI コマンド

**手動検証:**
- Logger
- QR表示（ANSI/Image）

---

## 🎯 次のアクション

1. **Phase 1 テスト作成** - 型定義（15テスト、2-3時間）
2. **Phase 1 実装** - 型定義の実装
3. **Phase 2 テスト作成** - 暗号化基礎（8テスト、4-6時間）
4. **Phase 2 実装** - KeyPair, NoiseProtocol基礎
5. **Phase 3 テスト作成** - 暗号化完全（12テスト、4-6時間）
6. **Phase 3 実装** - NoiseProtocol完全, CryptoSession
7. **Phase 4 テスト作成** - QRコード（8テスト、2-3時間）
8. **Phase 4 実装** - QRCodeData

**合計推定時間:** 12-18時間（コア機能のみ）
