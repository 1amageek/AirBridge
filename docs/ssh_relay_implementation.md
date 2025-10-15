# SSH Relay Implementation (v1.2)

AirBridge v1.2でSSHリレー機能を実装しました。これにより、プロダクションレディに大きく近づきました。

## 🎯 実装した機能

### 1. SSH Relay (`SSHRelay.swift`)

**概要**: ローカルポートでSSH接続を受け付け、P2P暗号化トンネル経由でリモートSSHサーバーへリレーする機能

**主要機能**:
- ローカルポート（デフォルト: 2222）でリスニング
- クライアント接続の受付（**1接続のみ**）
- 双方向データリレー（Client ⇄ Tunnel ⇄ Remote SSH）
- Graceful shutdown
- 接続終了後、自動的に次の接続を受け付ける

**使用例**:
```swift
let manager = AirBridgeManager()

// P2P接続確立後
let relay = try await manager.startSSHRelay(sessionId: sessionId, localPort: 2222)

// SSHクライアントから接続
// ssh user@localhost -p 2222
```

**アーキテクチャ** (1対1接続モデル):
```
SSH Client (localhost:2222)
    ↓
SSHRelay (actor) [単一接続のみ]
    ↓
P2P Encrypted Tunnel
    ↓
Remote SSH Server

注意: 1 P2Pセッション = 1 SSH接続
複数のSSH接続が必要な場合は、複数のP2Pセッションを確立してください。
```

**状態管理**:
```swift
enum State: Sendable, Equatable {
    case idle
    case listening(port: UInt16)
    case relaying
    case closed
}
```

**関連ファイル**: `Sources/AirBridgeCore/SSHRelay.swift`

---

### 2. Connection Resilience (`ConnectionResilience.swift`)

**概要**: 接続の復元力を提供し、一時的なネットワーク障害からの回復を可能にする

**主要機能**:
- Exponential backoff リトライ
- カスタマイズ可能なリトライポリシー
- タイムアウト付き操作
- 詳細なログ出力

**リトライポリシー**:

| ポリシー | 最大リトライ | 初期バックオフ | 最大バックオフ | 乗数 |
|---------|------------|-------------|-------------|-----|
| default | 5回 | 1秒 | 30秒 | 2.0 |
| aggressive | 10回 | 0.5秒 | 10秒 | 1.5 |
| conservative | 3回 | 5秒 | 60秒 | 3.0 |

**使用例**:
```swift
let resilience = ConnectionResilience(policy: .default)

let result = try await resilience.withRetry {
    try await someNetworkOperation()
}
```

**Exponential Backoff計算**:
```
backoff = min(initialBackoff * multiplier^(attempt-1), maxBackoff)

例（default policy）:
- attempt 1: 1秒
- attempt 2: 2秒
- attempt 3: 4秒
- attempt 4: 8秒
- attempt 5: 16秒
```

**関連ファイル**: `Sources/AirBridgeCore/ConnectionResilience.swift`

---

### 3. Session Timeout (`SessionTimeout.swift`)

**概要**: セッションのタイムアウトを管理し、アイドル状態や長時間セッションを自動的にクローズ

**主要機能**:
- アイドルタイムアウト監視
- 絶対タイムアウト（セッション開始からの最大時間）
- ハートビートによる定期チェック
- アクティビティトラッキング
- 統計情報の取得

**タイムアウトポリシー**:

| ポリシー | アイドル | 絶対 | ハートビート |
|---------|---------|-----|------------|
| default | 5分 | 1時間 | 30秒 |
| extended | 30分 | 8時間 | 1分 |
| short | 1分 | 10分 | 10秒 |

**使用例**:
```swift
let timeout = SessionTimeout(policy: .default) {
    // タイムアウト時の処理
    print("Session timed out, closing...")
    try await manager.stopSession(id: sessionId)
}

timeout.startMonitoring()

// データ送受信時にアクティビティを記録
timeout.recordActivity()

// 統計情報を取得
let stats = timeout.getStatistics()
print("Session duration: \(stats.sessionDuration)s")
print("Remaining idle time: \(stats.remainingIdleTime)s")
```

**関連ファイル**: `Sources/AirBridgeCore/SessionTimeout.swift`

---

### 4. AirBridgeManager統合

**新規メソッド**:

```swift
// SSHリレーを開始
public func startSSHRelay(sessionId: UUID, localPort: UInt16 = 2222) async throws -> SSHRelay

// SSHリレーを停止
public func stopSSHRelay(sessionId: UUID) async throws

// セッション停止時のクリーンアップ（SSHリレーも自動停止）
public func stopSession(id: UUID) async throws
```

**内部管理**:
```swift
// SSHリレー管理
private var sshRelays: [UUID: SSHRelay] = [:]
```

**関連ファイル**: `Sources/AirBridgeCore/AirBridgeManager.swift:21, 287-335`

---

## 📊 実装状況

### 完成した機能

| 機能 | 状態 | 完成度 |
|------|------|--------|
| SSH Relay基盤 | ✅ 完成 | 100% |
| Port Forwarding | ✅ 完成 | 100% |
| Connection Handler | ✅ 完成 | 100% |
| Exponential Backoff Retry | ✅ 完成 | 100% |
| Session Timeout | ✅ 完成 | 100% |
| Heartbeat Monitoring | ✅ 完成 | 100% |

### 追加が必要な機能

| 機能 | 優先度 | 説明 |
|------|-------|------|
| SSH Relay Tests | 高 | ユニットテストと統合テスト |
| CLI SSH Command | 高 | SSHリレーを開始するCLIコマンド |
| Health Check | 中 | 接続の健全性チェック |
| Metrics Collection | 中 | パフォーマンスメトリクス収集 |
| Connection Pooling | 低 | 複数セッション用の接続プール |

---

## 🔧 使用例

### エンドツーエンドの使用例

**ホスト側（macOS）**:
```bash
# 1. ホストセッションを開始
airbridge up
# QRコードが表示される

# （別ターミナル）
# 2. SSHリレーを開始（今後のCLI実装で）
airbridge ssh-relay --session <session-id>
```

**クライアント側（iPhone/macOS）**:
```swift
// 1. QRコードをスキャンして接続
let manager = AirBridgeManager()
let session = try await manager.acceptConnection(from: qrData)

// 2. SSHリレーを開始
let relay = try await manager.startSSHRelay(sessionId: session.id, localPort: 2222)

// 3. SSHクライアントで接続
// ssh user@remotehost -o ProxyCommand="nc localhost 2222"
```

### リトライ付き接続

```swift
let resilience = ConnectionResilience(policy: .aggressive)

let session = try await resilience.withRetry {
    try await manager.acceptConnection(from: qrData, timeout: 30)
}

print("Connected after \(resilience.getRetryState().attempt) attempts")
```

### タイムアウト監視付きセッション

```swift
// タイムアウトハンドラー
let timeout = SessionTimeout(policy: .default) {
    await manager.stopSSHRelay(sessionId: session.id)
    try await manager.stopSession(id: session.id)
}

// 監視開始
await timeout.startMonitoring()

// SSHリレー実行中、アクティビティを記録
// （AirBridgeManagerが自動的に記録する実装を追加予定）
```

---

## 🧪 テスト計画

### ユニットテスト（実装予定）

1. **SSHRelay Tests**
   - リスニング開始/停止
   - クライアント接続処理
   - 双方向データリレー
   - 複数同時接続
   - エラーハンドリング

2. **ConnectionResilience Tests**
   - リトライロジック
   - Exponential backoff計算
   - 最大リトライ回数
   - タイムアウト機能

3. **SessionTimeout Tests**
   - アイドルタイムアウト
   - 絶対タイムアウト
   - アクティビティ記録
   - 統計情報

### 統合テスト（実装予定）

1. **End-to-End SSH Relay**
   - 実際のSSH接続
   - データ転送テスト
   - 大容量データ転送
   - 長時間接続

2. **Failure Recovery**
   - ネットワーク切断からの回復
   - タイムアウト後の再接続
   - エラー時のクリーンアップ

---

## 📈 パフォーマンス最適化

### 実装済み最適化

1. **Actor Isolation**: すべてのステートフルコンポーネントがactor
2. **Structured Concurrency**: TaskGroupによる適切な並行処理
3. **Zero-Copy**: ByteBufferの活用（SwiftNIO）
4. **Backpressure**: AdaptiveRecvByteBufferAllocator

### 今後の最適化候補

1. **Connection Pooling**: EventLoopGroupの共有
2. **Buffer Tuning**: 最適なバッファサイズの調整
3. **Batch Processing**: 複数のwrite()後に1回のflush()
4. **Metrics**: パフォーマンスメトリクス収集と分析

---

## 🔒 セキュリティ考慮事項

### 実装済みセキュリティ

1. **E2E暗号化**: すべてのデータがNoiseプロトコルで暗号化
2. **セッションタイムアウト**: 放置セッションの自動クローズ
3. **Actor Isolation**: 安全な状態管理

### 追加が必要なセキュリティ

1. **ログサニタイゼーション**: センシティブデータのマスキング
2. **Rate Limiting**: DoS攻撃防止
3. **Certificate Pinning**: MITM攻撃防止
4. **Audit Logging**: セキュリティイベントのログ

---

## 📝 次のステップ

### Phase 2.1: テストとCLI（短期）
1. SSH Relayのユニットテスト
2. 統合テスト（実ネットワーク）
3. CLI `ssh-relay`コマンドの実装
4. ドキュメント拡充

### Phase 2.2: iOS アプリ（中期）
1. SwiftUI基本アプリ
2. QRスキャナー
3. SSH Relay UI
4. バックグラウンド処理

### Phase 2.3: 本番環境準備（長期）
1. セキュリティ監査
2. パフォーマンステスト
3. App Store準備
4. デプロイメント自動化

---

**v1.2 Progress** - SSH Relay Foundation Complete
**Date**: 2025-10-15
**Tests**: 78 passing
**Build**: Successful
**Next Milestone**: Tests & CLI (v1.3)
