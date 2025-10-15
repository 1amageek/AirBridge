import Foundation
import Crypto

/// Curve25519 鍵ペア
/// Noise Protocol で使用する公開鍵暗号の鍵ペアを管理
public struct KeyPair: Sendable {
    /// 秘密鍵
    private let privateKey: Curve25519.KeyAgreement.PrivateKey

    /// 公開鍵（32バイト）
    public let publicKey: Data

    /// 初期化 - 新しい鍵ペアを生成
    public init() {
        self.privateKey = Curve25519.KeyAgreement.PrivateKey()
        self.publicKey = Data(privateKey.publicKey.rawRepresentation)
    }

    /// 共有秘密を計算（Diffie-Hellman 鍵交換）
    /// - Parameter remotePublicKey: 相手の公開鍵（32バイト）
    /// - Returns: 共有秘密（SharedSecret型 - HKDF入力用）
    /// - Throws: 無効な公開鍵の場合にエラー
    public func sharedSecret(with remotePublicKey: Data) throws -> SharedSecret {
        // リモート公開鍵を Curve25519.KeyAgreement.PublicKey に変換
        let remoteKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: remotePublicKey)

        // 共有秘密を計算して直接返す（Data変換を避けてメモリ安全性を向上）
        return try privateKey.sharedSecretFromKeyAgreement(with: remoteKey)
    }
}
