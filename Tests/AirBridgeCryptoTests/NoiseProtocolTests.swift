import Testing
import Foundation
import Crypto
@testable import AirBridgeCrypto
@testable import AirBridgeKit

/// Phase 2 テスト: NoiseProtocol ハンドシェイク（基礎）
/// 静的DH鍵交換 + QRコード事前共有公開鍵のハンドシェイク
@Suite("NoiseProtocol Tests - Handshake")
struct NoiseProtocolHandshakeTests {

    @Test("NoiseProtocol initiator creates handshake message")
    func testInitiatorCreatesHandshakeMessage() async throws {
        // Given
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))

        // When
        let handshakeMessage = try await noiseProtocol.createHandshakeMessage()

        // Then
        #expect(handshakeMessage.count == 32, "Handshake message should contain 32-byte public key")
    }

    @Test("NoiseProtocol responder creates handshake message")
    func testResponderCreatesHandshakeMessage() async throws {
        // Given
        let keyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .responder)

        // When
        let handshakeMessage = try await noiseProtocol.createHandshakeMessage()

        // Then
        #expect(handshakeMessage.count == 32, "Handshake message should contain 32-byte public key")
    }

    @Test("NoiseProtocol processes remote handshake message")
    func testProcessRemoteHandshakeMessage() async throws {
        // Given
        let localKeyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: localKeyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))

        // When
        let remotePublicKey = remoteKeyPair.publicKey
        let processedKey = try await noiseProtocol.processHandshakeMessage(remotePublicKey)

        // Then - processHandshakeMessage returns the verified public key
        #expect(processedKey.count == 32, "Processed public key should be 32 bytes")
        #expect(processedKey == remotePublicKey, "Should return the remote public key")
    }

    @Test("NoiseProtocol bidirectional handshake succeeds")
    func testBidirectionalHandshake() async throws {
        // Given - Alice (initiator) knows Bob's public key via QR code
        let aliceKeyPair = KeyPair()
        let bobKeyPair = KeyPair()
        let alice = NoiseProtocol(keyPair: aliceKeyPair, role: .initiator(remotePublicKey: bobKeyPair.publicKey))
        let bob = NoiseProtocol(keyPair: bobKeyPair, role: .responder)

        // When - Alice creates handshake message
        let aliceHandshake = try await alice.createHandshakeMessage()
        #expect(aliceHandshake.count == 32)

        // Bob creates handshake message
        let bobHandshake = try await bob.createHandshakeMessage()
        #expect(bobHandshake.count == 32)

        // Bob processes Alice's handshake
        _ = try await bob.processHandshakeMessage(aliceHandshake)

        // Alice processes Bob's handshake (verifies it matches known key)
        _ = try await alice.processHandshakeMessage(bobHandshake)

        // Then - both should derive the same encryption keys from shared secret
        let aliceSendKey = try await alice.deriveSendKey()
        let aliceReceiveKey = try await alice.deriveReceiveKey()
        let bobSendKey = try await bob.deriveSendKey()
        let bobReceiveKey = try await bob.deriveReceiveKey()

        // Keys should be complementary (Alice's send == Bob's receive, etc.)
        #expect(aliceSendKey == bobReceiveKey, "Alice's send key should equal Bob's receive key")
        #expect(aliceReceiveKey == bobSendKey, "Alice's receive key should equal Bob's send key")
    }

    @Test("NoiseProtocol rejects invalid handshake message")
    func testRejectsInvalidHandshakeMessage() async throws {
        // Given
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))
        let invalidMessage = Data(repeating: 0, count: 32)

        // When/Then - should throw error
        await #expect(throws: Error.self) {
            try await noiseProtocol.processHandshakeMessage(invalidMessage)
        }
    }

    @Test("NoiseProtocol handshake message is not all zeros")
    func testHandshakeMessageNotAllZeros() async throws {
        // Given
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))
        let allZeros = Data(repeating: 0, count: 32)

        // When
        let handshakeMessage = try await noiseProtocol.createHandshakeMessage()

        // Then
        #expect(handshakeMessage != allZeros, "Handshake message should not be all zeros")
    }

    @Test("NoiseProtocol different roles create different protocols")
    func testDifferentRolesCreateDifferentProtocols() async throws {
        // Given
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let initiator = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))
        let responder = NoiseProtocol(keyPair: keyPair, role: .responder)

        // When
        let initiatorHandshake = try await initiator.createHandshakeMessage()
        let responderHandshake = try await responder.createHandshakeMessage()

        // Then - same key pair should produce same public key
        #expect(initiatorHandshake == responderHandshake, "Same KeyPair should produce same handshake message")
    }

    @Test("NoiseProtocol can be used across actor boundaries")
    func testNoiseProtocolSendable() async throws {
        // Given
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))

        // When - use across actor boundary
        let task = Task {
            return try await noiseProtocol.createHandshakeMessage()
        }
        let handshakeMessage = try await task.value

        // Then
        #expect(handshakeMessage.count == 32)
    }
}
