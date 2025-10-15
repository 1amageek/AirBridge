import Foundation
import Crypto
import AirBridgeKit

/// Noise Protocol の役割
public enum NoiseRole: Sendable {
    /// 接続を開始する側（クライアント）
    /// IK pattern: リモートの公開鍵を既知として持つ
    case initiator(remotePublicKey: Data)

    /// 接続を受け入れる側（ホスト）
    case responder
}

/// Noise Protocol Framework 実装（簡易版）
/// E2E 暗号化通信のためのハンドシェイクと鍵派生を提供
/// 静的Diffie-Hellman鍵交換 + QRコード事前共有公開鍵
/// Initiator (client) knows responder's (host) public key via QR code
public actor NoiseProtocol {
    /// 自分の鍵ペア
    private let keyPair: KeyPair

    /// 自分の役割
    private let role: NoiseRole

    /// リモートピアの公開鍵
    private var remotePublicKey: Data?

    /// 共有秘密（ハンドシェイク後に設定）
    /// SharedSecret型を使用してメモリ安全性を向上
    private var sharedSecret: SharedSecret?

    /// 初期化
    /// - Parameters:
    ///   - keyPair: 自分の鍵ペア
    ///   - role: 自分の役割（initiator with remote key or responder）
    public init(keyPair: KeyPair, role: NoiseRole) {
        self.keyPair = keyPair
        self.role = role

        // IK pattern: Initiator は最初からリモート公開鍵を知っている
        if case .initiator(let remoteKey) = role {
            self.remotePublicKey = remoteKey
        }
    }

    /// ハンドシェイクメッセージを生成
    /// 自分の公開鍵を送信
    /// - Returns: ハンドシェイクメッセージ（32バイト公開鍵）
    public func createHandshakeMessage() async throws -> Data {
        // 自分の公開鍵を返すのみ
        // 共有秘密の計算は processHandshakeMessage() で実施
        return keyPair.publicKey
    }

    /// リモートピアのハンドシェイクメッセージを処理
    /// 相手の公開鍵を受信して共有秘密を計算
    /// - Parameter message: リモートピアの公開鍵（32バイト）
    /// - Returns: 確認用の公開鍵データ（検証成功を示す）
    /// - Throws: 無効なハンドシェイクメッセージの場合
    public func processHandshakeMessage(_ message: Data) async throws -> Data {
        // メッセージサイズ検証
        guard message.count == 32 else {
            throw AirBridgeError.handshakeFailed("Invalid handshake message size: \(message.count)")
        }

        // 全ゼロの公開鍵を拒否
        let allZeros = Data(repeating: 0, count: 32)
        guard message != allZeros else {
            throw AirBridgeError.handshakeFailed("Invalid public key: all zeros")
        }

        // Initiator の場合: 受信した公開鍵が既知の公開鍵と一致するか検証
        if case .initiator(let knownRemoteKey) = role {
            guard message == knownRemoteKey else {
                throw AirBridgeError.handshakeFailed("Remote public key mismatch: expected host key via QR code")
            }
            // remotePublicKey は既に初期化時に設定済み
        }

        // Responder の場合: リモート公開鍵を保存
        if case .responder = role {
            self.remotePublicKey = message
        }

        // 共有秘密を計算（Diffie-Hellman）
        // この時点で初めて計算（1回のみ）
        // SharedSecret型で保持してメモリ安全性を向上
        let secret = try keyPair.sharedSecret(with: message)
        self.sharedSecret = secret

        // 検証成功を示すため公開鍵を返す
        return message
    }

    /// ハンドシェイクが完了しているか確認
    /// - Returns: ハンドシェイク完了済みの場合 true
    public func isHandshakeComplete() -> Bool {
        return remotePublicKey != nil && sharedSecret != nil
    }

    /// 共有秘密を取得（ハンドシェイク完了後）
    /// - Returns: 共有秘密（SharedSecret型）
    /// - Throws: ハンドシェイク未完了の場合
    public func getSharedSecret() throws -> SharedSecret {
        guard let secret = sharedSecret else {
            throw AirBridgeError.handshakeFailed("Handshake not completed")
        }
        return secret
    }

    // MARK: - HKDF Key Derivation

    /// 暗号化キーを派生（HKDF）
    /// SharedSecretから派生してメモリ安全性を向上
    /// - Returns: 暗号化用のSymmetricKey（AES-256用の32バイトキー）
    /// - Throws: ハンドシェイク未完了の場合
    public func deriveEncryptionKey() throws -> SymmetricKey {
        guard let secret = sharedSecret else {
            throw AirBridgeError.handshakeFailed("Handshake not completed")
        }

        // Swift Crypto推奨パターン: HKDF with unique salt and context-specific info
        // SharedSecret型を直接使用してメモリ安全性を最大化（Data変換を回避）
        let salt = "AirBridge-Encryption-Key".data(using: .utf8)!
        let info = "encryption".data(using: .utf8)!

        // HKDF-SHA256で32バイトキーを派生（AES-256-GCM用）
        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: salt,
            sharedInfo: info,
            outputByteCount: 32  // AES-256-GCM
        )
    }

    /// 送信用キーを派生（HKDF）
    /// Initiator と Responder で異なるキーを生成
    /// SharedSecretから派生してメモリ安全性を向上
    /// - Returns: 送信用のSymmetricKey
    /// - Throws: ハンドシェイク未完了の場合
    public func deriveSendKey() throws -> SymmetricKey {
        guard let secret = sharedSecret else {
            throw AirBridgeError.handshakeFailed("Handshake not completed")
        }

        // Role に応じて異なる info を使用（送信と受信で対称性を保つ）
        let info: Data
        switch role {
        case .initiator:
            info = "initiator-send".data(using: .utf8)!
        case .responder:
            info = "responder-send".data(using: .utf8)!
        }

        let salt = "AirBridge-Send-Key".data(using: .utf8)!

        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: salt,
            sharedInfo: info,
            outputByteCount: 32
        )
    }

    /// 受信用キーを派生（HKDF）
    /// Initiator と Responder で異なるキーを生成
    /// SharedSecretから派生してメモリ安全性を向上
    /// - Returns: 受信用のSymmetricKey
    /// - Throws: ハンドシェイク未完了の場合
    public func deriveReceiveKey() throws -> SymmetricKey {
        guard let secret = sharedSecret else {
            throw AirBridgeError.handshakeFailed("Handshake not completed")
        }

        // Role に応じて異なる info を使用（送信と受信で逆）
        let info: Data
        switch role {
        case .initiator:
            info = "responder-send".data(using: .utf8)! // initiator receives responder's send
        case .responder:
            info = "initiator-send".data(using: .utf8)! // responder receives initiator's send
        }

        let salt = "AirBridge-Send-Key".data(using: .utf8)!

        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: salt,
            sharedInfo: info,
            outputByteCount: 32
        )
    }
}
