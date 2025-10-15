import Testing
import Foundation
@testable import AirBridgeCore
@testable import AirBridgeKit

/// Phase 1 テスト: BridgeSession 型定義
/// セッション状態とデータ構造のテスト
@Suite("BridgeSession Tests")
struct BridgeSessionTests {

    @Test("BridgeSession initialization")
    func testBridgeSessionInitialization() async throws {
        // Given
        let sessionId = UUID()
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x01, count: 32),
            timestamp: Date()
        )

        // When
        let session = BridgeSession(
            id: sessionId,
            peerInfo: peerInfo,
            state: .idle
        )

        // Then
        #expect(session.id == sessionId)
        #expect(session.peerInfo.peerId == peerInfo.peerId)
        #expect(session.state == .idle)
    }

    @Test("BridgeSession state transitions")
    func testBridgeSessionStateTransitions() async throws {
        // Given
        let session = BridgeSession(
            id: UUID(),
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x02, count: 32),
                timestamp: Date()
            ),
            state: .idle
        )

        // When/Then - verify state transitions
        #expect(session.state == .idle)

        // Note: State mutation would be handled by AirBridgeManager
        // This test verifies the type can represent all states
        let connectingSession = BridgeSession(
            id: session.id,
            peerInfo: session.peerInfo,
            state: .connecting
        )
        #expect(connectingSession.state == .connecting)

        let connectedSession = BridgeSession(
            id: session.id,
            peerInfo: session.peerInfo,
            state: .connected
        )
        #expect(connectedSession.state == .connected)

        let failedSession = BridgeSession(
            id: session.id,
            peerInfo: session.peerInfo,
            state: .failed
        )
        #expect(failedSession.state == .failed)

        let closedSession = BridgeSession(
            id: session.id,
            peerInfo: session.peerInfo,
            state: .closed
        )
        #expect(closedSession.state == .closed)
    }

    @Test("BridgeSession Sendable conformance")
    func testBridgeSessionSendable() async throws {
        // Given
        let session = BridgeSession(
            id: UUID(),
            peerInfo: PeerInfo(
                peerId: UUID(),
                publicKey: Data(repeating: 0x03, count: 32),
                timestamp: Date()
            ),
            state: .connected
        )

        // When - send across actor boundary
        let task = Task {
            return session
        }
        let result = await task.value

        // Then
        #expect(result.id == session.id)
        #expect(result.state == session.state)
    }

    @Test("BridgeSession with different peer info")
    func testBridgeSessionWithDifferentPeerInfo() async throws {
        // Given
        let peerInfo1 = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x04, count: 32),
            timestamp: Date()
        )
        let peerInfo2 = PeerInfo(
            peerId: UUID(),
            publicKey: Data(repeating: 0x05, count: 32),
            timestamp: Date()
        )

        // When
        let session1 = BridgeSession(id: UUID(), peerInfo: peerInfo1, state: .idle)
        let session2 = BridgeSession(id: UUID(), peerInfo: peerInfo2, state: .idle)

        // Then - sessions should be independent
        #expect(session1.peerInfo.peerId != session2.peerInfo.peerId)
        #expect(session1.id != session2.id)
    }

    @Test("BridgeSession contains valid PeerInfo")
    func testBridgeSessionContainsValidPeerInfo() async throws {
        // Given
        let publicKey = Data(repeating: 0x06, count: 32)
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: publicKey,
            timestamp: Date()
        )

        // When
        let session = BridgeSession(
            id: UUID(),
            peerInfo: peerInfo,
            state: .idle
        )

        // Then - verify peerInfo integrity
        #expect(session.peerInfo.publicKey.count == 32)
        #expect(session.peerInfo.publicKey == publicKey)
    }
}
