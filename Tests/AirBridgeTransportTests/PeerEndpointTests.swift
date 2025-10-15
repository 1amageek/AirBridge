import Testing
import Foundation
@testable import AirBridgeTransport

/// Phase 1 テスト: PeerEndpoint 型定義
/// STUN で取得したエンドポイント情報のテスト
@Suite("PeerEndpoint Tests")
struct PeerEndpointTests {

    @Test("PeerEndpoint initialization")
    func testPeerEndpointInitialization() async throws {
        // Given
        let host = "192.168.1.100"
        let port: UInt16 = 12345

        // When
        let endpoint = PeerEndpoint(host: host, port: port)

        // Then
        #expect(endpoint.host == host)
        #expect(endpoint.port == port)
    }

    @Test("PeerEndpoint with IPv4 address")
    func testPeerEndpointWithIPv4() async throws {
        // Given
        let host = "203.0.113.42"
        let port: UInt16 = 8080

        // When
        let endpoint = PeerEndpoint(host: host, port: port)

        // Then
        #expect(endpoint.host == host)
        #expect(endpoint.port == port)
    }

    @Test("PeerEndpoint with IPv6 address")
    func testPeerEndpointWithIPv6() async throws {
        // Given
        let host = "2001:db8::1"
        let port: UInt16 = 9090

        // When
        let endpoint = PeerEndpoint(host: host, port: port)

        // Then
        #expect(endpoint.host == host)
        #expect(endpoint.port == port)
    }

    @Test("PeerEndpoint Codable encode")
    func testPeerEndpointEncode() async throws {
        // Given
        let endpoint = PeerEndpoint(host: "192.168.1.200", port: 54321)

        // When
        let encoder = JSONEncoder()
        let data = try encoder.encode(endpoint)

        // Then
        #expect(data.count > 0)

        // Verify JSON structure
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(json?["host"] as? String == "192.168.1.200")
        #expect(json?["port"] as? Int == 54321)
    }

    @Test("PeerEndpoint Codable decode")
    func testPeerEndpointDecode() async throws {
        // Given
        let original = PeerEndpoint(host: "10.0.0.1", port: 3000)
        let encoder = JSONEncoder()
        let data = try encoder.encode(original)

        // When
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(PeerEndpoint.self, from: data)

        // Then
        #expect(decoded.host == original.host)
        #expect(decoded.port == original.port)
    }

    @Test("PeerEndpoint Codable round-trip")
    func testPeerEndpointRoundTrip() async throws {
        // Given
        let original = PeerEndpoint(host: "172.16.0.50", port: 4444)

        // When
        let encoder = JSONEncoder()
        let data = try encoder.encode(original)
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(PeerEndpoint.self, from: data)

        // Then
        #expect(decoded.host == original.host)
        #expect(decoded.port == original.port)
    }

    @Test("PeerEndpoint Sendable conformance")
    func testPeerEndpointSendable() async throws {
        // Given
        let endpoint = PeerEndpoint(host: "198.51.100.10", port: 7777)

        // When - send across actor boundary
        let task = Task {
            return endpoint
        }
        let result = await task.value

        // Then
        #expect(result.host == endpoint.host)
        #expect(result.port == endpoint.port)
    }

    @Test("PeerEndpoint with maximum port number")
    func testPeerEndpointWithMaxPort() async throws {
        // Given
        let host = "192.168.1.1"
        let port: UInt16 = 65535

        // When
        let endpoint = PeerEndpoint(host: host, port: port)

        // Then
        #expect(endpoint.port == 65535)
    }

    @Test("PeerEndpoint with minimum port number")
    func testPeerEndpointWithMinPort() async throws {
        // Given
        let host = "192.168.1.1"
        let port: UInt16 = 1

        // When
        let endpoint = PeerEndpoint(host: host, port: port)

        // Then
        #expect(endpoint.port == 1)
    }

    @Test("PeerEndpoint equality")
    func testPeerEndpointEquality() async throws {
        // Given
        let endpoint1 = PeerEndpoint(host: "192.168.1.100", port: 8000)
        let endpoint2 = PeerEndpoint(host: "192.168.1.100", port: 8000)
        let endpoint3 = PeerEndpoint(host: "192.168.1.200", port: 8000)

        // When/Then
        #expect(endpoint1.host == endpoint2.host)
        #expect(endpoint1.port == endpoint2.port)
        #expect(endpoint1.host != endpoint3.host)
    }
}
