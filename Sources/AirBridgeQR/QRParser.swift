import Foundation

/// QR コードパーサー
/// QR コード文字列から QRCodeData をデコード
public struct QRParser {
    /// QR コード文字列をパース
    /// - Parameter string: QR コード文字列（URL 形式）
    /// - Returns: パースされた QRCodeData
    /// - Throws: パースエラー
    public static func parse(_ string: String) throws -> QRCodeData {
        return try QRCodeData.fromURLString(string)
    }
}
