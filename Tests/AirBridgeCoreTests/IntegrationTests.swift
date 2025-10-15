import Testing
import Foundation
@testable import AirBridgeCore
@testable import AirBridgeCrypto
@testable import AirBridgeTransport
@testable import AirBridgeQR
@testable import AirBridgeKit

/// 統合テスト: エンドツーエンドのデータフロー
@Suite("Integration Tests")
struct IntegrationTests {

    @Test("End-to-end encrypted data exchange",
          .disabled("Requires actual network connection - run manually"))
    func testEndToEndEncryptedDataExchange() async throws {
        // Given - ホストとクライアントのマネージャー
        let hostManager = AirBridgeManager()
        let clientManager = AirBridgeManager()

        // When - ホストがセッションを開始
        let (hostSessionId, qrData) = try await hostManager.startHostSession(
            user: "testuser",
            host: "testhost"
        )

        #expect(qrData.peerInfo.peerId == hostSessionId)

        // QRコードのエンコード/デコードをテスト
        let qrURLString = try qrData.toURLString()
        let decodedQRData = try QRCodeData.fromURLString(qrURLString)

        #expect(decodedQRData.peerInfo.publicKey == qrData.peerInfo.publicKey)
        #expect(decodedQRData.endpoint.host == qrData.endpoint.host)
        #expect(decodedQRData.endpoint.port == qrData.endpoint.port)

        // Then - セッションが作成されたことを確認
        let hostSessions = await hostManager.getSessions()
        #expect(hostSessions.count == 1)
        #expect(hostSessions.first?.id == hostSessionId)
    }

    @Test("Encrypted message send and receive")
    func testEncryptedMessageSendReceive() async throws {
        // Given - 暗号化セッションの基本テスト
        let aliceKeyPair = KeyPair()
        let bobKeyPair = KeyPair()

        let alice = NoiseProtocol(
            keyPair: aliceKeyPair,
            role: .initiator(remotePublicKey: bobKeyPair.publicKey)
        )
        let bob = NoiseProtocol(keyPair: bobKeyPair, role: .responder)

        // Handshake
        let aliceHandshake = try await alice.createHandshakeMessage()
        let bobHandshake = try await bob.createHandshakeMessage()

        _ = try await bob.processHandshakeMessage(aliceHandshake)
        _ = try await alice.processHandshakeMessage(bobHandshake)

        // Derive keys
        let aliceSendKey = try await alice.deriveSendKey()
        let aliceReceiveKey = try await alice.deriveReceiveKey()
        let bobSendKey = try await bob.deriveSendKey()
        let bobReceiveKey = try await bob.deriveReceiveKey()

        // Create crypto sessions
        let aliceCrypto = CryptoSession(sendKey: aliceSendKey, receiveKey: aliceReceiveKey)
        let bobCrypto = CryptoSession(sendKey: bobSendKey, receiveKey: bobReceiveKey)

        // When - Alice sends message to Bob
        let message = "Hello from Alice!".data(using: .utf8)!
        let encrypted = try await aliceCrypto.encrypt(message)

        // Bob receives and decrypts
        let decrypted = try await bobCrypto.decrypt(encrypted)

        // Then
        #expect(decrypted == message)
        #expect(String(data: decrypted, encoding: .utf8) == "Hello from Alice!")
    }

    @Test("QR code data encoding and decoding")
    func testQRCodeDataEncodingDecoding() async throws {
        // Given
        let keyPair = KeyPair()
        let peerInfo = PeerInfo(
            peerId: UUID(),
            publicKey: keyPair.publicKey,
            timestamp: Date()
        )
        let endpoint = PeerEndpoint(host: "192.168.1.100", port: 19302)
        let qrData = QRCodeData(peerInfo: peerInfo, endpoint: endpoint)

        // When
        let urlString = try qrData.toURLString()
        let decoded = try QRCodeData.fromURLString(urlString)

        // Then
        #expect(decoded.peerInfo.peerId == peerInfo.peerId)
        #expect(decoded.peerInfo.publicKey == peerInfo.publicKey)
        #expect(decoded.endpoint.host == endpoint.host)
        #expect(decoded.endpoint.port == endpoint.port)
    }

    @Test("Session lifecycle management",
          .disabled("Requires actual network connection - run manually"))
    func testSessionLifecycleManagement() async throws {
        // Given
        let manager = AirBridgeManager()

        // When - セッション開始
        let (sessionId, _) = try await manager.startHostSession(
            user: "user",
            host: "host"
        )

        // Then - セッションが存在
        var sessions = await manager.getSessions()
        #expect(sessions.count == 1)
        #expect(sessions.first?.id == sessionId)

        // When - セッション停止
        try await manager.stopSession(id: sessionId)

        // Then - セッション状態が更新
        sessions = await manager.getSessions()
        #expect(sessions.first?.state == .closed)
    }
}
