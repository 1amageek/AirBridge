# 📚 AirBridge Documentation

このディレクトリには AirBridge v1.0 の全てのドキュメントが含まれています。

## ドキュメント一覧

### 📖 主要ドキュメント

- **[specification_v1.md](specification_v1.md)** - 技術仕様書（改訂版・正式版）
  - 目的・達成目標
  - システム構成
  - 全モジュールの詳細仕様
  - セキュリティ要件
  - v1.0完成条件

- **[implementation_plan_v1.0.md](implementation_plan_v1.0.md)** - 実装プラン（v1.0完全版）
  - 8フェーズの実装計画
  - 各フェーズの完全なコード例
  - 完了条件
  - v1.0完全実装方針

### 🔧 参考ドキュメント

- **[critical_fixes.md](critical_fixes.md)** - 致命的問題の修正内容
  - 暗号化キーのライフサイクル管理
  - Noise Protocol の完全実装
  - Transport層の完全実装
  - 修正後のコード例

- **[design_review.md](design_review.md)** - 設計レビュー
  - 発見された問題点
  - 優先度別の整理
  - 推奨される修正内容

- **[implementation_plan.md](implementation_plan.md)** - 旧実装プラン（参考用）
  - 段階的実装版（v1.0では使用しない）

## 📋 ドキュメントの使い方

### 実装を開始する場合

1. **[specification_v1.md](specification_v1.md)** で全体像を理解
2. **[implementation_plan_v1.0.md](implementation_plan_v1.0.md)** の Phase 1 から実装開始
3. 各フェーズの完了条件を確認しながら進める

### 設計を確認する場合

1. **[specification_v1.md](specification_v1.md)** で仕様を確認
2. **[design_review.md](design_review.md)** で既知の問題を確認
3. **[critical_fixes.md](critical_fixes.md)** で修正内容を確認

## ✅ v1.0 完成条件

詳細は [specification_v1.md](specification_v1.md) の「9. 完成条件」を参照してください。

### 主要な完成条件

- ✅ 異なるネットワーク間でのNAT越え接続成功
- ✅ STUN Binding Request/Response の完全実装
- ✅ Noise Protocol（XX pattern）完全実装（HKDF鍵派生含む）
- ✅ 双方向E2Eハンドシェイク成功
- ✅ CLI完全実装（up/connect/info/stop）
- ✅ Swift 6.2 厳格並行性チェックで警告ゼロ
- ✅ 全パブリック型が Sendable に準拠

## 🔗 関連ドキュメント

プロジェクトルートの [CLAUDE.md](../CLAUDE.md) も参照してください。
