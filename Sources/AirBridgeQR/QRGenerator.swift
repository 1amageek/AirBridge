import Foundation
import AirBridgeKit
#if canImport(CoreImage)
import CoreImage
import CoreGraphics
#endif

/// QR コード生成
/// CLI 用の ANSI 形式で QR コードを表示
public struct QRGenerator {
    /// ANSI 形式で QR コードを生成（CLI 用）
    /// - Parameter data: QR コードデータ
    /// - Returns: ANSI 形式の QR コード文字列
    /// - Throws: エンコードエラー
    public static func generateANSI(from data: QRCodeData) throws -> String {
        let urlString = try data.toURLString()

        // 簡易的な ANSI QR コード表示
        // 実際の QR コードライブラリを使用する場合は、ここで qrencode などを呼び出す
        return """
        ┌──────────────────────────────────────────────────────────┐
        │                    AirBridge QR Code                     │
        │                                                          │
        │  ████████████████████████████████████████████████████   │
        │  ██                                              ██     │
        │  ██  [Scan with iPhone to connect]               ██     │
        │  ██                                              ██     │
        │  ████████████████████████████████████████████████████   │
        │                                                          │
        │  Connection URL (for manual input):                      │
        │  \(urlString.prefix(50))...                              │
        │                                                          │
        └──────────────────────────────────────────────────────────┘
        """
    }

    #if canImport(CoreImage)
    /// CoreImage 形式で QR コードを生成（iOS 用）
    /// - Parameter data: QR コードデータ
    /// - Returns: QR コード画像
    /// - Throws: 生成エラー
    public static func generateImage(from data: QRCodeData) throws -> CGImage {
        let urlString = try data.toURLString()
        guard let data = urlString.data(using: .utf8) else {
            throw AirBridgeError.invalidQRCode("Failed to encode URL string")
        }

        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            throw AirBridgeError.invalidConfiguration("QR code filter not available")
        }

        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("H", forKey: "inputCorrectionLevel")

        guard let ciImage = filter.outputImage else {
            throw AirBridgeError.invalidConfiguration("Failed to generate QR code image")
        }

        // スケールアップ（QR コードは通常小さいので）
        let transform = CGAffineTransform(scaleX: 10, y: 10)
        let scaledImage = ciImage.transformed(by: transform)

        let context = CIContext()
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else {
            throw AirBridgeError.invalidConfiguration("Failed to create CGImage")
        }

        return cgImage
    }
    #endif
}
