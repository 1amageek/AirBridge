import Testing
import Foundation
import Crypto
@testable import AirBridgeCrypto
@testable import AirBridgeKit

/// Phase 3 テスト: NoiseProtocol 鍵派生（HKDF）
/// ハンドシェイク後の送信・受信キー派生
@Suite("NoiseProtocol Tests - Key Derivation")
struct NoiseProtocolKeyDerivationTests {

    @Test("NoiseProtocol derives encryption key from shared secret")
    func testDeriveEncryptionKey() async throws {
        // Given - complete handshake
        let aliceKeyPair = KeyPair()
        let bobKeyPair = KeyPair()
        let alice = NoiseProtocol(keyPair: aliceKeyPair, role: .initiator(remotePublicKey: bobKeyPair.publicKey))

        // When - handshake and derive key
        _ = try await alice.processHandshakeMessage(bobKeyPair.publicKey)
        let encryptionKey = try await alice.deriveEncryptionKey()

        // Then
        #expect(encryptionKey != nil)
    }

    @Test("NoiseProtocol derives send and receive keys")
    func testDeriveSendReceiveKeys() async throws {
        // Given - complete handshake
        let aliceKeyPair = KeyPair()
        let bobKeyPair = KeyPair()
        let alice = NoiseProtocol(keyPair: aliceKeyPair, role: .initiator(remotePublicKey: bobKeyPair.publicKey))

        // When - handshake
        _ = try await alice.processHandshakeMessage(bobKeyPair.publicKey)

        // Derive send and receive keys
        let sendKey = try await alice.deriveSendKey()
        let receiveKey = try await alice.deriveReceiveKey()

        // Then
        #expect(sendKey != receiveKey, "Send and receive keys should be different")
    }

    @Test("NoiseProtocol initiator and responder derive complementary keys")
    func testInitiatorResponderDeriveComplementaryKeys() async throws {
        // Given - Alice (initiator) knows Bob's public key via QR code
        let aliceKeyPair = KeyPair()
        let bobKeyPair = KeyPair()
        let alice = NoiseProtocol(keyPair: aliceKeyPair, role: .initiator(remotePublicKey: bobKeyPair.publicKey))
        let bob = NoiseProtocol(keyPair: bobKeyPair, role: .responder)

        // When - complete bidirectional handshake
        let aliceHandshake = try await alice.createHandshakeMessage()
        let bobHandshake = try await bob.createHandshakeMessage()

        // Bob and Alice process each other's handshake messages
        _ = try await bob.processHandshakeMessage(aliceHandshake)
        _ = try await alice.processHandshakeMessage(bobHandshake)

        // Derive keys
        let aliceSendKey = try await alice.deriveSendKey()
        let aliceReceiveKey = try await alice.deriveReceiveKey()
        let bobSendKey = try await bob.deriveSendKey()
        let bobReceiveKey = try await bob.deriveReceiveKey()

        // Then - Alice's send key should match Bob's receive key and vice versa
        #expect(aliceSendKey == bobReceiveKey, "Alice's send key should equal Bob's receive key")
        #expect(aliceReceiveKey == bobSendKey, "Alice's receive key should equal Bob's send key")
    }

    @Test("NoiseProtocol cannot derive keys before handshake")
    func testCannotDeriveKeysBeforeHandshake() async throws {
        // Given - no handshake completed
        let keyPair = KeyPair()
        let remoteKeyPair = KeyPair()
        let noiseProtocol = NoiseProtocol(keyPair: keyPair, role: .initiator(remotePublicKey: remoteKeyPair.publicKey))

        // When/Then - should throw error
        await #expect(throws: Error.self) {
            try await noiseProtocol.deriveEncryptionKey()
        }

        await #expect(throws: Error.self) {
            try await noiseProtocol.deriveSendKey()
        }

        await #expect(throws: Error.self) {
            try await noiseProtocol.deriveReceiveKey()
        }
    }
}
