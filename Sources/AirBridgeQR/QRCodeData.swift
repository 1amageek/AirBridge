import Foundation
import AirBridgeKit
import AirBridgeTransport

/// QR コードに含めるデータ構造
/// ピア情報とエンドポイント情報を URL 形式でエンコード
public struct QRCodeData: Codable, Sendable {
    /// ピア情報（公開鍵、ID、タイムスタンプ）
    public let peerInfo: PeerInfo

    /// ネットワークエンドポイント（STUN で取得）
    public let endpoint: PeerEndpoint

    /// 初期化
    /// - Parameters:
    ///   - peerInfo: ピア情報
    ///   - endpoint: ネットワークエンドポイント
    public init(peerInfo: PeerInfo, endpoint: PeerEndpoint) {
        self.peerInfo = peerInfo
        self.endpoint = endpoint
    }

    /// QRCodeData を URL 文字列にエンコード
    /// Format: airbridge://<base64-encoded-json>
    /// - Returns: URL 文字列
    /// - Throws: エンコードエラー
    public func toURLString() throws -> String {
        // JSON エンコード
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let jsonData = try encoder.encode(self)

        // Base64 URL-safe エンコード
        let base64String = jsonData.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        // URL 形式
        return "airbridge://\(base64String)"
    }

    /// URL 文字列から QRCodeData をデコード
    /// - Parameter urlString: URL 文字列
    /// - Returns: QRCodeData
    /// - Throws: デコードエラー
    public static func fromURLString(_ urlString: String) throws -> QRCodeData {
        // スキーム確認
        guard urlString.hasPrefix("airbridge://") else {
            throw AirBridgeError.invalidQRCode("Invalid URL scheme")
        }

        // Base64 部分を取得
        let base64Part = String(urlString.dropFirst("airbridge://".count))

        // Base64 URL-safe デコード（標準 Base64 に戻す）
        var base64String = base64Part
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        // パディングを追加
        let paddingLength = (4 - base64String.count % 4) % 4
        base64String += String(repeating: "=", count: paddingLength)

        // Base64 デコード
        guard let jsonData = Data(base64Encoded: base64String) else {
            throw AirBridgeError.invalidQRCode("Invalid Base64 encoding")
        }

        // JSON デコード
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let qrData = try decoder.decode(QRCodeData.self, from: jsonData)

        return qrData
    }
}
