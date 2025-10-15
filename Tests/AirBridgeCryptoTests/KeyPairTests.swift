import Testing
import Foundation
import Crypto
@testable import AirBridgeCrypto

/// Phase 2 テスト: KeyPair 生成
/// Curve25519 鍵ペアの生成と検証
@Suite("KeyPair Tests")
struct KeyPairTests {

    @Test("KeyPair initialization generates valid keys")
    func testKeyPairInitialization() async throws {
        // When
        let keyPair = KeyPair()

        // Then
        #expect(keyPair.publicKey.count == 32, "Public key should be 32 bytes (Curve25519)")
    }

    @Test("KeyPair generates unique public keys")
    func testKeyPairGeneratesUniqueKeys() async throws {
        // Given
        let keyPair1 = KeyPair()
        let keyPair2 = KeyPair()

        // Then
        #expect(keyPair1.publicKey != keyPair2.publicKey, "Different KeyPair instances should have different public keys")
    }

    @Test("KeyPair public key is 32 bytes")
    func testKeyPairPublicKeySize() async throws {
        // Given
        let keyPair = KeyPair()

        // When
        let publicKeySize = keyPair.publicKey.count

        // Then
        #expect(publicKeySize == 32, "Curve25519 public key must be exactly 32 bytes")
    }

    @Test("KeyPair can be used across actor boundaries")
    func testKeyPairSendable() async throws {
        // Given
        let keyPair = KeyPair()

        // When - send across actor boundary
        let task = Task {
            return keyPair.publicKey
        }
        let publicKey = await task.value

        // Then
        #expect(publicKey.count == 32)
        #expect(publicKey == keyPair.publicKey)
    }

    @Test("Multiple KeyPair instances are independent")
    func testMultipleKeyPairsAreIndependent() async throws {
        // Given
        let keyPairs = (0..<10).map { _ in KeyPair() }

        // When - collect all public keys
        let publicKeys = keyPairs.map { $0.publicKey }
        let uniqueKeys = Set(publicKeys)

        // Then - all keys should be unique
        #expect(uniqueKeys.count == 10, "All generated public keys should be unique")
    }

    @Test("KeyPair public key is not all zeros")
    func testKeyPairPublicKeyNotAllZeros() async throws {
        // Given
        let keyPair = KeyPair()
        let allZeros = Data(repeating: 0, count: 32)

        // Then
        #expect(keyPair.publicKey != allZeros, "Public key should not be all zeros")
    }

    @Test("KeyPair can perform key agreement")
    func testKeyPairKeyAgreement() async throws {
        // Given
        let alice = KeyPair()
        let bob = KeyPair()

        // When - Alice computes shared secret with Bob's public key
        let aliceSharedSecret = try alice.sharedSecret(with: bob.publicKey)

        // Bob computes shared secret with Alice's public key
        let bobSharedSecret = try bob.sharedSecret(with: alice.publicKey)

        // Then - both should compute the same shared secret
        // SharedSecret型は直接比較できないので、HKDFで派生したキーを比較
        let aliceKey = aliceSharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data(),
            outputByteCount: 32
        )
        let bobKey = bobSharedSecret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data(),
            sharedInfo: Data(),
            outputByteCount: 32
        )
        #expect(aliceKey == bobKey, "Derived keys should match")
    }

    @Test("KeyPair rejects invalid public key for agreement")
    func testKeyPairRejectsInvalidPublicKey() async throws {
        // Given
        let keyPair = KeyPair()
        let invalidPublicKey = Data(repeating: 0, count: 32)

        // When/Then - should throw error
        #expect(throws: Error.self) {
            try keyPair.sharedSecret(with: invalidPublicKey)
        }
    }
}
