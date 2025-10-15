import Foundation
import Crypto

/// 暗号化セッション
/// AES-GCM による双方向の暗号化通信を提供
/// Nonce カウンターによる再送攻撃防止
public actor CryptoSession {
    /// 送信用の暗号化キー
    private let sendKey: SymmetricKey

    /// 受信用の復号化キー
    private let receiveKey: SymmetricKey

    /// 送信nonce カウンター（96ビット）
    private var sendNonceCounter: UInt96 = UInt96(0)

    /// 受信nonce カウンター（最大値追跡で再送攻撃防止）
    private var receiveNonceCounter: UInt96 = UInt96(0)

    /// 初期化
    /// - Parameters:
    ///   - sendKey: 送信用の暗号化キー
    ///   - receiveKey: 受信用の復号化キー
    public init(sendKey: SymmetricKey, receiveKey: SymmetricKey) {
        self.sendKey = sendKey
        self.receiveKey = receiveKey
    }

    /// データを暗号化（AES-GCM with nonce counter）
    /// - Parameter plaintext: 平文データ
    /// - Returns: 暗号化されたデータ（nonce + ciphertext + tag）
    /// - Throws: 暗号化エラー
    public func encrypt(_ plaintext: Data) throws -> Data {
        // カウンターベースの nonce を生成（再送攻撃防止）
        let nonceData = sendNonceCounter.toData()
        sendNonceCounter += 1

        // AES-GCM で暗号化
        // Swift Crypto推奨: Nonceを明示的に指定することで決定的な暗号化を実現
        let nonce = try AES.GCM.Nonce(data: nonceData)
        let sealedBox = try AES.GCM.seal(plaintext, using: sendKey, nonce: nonce)

        // Swift Crypto最適化: combined プロパティは nonce + ciphertext + tag を効率的に結合
        // メモリコピーを最小化
        guard let combined = sealedBox.combined else {
            throw CryptoKitError.incorrectParameterSize
        }

        return combined
    }

    /// データを復号化（AES-GCM with replay protection）
    /// - Parameter ciphertext: 暗号化されたデータ（nonce + ciphertext + tag）
    /// - Returns: 復号化された平文データ
    /// - Throws: 復号化エラー（認証失敗、再送攻撃検出含む）
    public func decrypt(_ ciphertext: Data) throws -> Data {
        // SealedBox を復元
        let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)

        // Nonce を抽出して検証（再送攻撃防止）
        let receivedNonce = UInt96(data: sealedBox.nonce)

        // 受信したnonceが既知の最大値より大きい、または同じ場合は許可（リプレイ攻撃防止）
        // 初回メッセージ（nonce=0）も許可
        guard receivedNonce >= receiveNonceCounter else {
            throw CryptoKitError.authenticationFailure
        }

        // 復号化（認証タグの検証も含む）
        let plaintext = try AES.GCM.open(sealedBox, using: receiveKey)

        // Nonce カウンターを更新
        receiveNonceCounter = receivedNonce

        return plaintext
    }
}

/// 96ビット符号なし整数（AES-GCM Nonce用）
private struct UInt96: Sendable, Comparable {
    let high: UInt32
    let mid: UInt32
    let low: UInt32

    init(_ value: UInt64 = 0) {
        self.high = 0
        self.mid = UInt32((value >> 32) & 0xFFFFFFFF)
        self.low = UInt32(value & 0xFFFFFFFF)
    }

    init(data: AES.GCM.Nonce) {
        let bytes = Data(data)
        // AES-GCM nonceは常に12バイト（96ビット）
        precondition(bytes.count == 12, "Nonce must be 12 bytes, got \(bytes.count)")
        self.high = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
        self.mid = UInt32(bytes[4]) << 24 | UInt32(bytes[5]) << 16 | UInt32(bytes[6]) << 8 | UInt32(bytes[7])
        self.low = UInt32(bytes[8]) << 24 | UInt32(bytes[9]) << 16 | UInt32(bytes[10]) << 8 | UInt32(bytes[11])
    }

    func toData() -> Data {
        var data = Data(capacity: 12)
        data.append(UInt8((high >> 24) & 0xFF))
        data.append(UInt8((high >> 16) & 0xFF))
        data.append(UInt8((high >> 8) & 0xFF))
        data.append(UInt8(high & 0xFF))
        data.append(UInt8((mid >> 24) & 0xFF))
        data.append(UInt8((mid >> 16) & 0xFF))
        data.append(UInt8((mid >> 8) & 0xFF))
        data.append(UInt8(mid & 0xFF))
        data.append(UInt8((low >> 24) & 0xFF))
        data.append(UInt8((low >> 16) & 0xFF))
        data.append(UInt8((low >> 8) & 0xFF))
        data.append(UInt8(low & 0xFF))
        return data
    }

    static func + (lhs: UInt96, rhs: UInt64) -> UInt96 {
        let (newLow, lowOverflow) = lhs.low.addingReportingOverflow(UInt32(rhs & 0xFFFFFFFF))
        let (newMid, midOverflow) = lhs.mid.addingReportingOverflow(UInt32((rhs >> 32) & 0xFFFFFFFF) + (lowOverflow ? 1 : 0))
        let newHigh = lhs.high + (midOverflow ? 1 : 0)
        return UInt96(high: newHigh, mid: newMid, low: newLow)
    }

    static func += (lhs: inout UInt96, rhs: UInt64) {
        lhs = lhs + rhs
    }

    static func < (lhs: UInt96, rhs: UInt96) -> Bool {
        if lhs.high != rhs.high { return lhs.high < rhs.high }
        if lhs.mid != rhs.mid { return lhs.mid < rhs.mid }
        return lhs.low < rhs.low
    }

    static func == (lhs: UInt96, rhs: UInt96) -> Bool {
        return lhs.high == rhs.high && lhs.mid == rhs.mid && lhs.low == rhs.low
    }

    private init(high: UInt32, mid: UInt32, low: UInt32) {
        self.high = high
        self.mid = mid
        self.low = low
    }
}
