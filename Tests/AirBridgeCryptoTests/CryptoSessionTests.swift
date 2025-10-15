import Testing
import Foundation
import Crypto
@testable import AirBridgeCrypto
@testable import AirBridgeKit

/// Phase 3 テスト: CryptoSession 暗号化/復号化
/// AES-GCM によるデータ暗号化・復号化のテスト
@Suite("CryptoSession Tests")
struct CryptoSessionTests {

    @Test("CryptoSession initialization with encryption key")
    func testCryptoSessionInitialization() async throws {
        // Given
        let encryptionKey = SymmetricKey(size: .bits256)

        // When
        let session = await CryptoSession(sendKey: encryptionKey, receiveKey: encryptionKey)

        // Then - session should be created successfully
        #expect(await session != nil)
    }

    @Test("CryptoSession encrypts data")
    func testEncryptData() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let plaintext = "Hello, AirBridge!".data(using: .utf8)!

        // When
        let ciphertext = try await session.encrypt(plaintext)

        // Then
        #expect(ciphertext.count > plaintext.count, "Ciphertext should be larger due to authentication tag")
        #expect(ciphertext != plaintext, "Ciphertext should differ from plaintext")
    }

    @Test("CryptoSession decrypts data")
    func testDecryptData() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let plaintext = "Hello, AirBridge!".data(using: .utf8)!
        let ciphertext = try await session.encrypt(plaintext)

        // When
        let decrypted = try await session.decrypt(ciphertext)

        // Then
        #expect(decrypted == plaintext, "Decrypted data should match original plaintext")
    }

    @Test("CryptoSession encrypt-decrypt round-trip")
    func testEncryptDecryptRoundTrip() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let original = "Test message with special chars: 日本語 🎉".data(using: .utf8)!

        // When
        let encrypted = try await session.encrypt(original)
        let decrypted = try await session.decrypt(encrypted)

        // Then
        #expect(decrypted == original)
        let decryptedString = String(data: decrypted, encoding: .utf8)
        #expect(decryptedString == "Test message with special chars: 日本語 🎉")
    }

    @Test("CryptoSession encrypts same data to different ciphertexts")
    func testEncryptProducesDifferentCiphertexts() async throws {
        // Given - same key and plaintext
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let plaintext = "Same message".data(using: .utf8)!

        // When - encrypt twice
        let ciphertext1 = try await session.encrypt(plaintext)
        let ciphertext2 = try await session.encrypt(plaintext)

        // Then - different nonces should produce different ciphertexts
        #expect(ciphertext1 != ciphertext2, "Same plaintext should encrypt to different ciphertexts due to random nonce")

        // But both should decrypt to same plaintext
        let decrypted1 = try await session.decrypt(ciphertext1)
        let decrypted2 = try await session.decrypt(ciphertext2)
        #expect(decrypted1 == plaintext)
        #expect(decrypted2 == plaintext)
    }

    @Test("CryptoSession rejects tampered ciphertext")
    func testRejectsTamperedCiphertext() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let plaintext = "Secret message".data(using: .utf8)!
        var ciphertext = try await session.encrypt(plaintext)

        // When - tamper with ciphertext
        ciphertext[0] ^= 0xFF

        // Then - decryption should fail
        await #expect(throws: Error.self) {
            try await session.decrypt(ciphertext)
        }
    }

    @Test("CryptoSession handles empty data")
    func testHandlesEmptyData() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let emptyData = Data()

        // When
        let encrypted = try await session.encrypt(emptyData)
        let decrypted = try await session.decrypt(encrypted)

        // Then
        #expect(decrypted == emptyData)
        #expect(decrypted.count == 0)
    }

    @Test("CryptoSession handles large data")
    func testHandlesLargeData() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let session = await CryptoSession(sendKey: key, receiveKey: key)
        let largeData = Data(repeating: 0x42, count: 1_000_000) // 1MB

        // When
        let encrypted = try await session.encrypt(largeData)
        let decrypted = try await session.decrypt(encrypted)

        // Then
        #expect(decrypted == largeData)
        #expect(decrypted.count == 1_000_000)
    }

    @Test("CryptoSession bidirectional encryption with different keys")
    func testBidirectionalEncryptionWithDifferentKeys() async throws {
        // Given - Alice and Bob with different send/receive keys
        let aliceSendKey = SymmetricKey(size: .bits256)
        let bobSendKey = SymmetricKey(size: .bits256)

        let aliceSession = await CryptoSession(sendKey: aliceSendKey, receiveKey: bobSendKey)
        let bobSession = await CryptoSession(sendKey: bobSendKey, receiveKey: aliceSendKey)

        // When - Alice sends to Bob
        let aliceMessage = "Hello Bob!".data(using: .utf8)!
        let aliceCiphertext = try await aliceSession.encrypt(aliceMessage)
        let bobDecrypted = try await bobSession.decrypt(aliceCiphertext)

        // Then
        #expect(bobDecrypted == aliceMessage)

        // When - Bob sends to Alice
        let bobMessage = "Hello Alice!".data(using: .utf8)!
        let bobCiphertext = try await bobSession.encrypt(bobMessage)
        let aliceDecrypted = try await aliceSession.decrypt(bobCiphertext)

        // Then
        #expect(aliceDecrypted == bobMessage)
    }
}
