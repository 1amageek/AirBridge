import Testing
import Foundation
@testable import AirBridgeKit

/// Phase 1 テスト: エラー型定義
/// AirBridgeError のテスト
@Suite("Errors Tests")
struct ErrorsTests {

    @Test("AirBridgeError cryptoError case")
    func testCryptoError() async throws {
        // Given
        let underlyingError = NSError(domain: "test", code: 1, userInfo: nil)

        // When
        let error = AirBridgeError.cryptoError(underlyingError)

        // Then
        switch error {
        case .cryptoError(let wrapped):
            #expect(wrapped.localizedDescription == underlyingError.localizedDescription)
        default:
            Issue.record("Expected cryptoError case")
        }
    }

    @Test("AirBridgeError networkError case")
    func testNetworkError() async throws {
        // Given
        let reason = "Connection timeout"

        // When
        let error = AirBridgeError.networkError(reason)

        // Then
        switch error {
        case .networkError(let message):
            #expect(message == reason)
        default:
            Issue.record("Expected networkError case")
        }
    }

    @Test("AirBridgeError invalidConfiguration case")
    func testInvalidConfiguration() async throws {
        // Given
        let reason = "Missing public key"

        // When
        let error = AirBridgeError.invalidConfiguration(reason)

        // Then
        switch error {
        case .invalidConfiguration(let message):
            #expect(message == reason)
        default:
            Issue.record("Expected invalidConfiguration case")
        }
    }

    @Test("AirBridgeError connectionFailed case")
    func testConnectionFailed() async throws {
        // Given
        let reason = "NAT traversal failed"

        // When
        let error = AirBridgeError.connectionFailed(reason)

        // Then
        switch error {
        case .connectionFailed(let message):
            #expect(message == reason)
        default:
            Issue.record("Expected connectionFailed case")
        }
    }

    @Test("AirBridgeError handshakeFailed case")
    func testHandshakeFailed() async throws {
        // Given
        let reason = "Invalid handshake message"

        // When
        let error = AirBridgeError.handshakeFailed(reason)

        // Then
        switch error {
        case .handshakeFailed(let message):
            #expect(message == reason)
        default:
            Issue.record("Expected handshakeFailed case")
        }
    }

    @Test("AirBridgeError sessionNotFound case")
    func testSessionNotFound() async throws {
        // Given
        let sessionId = UUID()

        // When
        let error = AirBridgeError.sessionNotFound(sessionId)

        // Then
        switch error {
        case .sessionNotFound(let id):
            #expect(id == sessionId)
        default:
            Issue.record("Expected sessionNotFound case")
        }
    }

    @Test("AirBridgeError timeout case")
    func testTimeout() async throws {
        // Given
        let operation = "connection"

        // When
        let error = AirBridgeError.timeout(operation)

        // Then
        switch error {
        case .timeout(let op):
            #expect(op == operation)
        default:
            Issue.record("Expected timeout case")
        }
    }

    @Test("AirBridgeError invalidQRCode case")
    func testInvalidQRCode() async throws {
        // Given
        let reason = "Invalid Base64 encoding"

        // When
        let error = AirBridgeError.invalidQRCode(reason)

        // Then
        switch error {
        case .invalidQRCode(let message):
            #expect(message == reason)
        default:
            Issue.record("Expected invalidQRCode case")
        }
    }

    @Test("AirBridgeError Sendable conformance")
    func testAirBridgeErrorSendable() async throws {
        // Given
        let error = AirBridgeError.networkError("test error")

        // When - send across actor boundary
        let task = Task {
            return error
        }
        let result = await task.value

        // Then
        switch result {
        case .networkError(let message):
            #expect(message == "test error")
        default:
            Issue.record("Expected networkError case")
        }
    }

    @Test("AirBridgeError can be thrown")
    func testAirBridgeErrorCanBeThrown() async throws {
        // Given
        func throwingFunction() throws {
            throw AirBridgeError.connectionFailed("test")
        }

        // When/Then
        do {
            try throwingFunction()
            Issue.record("Expected error to be thrown")
        } catch let error as AirBridgeError {
            switch error {
            case .connectionFailed(let reason):
                #expect(reason == "test")
            default:
                Issue.record("Expected connectionFailed case")
            }
        }
    }
}
