import Testing
import Foundation
@testable import AirBridgeQR
@testable import AirBridgeKit
@testable import AirBridgeTransport

/// Phase 4 テスト: QRCodeData エンコード/デコード
/// QR コードデータの URL 形式変換のテスト
@Suite("QRCodeData Tests")
struct QRCodeDataTests {

    @Test("QRCodeData initialization")
    func testQRCodeDataInitialization() async throws {
        // Given
        let peerId = UUID()
        let publicKey = Data(repeating: 0x01, count: 32)
        let peerInfo = PeerInfo(peerId: peerId, publicKey: publicKey, timestamp: Date())
        let endpoint = PeerEndpoint(host: "192.168.1.100", port: 12345)

        // When
        let qrData = QRCodeData(peerInfo: peerInfo, endpoint: endpoint)

        // Then
        #expect(qrData.peerInfo.peerId == peerId)
        #expect(qrData.peerInfo.publicKey == publicKey)
        #expect(qrData.endpoint.host == "192.168.1.100")
        #expect(qrData.endpoint.port == 12345)
    }

    @Test("QRCodeData encodes to URL string")
    func testToURLString() async throws {
        // Given
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x02, count: 32),
            timestamp: Date()
        )
        let endpoint = PeerEndpoint(host: "203.0.113.42", port: 8080)
        let qrData = QRCodeData(peerInfo: peerInfo, endpoint: endpoint)

        // When
        let urlString = try qrData.toURLString()

        // Then
        #expect(urlString.hasPrefix("airbridge://"), "URL should start with airbridge:// scheme")
        #expect(urlString.count > 50, "URL should contain encoded data")
    }

    @Test("QRCodeData decodes from URL string")
    func testFromURLString() async throws {
        // Given
        let original = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x03, count: 32),
                timestamp: Date()
            ),
            endpoint: PeerEndpoint(host: "10.0.0.1", port: 3000)
        )
        let urlString = try original.toURLString()

        // When
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then
        #expect(decoded.peerInfo.peerId == original.peerInfo.peerId)
        #expect(decoded.peerInfo.publicKey == original.peerInfo.publicKey)
        #expect(decoded.endpoint.host == original.endpoint.host)
        #expect(decoded.endpoint.port == original.endpoint.port)
    }

    @Test("QRCodeData encode-decode round-trip")
    func testEncodeDecodeRoundTrip() async throws {
        // Given
        let original = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x04, count: 32),
                timestamp: Date()
            ),
            endpoint: PeerEndpoint(host: "172.16.0.50", port: 4444)
        )

        // When
        let urlString = try original.toURLString()
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then - verify all fields match
        #expect(decoded.peerInfo.peerId == original.peerInfo.peerId)
        #expect(decoded.peerInfo.publicKey == original.peerInfo.publicKey)
        #expect(decoded.endpoint.host == original.endpoint.host)
        #expect(decoded.endpoint.port == original.endpoint.port)
    }

    @Test("QRCodeData rejects invalid URL scheme")
    func testRejectsInvalidURLScheme() async throws {
        // Given
        let invalidURL = "https://example.com/invalid"

        // When/Then
        #expect(throws: Error.self) {
            try QRCodeData.fromURLString(invalidURL)
        }
    }

    @Test("QRCodeData rejects malformed Base64")
    func testRejectsMalformedBase64() async throws {
        // Given
        let invalidURL = "airbridge://invalid-base64-!@#$%"

        // When/Then
        #expect(throws: Error.self) {
            try QRCodeData.fromURLString(invalidURL)
        }
    }

    @Test("QRCodeData handles IPv6 addresses")
    func testHandlesIPv6Addresses() async throws {
        // Given
        let original = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x05, count: 32),
                timestamp: Date()
            ),
            endpoint: PeerEndpoint(host: "2001:db8::1", port: 9090)
        )

        // When
        let urlString = try original.toURLString()
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then
        #expect(decoded.endpoint.host == "2001:db8::1")
        #expect(decoded.endpoint.port == 9090)
    }

    @Test("QRCodeData preserves timestamp")
    func testPreservesTimestamp() async throws {
        // Given
        let timestamp = Date()
        let original = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x06, count: 32),
                timestamp: timestamp
            ),
            endpoint: PeerEndpoint(host: "192.168.1.1", port: 5000)
        )

        // When
        let urlString = try original.toURLString()
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then - timestamps should be close (within 1 second due to encoding precision)
        let timeDifference = abs(decoded.peerInfo.timestamp.timeIntervalSince(timestamp))
        #expect(timeDifference < 1.0, "Timestamp should be preserved within 1 second")
    }

    @Test("QRCodeData URL is URL-safe")
    func testURLIsSafe() async throws {
        // Given
        let qrData = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x07, count: 32),
                timestamp: Date()
            ),
            endpoint: PeerEndpoint(host: "198.51.100.10", port: 7777)
        )

        // When
        let urlString = try qrData.toURLString()

        // Then - should be a valid URL
        let url = URL(string: urlString)
        #expect(url != nil, "Generated string should be a valid URL")
        #expect(url?.scheme == "airbridge", "URL scheme should be 'airbridge'")
    }

    @Test("QRCodeData with maximum port number")
    func testWithMaximumPortNumber() async throws {
        // Given
        let original = QRCodeData(
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x08, count: 32),
                timestamp: Date()
            ),
            endpoint: PeerEndpoint(host: "192.168.1.1", port: 65535)
        )

        // When
        let urlString = try original.toURLString()
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then
        #expect(decoded.endpoint.port == 65535)
    }
}
