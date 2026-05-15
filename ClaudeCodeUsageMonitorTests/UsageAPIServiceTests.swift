import XCTest
@testable import ClaudeCodeUsageMonitor

final class UsageAPIServiceTests: XCTestCase {

    private var service: UsageAPIService!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        service = UsageAPIService(session: session)
    }

    override func tearDown() {
        MockURLProtocol.handler = nil
        service = nil
        super.tearDown()
    }

    // MARK: - 200 Happy Path

    func test_fetch_returns_decoded_limits_on_200() async throws {
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.url, APIConfig.usageEndpoint)
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), APIConfig.anthropicBetaHeader)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), APIConfig.userAgent)
            return (Self.response(status: 200, headers: nil, url: request.url!),
                    Self.sampleJSON.data(using: .utf8)!)
        }

        let limits = try await service.fetchUsageLimits(token: "test-token")

        XCTAssertEqual(limits.fiveHour.utilization, 6.0)
        XCTAssertEqual(limits.sevenDay.utilization, 35.0)
        XCTAssertEqual(limits.sevenDayOpus?.utilization, 0.0)
        XCTAssertNotNil(limits.fiveHour.resetsAt)
        XCTAssertNotNil(limits.sevenDay.resetsAt)
        XCTAssertNil(limits.sevenDayOpus?.resetsAt)
    }

    // MARK: - Opus null resets_at

    func test_fetch_handles_null_resets_at_for_opus() async throws {
        MockURLProtocol.handler = { request in
            (Self.response(status: 200, headers: nil, url: request.url!),
             Self.sampleJSON.data(using: .utf8)!)
        }
        let limits = try await service.fetchUsageLimits(token: "x")
        XCTAssertNil(limits.sevenDayOpus?.resetsAt, "Opus.resets_at must decode as nil when JSON is null")
    }

    func test_fetch_handles_null_seven_day_opus_object() async throws {
        let json = """
        {
          "five_hour": { "utilization": 6.0, "resets_at": "2025-11-04T04:59:59.943648+00:00" },
          "seven_day": { "utilization": 35.0, "resets_at": "2025-11-06T03:59:59.943679+00:00" },
          "seven_day_opus": null
        }
        """
        MockURLProtocol.handler = { request in
            (Self.response(status: 200, headers: nil, url: request.url!),
             json.data(using: .utf8)!)
        }
        let limits = try await service.fetchUsageLimits(token: "x")
        XCTAssertNil(limits.sevenDayOpus, "seven_day_opus must decode as nil when entire object is null")
    }

    // MARK: - 401

    func test_fetch_throws_unauthorized_on_401() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 401, headers: nil, url: request.url!), Data())
        }
        await assertThrows(.unauthorized) {
            _ = try await self.service.fetchUsageLimits(token: "x")
        }
    }

    // MARK: - 403

    func test_fetch_throws_forbidden_on_403() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 403, headers: nil, url: request.url!), Data())
        }
        await assertThrows(.forbidden) {
            _ = try await self.service.fetchUsageLimits(token: "x")
        }
    }

    // MARK: - 429 with Retry-After

    func test_fetch_throws_rateLimited_with_retryAfter_on_429() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 429, headers: ["Retry-After": "42"], url: request.url!), Data())
        }
        await assertThrows(.rateLimited(retryAfter: 42)) {
            _ = try await self.service.fetchUsageLimits(token: "x")
        }
    }

    func test_fetch_throws_rateLimited_nil_when_no_retryAfter() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 429, headers: nil, url: request.url!), Data())
        }
        await assertThrows(.rateLimited(retryAfter: nil)) {
            _ = try await self.service.fetchUsageLimits(token: "x")
        }
    }

    // MARK: - 500

    func test_fetch_throws_serverError_on_500() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 500, headers: nil, url: request.url!), Data())
        }
        await assertThrows(.serverError(status: 500)) {
            _ = try await self.service.fetchUsageLimits(token: "x")
        }
    }

    // MARK: - Malformed JSON

    func test_fetch_throws_decoding_on_malformed_json() async {
        MockURLProtocol.handler = { request in
            (Self.response(status: 200, headers: nil, url: request.url!),
             Data("not really json".utf8))
        }
        do {
            _ = try await service.fetchUsageLimits(token: "x")
            XCTFail("Expected decoding error")
        } catch let UsageAPIError.decoding(message) {
            XCTAssertFalse(message.isEmpty)
        } catch {
            XCTFail("Expected UsageAPIError.decoding, got \(error)")
        }
    }

    // MARK: - ISO8601 microsecond parsing

    func test_iso8601_parses_microsecond_precision() {
        let raw = "2025-11-04T04:59:59.943648+00:00"
        XCTAssertNotNil(ISO8601Parsing.parse(raw))
    }

    func test_iso8601_parses_millisecond_precision() {
        let raw = "2025-11-04T04:59:59.943+00:00"
        XCTAssertNotNil(ISO8601Parsing.parse(raw))
    }

    func test_iso8601_parses_without_fractional() {
        let raw = "2025-11-04T04:59:59+00:00"
        XCTAssertNotNil(ISO8601Parsing.parse(raw))
    }

    // MARK: - Helpers

    private func assertThrows(
        _ expected: UsageAPIError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ block: () async throws -> Void
    ) async {
        do {
            try await block()
            XCTFail("Expected to throw \(expected)", file: file, line: line)
        } catch let error as UsageAPIError {
            XCTAssertEqual(error, expected, file: file, line: line)
        } catch {
            XCTFail("Expected UsageAPIError.\(expected), got \(error)", file: file, line: line)
        }
    }

    private static func response(status: Int, headers: [String: String]?, url: URL) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    private static let sampleJSON: String = """
    {
      "five_hour": {
        "utilization": 6.0,
        "resets_at": "2025-11-04T04:59:59.943648+00:00"
      },
      "seven_day": {
        "utilization": 35.0,
        "resets_at": "2025-11-06T03:59:59.943679+00:00"
      },
      "seven_day_opus": {
        "utilization": 0.0,
        "resets_at": null
      }
    }
    """
}

// MARK: - MockURLProtocol

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
