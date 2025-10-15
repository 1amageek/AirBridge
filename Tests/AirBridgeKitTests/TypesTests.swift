import Testing
import Foundation
@testable import AirBridgeKit

/// Phase 1 テスト: 型定義とデータ構造
/// AirBridgeKit の基本型（PeerInfo, ConnectionState, SendableError）のテスト
@Suite("Types Tests")
struct TypesTests {

    // MARK: - PeerInfo Tests

    @Test("PeerInfo initialization")
    func testPeerInfoInitialization() async throws {
        // Given
        let peerId = UUID()
        let publicKey = Data(repeating: 0x01, count: 32)

        // When
        let peerInfo = PeerInfo(
            peerId: peerId,
            publicKey: publicKey,
            timestamp: Date()
        )

        // Then
        #expect(peerInfo.peerId == peerId)
        #expect(peerInfo.publicKey == publicKey)
        #expect(peerInfo.publicKey.count == 32)
    }

    @Test("PeerInfo Codable encode")
    func testPeerInfoEncode() async throws {
        // Given
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x02, count: 32),
            timestamp: Date()
        )

        // When
        let encoder = JSONEncoder()
        let data = try encoder.encode(peerInfo)

        // Then
        #expect(data.count > 0)
    }

    @Test("PeerInfo Codable decode")
    func testPeerInfoDecode() async throws {
        // Given
        let original = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x03, count: 32),
            timestamp: Date()
        )
        let encoder = JSONEncoder()
        let data = try encoder.encode(original)

        // When
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(PeerInfo.self, from: data)

        // Then
        #expect(decoded.peerId == original.peerId)
        #expect(decoded.publicKey == original.publicKey)
    }

    @Test("PeerInfo Codable round-trip")
    func testPeerInfoRoundTrip() async throws {
        // Given
        let original = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x04, count: 32),
            timestamp: Date()
        )

        // When
        let encoder = JSONEncoder()
        let data = try encoder.encode(original)
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(PeerInfo.self, from: data)

        // Then
        #expect(decoded.peerId == original.peerId)
        #expect(decoded.publicKey == original.publicKey)
    }

    @Test("PeerInfo Hashable")
    func testPeerInfoHashable() async throws {
        // Given
        let peerId = UUID()
        let publicKey = Data(repeating: 0x05, count: 32)
        let peerInfo1 = PeerInfo(peerId: peerId, publicKey: publicKey, timestamp: Date())
        let peerInfo2 = PeerInfo(peerId: peerId, publicKey: publicKey, timestamp: Date())

        // When
        var set = Set<PeerInfo>()
        set.insert(peerInfo1)
        set.insert(peerInfo2)

        // Then - same peerId should result in only one entry
        #expect(set.count == 1)
    }

    @Test("PeerInfo Sendable conformance")
    func testPeerInfoSendable() async throws {
        // Given
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x06, count: 32),
            timestamp: Date()
        )

        // When - send across actor boundary
        let task = Task {
            return peerInfo
        }
        let result = await task.value

        // Then
        #expect(result.peerId == peerInfo.peerId)
    }

    // MARK: - ConnectionState Tests

    @Test("ConnectionState all cases")
    func testConnectionStateAllCases() async throws {
        // Given/When
        let states: [ConnectionState] = [
            .idle,
            .connecting,
            .connected,
            .failed,
            .closed
        ]

        // Then
        #expect(states.count == 5)
    }

    @Test("ConnectionState Sendable conformance")
    func testConnectionStateSendable() async throws {
        // Given
        let state: ConnectionState = .connected

        // When - send across actor boundary
        let task = Task {
            return state
        }
        let result = await task.value

        // Then
        #expect(result == .connected)
    }

    // MARK: - SendableError Tests

    @Test("SendableError wraps Error")
    func testSendableErrorWrapsError() async throws {
        // Given
        struct TestError: Error {
            let message: String
        }
        let originalError = TestError(message: "test error")

        // When
        let sendableError = SendableError(originalError)

        // Then
        #expect(sendableError.localizedDescription.contains("test error") ||
                sendableError.localizedDescription.contains("TestError"))
    }

    @Test("SendableError crosses actor boundary")
    func testSendableErrorCrossesActorBoundary() async throws {
        // Given
        struct TestError: Error {}
        let originalError = TestError()
        let sendableError = SendableError(originalError)

        // When - send across actor boundary
        let task = Task {
            return sendableError
        }
        let result = await task.value

        // Then
        #expect(result.localizedDescription == sendableError.localizedDescription)
    }
}
