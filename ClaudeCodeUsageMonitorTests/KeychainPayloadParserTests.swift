import XCTest
@testable import ClaudeCodeUsageMonitor

final class KeychainPayloadParserTests: XCTestCase {

    // MARK: - Happy Path

    func test_parse_returns_payload_with_all_fields() throws {
        let json = """
        {
          "claudeAiOauth": {
            "accessToken": "sk-ant-oat01-abc123",
            "refreshToken": "sk-ant-ort01-def456",
            "expiresAt": 1762310400
          }
        }
        """.data(using: .utf8)!

        let payload = try KeychainPayloadParser.parse(json)

        XCTAssertEqual(payload.accessToken, "sk-ant-oat01-abc123")
        XCTAssertEqual(payload.refreshToken, "sk-ant-ort01-def456")
        XCTAssertEqual(payload.expiresAt, 1762310400)
    }

    func test_parse_accepts_minimal_payload_with_only_accessToken() throws {
        let json = """
        {
          "claudeAiOauth": {
            "accessToken": "sk-ant-oat01-minimum"
          }
        }
        """.data(using: .utf8)!

        let payload = try KeychainPayloadParser.parse(json)

        XCTAssertEqual(payload.accessToken, "sk-ant-oat01-minimum")
        XCTAssertNil(payload.refreshToken)
        XCTAssertNil(payload.expiresAt)
    }

    func test_parse_ignores_unknown_fields() throws {
        let json = """
        {
          "claudeAiOauth": {
            "accessToken": "sk-ant-oat01-xyz",
            "refreshToken": "sk-ant-ort01-zzz",
            "expiresAt": 1762310400,
            "scope": "user:inference",
            "subscriptionType": "pro"
          },
          "otherKey": "ignored"
        }
        """.data(using: .utf8)!

        let payload = try KeychainPayloadParser.parse(json)
        XCTAssertEqual(payload.accessToken, "sk-ant-oat01-xyz")
    }

    // MARK: - Error Cases

    func test_parse_throws_on_missing_envelope_key() {
        let json = """
        {
          "somethingElse": {
            "accessToken": "x"
          }
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try KeychainPayloadParser.parse(json)) { error in
            guard case let KeychainError.malformedPayload(message) = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
            XCTAssertFalse(message.isEmpty)
        }
    }

    func test_parse_throws_on_missing_accessToken() {
        let json = """
        {
          "claudeAiOauth": {
            "refreshToken": "only-refresh"
          }
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try KeychainPayloadParser.parse(json)) { error in
            guard case KeychainError.malformedPayload = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
        }
    }

    func test_parse_throws_on_null_accessToken() {
        let json = """
        {
          "claudeAiOauth": {
            "accessToken": null
          }
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try KeychainPayloadParser.parse(json)) { error in
            guard case KeychainError.malformedPayload = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
        }
    }

    func test_parse_throws_on_malformed_json() {
        let data = Data("not really json {{{".utf8)
        XCTAssertThrowsError(try KeychainPayloadParser.parse(data)) { error in
            guard case KeychainError.malformedPayload = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
        }
    }

    func test_parse_throws_on_empty_data() {
        XCTAssertThrowsError(try KeychainPayloadParser.parse(Data())) { error in
            guard case KeychainError.malformedPayload = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
        }
    }

    func test_parse_throws_when_accessToken_is_non_string() {
        let json = """
        {
          "claudeAiOauth": {
            "accessToken": 12345
          }
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try KeychainPayloadParser.parse(json)) { error in
            guard case KeychainError.malformedPayload = error else {
                return XCTFail("Expected .malformedPayload, got \(error)")
            }
        }
    }

    // MARK: - KeychainError Equatable sanity

    func test_keychainError_equatable_distinguishes_cases() {
        XCTAssertEqual(KeychainError.notFound, KeychainError.notFound)
        XCTAssertEqual(KeychainError.accessDenied, KeychainError.accessDenied)
        XCTAssertNotEqual(KeychainError.notFound, KeychainError.accessDenied)
        XCTAssertEqual(KeychainError.unexpectedStatus(-25300), KeychainError.unexpectedStatus(-25300))
        XCTAssertNotEqual(KeychainError.unexpectedStatus(-25300), KeychainError.unexpectedStatus(-1))
        XCTAssertEqual(
            KeychainError.malformedPayload(message: "x"),
            KeychainError.malformedPayload(message: "x")
        )
        XCTAssertNotEqual(
            KeychainError.malformedPayload(message: "x"),
            KeychainError.malformedPayload(message: "y")
        )
    }
}

final class SecurityToolOutputTests: XCTestCase {

    func test_decode_plainJSON_stripsTrailingNewline() {
        let json = #"{"claudeAiOauth":{"accessToken":"t"}}"#
        let data = SecurityToolOutput.decode(Data((json + "\n").utf8))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), json)
    }

    func test_decode_hexOutput_isConvertedToBytes() {
        // `security -w` gibt nicht druckbare Werte als Hex aus.
        let raw = Data(#"{"a":"ä"}"#.utf8)
        let hex = raw.map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(SecurityToolOutput.decode(Data((hex + "\n").utf8)), raw)
    }

    func test_decode_hexOutput_parsesAsPayload() throws {
        let raw = Data(#"{"claudeAiOauth":{"accessToken":"tök"}}"#.utf8)
        let hex = raw.map { String(format: "%02x", $0) }.joined()
        let payload = try KeychainPayloadParser.parse(SecurityToolOutput.decode(Data((hex + "\n").utf8)))
        XCTAssertEqual(payload.accessToken, "tök")
    }

    func test_decode_emptyOutput_yieldsEmptyData() {
        XCTAssertEqual(SecurityToolOutput.decode(Data("\n".utf8)), Data())
    }
}
