import XCTest
@testable import ClaudeCodeUsageMonitor

@MainActor
final class UsageViewModelTests: XCTestCase {

    // MARK: - Fixtures

    private static let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
    private static let sampleLimits = UsageLimits(
        fiveHour: .init(utilization: 12.5, resetsAt: Date(timeIntervalSince1970: 1_700_010_000)),
        sevenDay: .init(utilization: 40.0, resetsAt: Date(timeIntervalSince1970: 1_700_600_000)),
        sevenDayOpus: .init(utilization: 0.0, resetsAt: nil)
    )

    private func makeVM(
        api: MockAPI = MockAPI(),
        keychain: MockKeychain = MockKeychain()
    ) -> UsageViewModel {
        UsageViewModel(
            api: api,
            keychain: keychain,
            now: { Self.fixedNow },
            sleep: { _ in /* test sleep is a no-op */ }
        )
    }

    // MARK: - Happy Path

    func test_performRefresh_setsLoadedStateAndStoresLimits() async {
        let api = MockAPI()
        api.result = .success(Self.sampleLimits)
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .loaded(Self.sampleLimits))
        XCTAssertEqual(vm.limits, Self.sampleLimits)
        XCTAssertEqual(vm.lastUpdated, Self.fixedNow)
        XCTAssertNil(vm.nextRetryAt)
        XCTAssertFalse(vm.isAutoRefreshStopped)
    }

    func test_performRefresh_passesKeychainTokenToAPI() async {
        let keychain = MockKeychain()
        keychain.token = .success("the-bearer-token")
        let api = MockAPI()
        api.result = .success(Self.sampleLimits)
        let vm = makeVM(api: api, keychain: keychain)

        await vm.performRefresh()

        XCTAssertEqual(api.receivedTokens, ["the-bearer-token"])
    }

    // MARK: - 401 / 403 -> Stop

    func test_unauthorized_stopsAutoRefresh() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.unauthorized)
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.unauthorized))
        XCTAssertTrue(vm.isAutoRefreshStopped)
        XCTAssertNil(vm.nextRetryAt)
    }

    func test_forbidden_stopsAutoRefresh() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.forbidden)
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.forbidden))
        XCTAssertTrue(vm.isAutoRefreshStopped)
        XCTAssertNil(vm.nextRetryAt)
    }

    // MARK: - 429

    func test_rateLimited_withoutRetryAfter_startsBackoffAt30s() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.rateLimited(retryAfter: nil))
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.rateLimited(retryAfter: nil)))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
        XCTAssertFalse(vm.isAutoRefreshStopped)
    }

    func test_rateLimited_withRetryAfter_usesServerValue() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.rateLimited(retryAfter: 120))
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(120))
    }

    func test_rateLimited_retryAfterIsClampedToBackoffWindow() async {
        // Below floor (10s) -> clamp UP to 30
        let api1 = MockAPI()
        api1.result = .failure(UsageAPIError.rateLimited(retryAfter: 10))
        let vm1 = makeVM(api: api1)
        await vm1.performRefresh()
        XCTAssertEqual(vm1.nextRetryAt, Self.fixedNow.addingTimeInterval(30))

        // Above cap (600s) -> clamp DOWN to 300
        let api2 = MockAPI()
        api2.result = .failure(UsageAPIError.rateLimited(retryAfter: 600))
        let vm2 = makeVM(api: api2)
        await vm2.performRefresh()
        XCTAssertEqual(vm2.nextRetryAt, Self.fixedNow.addingTimeInterval(300))
    }

    // MARK: - 5xx + Backoff-Sequenz

    func test_serverError_advancesBackoffSequence() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.serverError(status: 503))
        let vm = makeVM(api: api)

        let expected: [TimeInterval] = [30, 60, 120, 240, 300, 300]
        for step in expected {
            await vm.performRefresh()
            XCTAssertEqual(
                vm.nextRetryAt,
                Self.fixedNow.addingTimeInterval(step),
                "Backoff step \(step)"
            )
        }
    }

    func test_success_resetsBackoff() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.serverError(status: 503))
        let vm = makeVM(api: api)

        await vm.performRefresh()
        await vm.performRefresh()
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(60))

        api.result = .success(Self.sampleLimits)
        await vm.performRefresh()
        XCTAssertEqual(vm.state, .loaded(Self.sampleLimits))
        XCTAssertNil(vm.nextRetryAt)

        // Folge-Fehler nach Erfolg startet wieder bei 30
        api.result = .failure(UsageAPIError.serverError(status: 503))
        await vm.performRefresh()
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
    }

    // MARK: - Andere API-Fehler

    func test_decodingError_setsErrorAndBackoff() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.decoding(message: "boom"))
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.decoding("boom")))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
    }

    func test_networkError_setsErrorAndBackoff() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.network(message: "offline"))
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.network("offline")))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
    }

    func test_unexpectedStatus_setsErrorAndBackoff() async {
        let api = MockAPI()
        api.result = .failure(UsageAPIError.unexpectedStatus(418))
        let vm = makeVM(api: api)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.unexpectedStatus(418)))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
    }

    // MARK: - Keychain-Fehler

    func test_keychainNotFound_setsErrorAndBackoff_doesNotCallAPI() async {
        let keychain = MockKeychain()
        keychain.token = .failure(KeychainError.notFound)
        let api = MockAPI()
        let vm = makeVM(api: api, keychain: keychain)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.keychainNotFound))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
        XCTAssertTrue(api.receivedTokens.isEmpty, "API darf bei Keychain-Fehler nicht gerufen werden")
        XCTAssertFalse(vm.isAutoRefreshStopped)
    }

    func test_keychainAccessDenied_setsErrorAndBackoff() async {
        let keychain = MockKeychain()
        keychain.token = .failure(KeychainError.accessDenied)
        let vm = makeVM(keychain: keychain)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.keychainAccessDenied))
        XCTAssertEqual(vm.nextRetryAt, Self.fixedNow.addingTimeInterval(30))
    }

    func test_keychainMalformed_setsErrorAndBackoff() async {
        let keychain = MockKeychain()
        keychain.token = .failure(KeychainError.malformedPayload(message: "bad json"))
        let vm = makeVM(keychain: keychain)

        await vm.performRefresh()

        XCTAssertEqual(vm.state, .error(.keychainMalformed("bad json")))
    }

    // MARK: - Manueller Refresh

    func test_refreshNow_drivesSamePathAsAutoRefresh() async {
        let api = MockAPI()
        api.result = .success(Self.sampleLimits)
        let vm = makeVM(api: api)

        await vm.refreshNow()

        XCTAssertEqual(vm.state, .loaded(Self.sampleLimits))
        XCTAssertEqual(api.receivedTokens.count, 1)
    }

    // MARK: - Stop nach Erfolg

    func test_lastGoodLimitsPersist_acrossSubsequentError() async {
        let api = MockAPI()
        api.result = .success(Self.sampleLimits)
        let vm = makeVM(api: api)

        await vm.performRefresh()
        XCTAssertEqual(vm.limits, Self.sampleLimits)

        api.result = .failure(UsageAPIError.network(message: "offline"))
        await vm.performRefresh()

        // limits bleiben für UI-Fallback erhalten, auch wenn state.error
        XCTAssertEqual(vm.limits, Self.sampleLimits)
        if case .error = vm.state { /* ok */ } else { XCTFail("Expected error state") }
    }
}

// MARK: - Mocks
//
// `@unchecked Sendable`: Die ViewModel-Tests laufen unter `@MainActor` und greifen
// auf die Mocks nur aus diesem Kontext zu — daher kein echter Concurrency-Race.

private final class MockAPI: UsageAPIServicing, @unchecked Sendable {
    var result: Result<UsageLimits, Error> = .failure(
        UsageAPIError.network(message: "no result configured")
    )
    var receivedTokens: [String] = []

    func fetchUsageLimits(token: String) async throws -> UsageLimits {
        receivedTokens.append(token)
        switch result {
        case .success(let v): return v
        case .failure(let e): throw e
        }
    }
}

private final class MockKeychain: KeychainReading, @unchecked Sendable {
    var token: Result<String, Error> = .success("default-token")

    func readAccessToken() throws -> String {
        switch token {
        case .success(let t): return t
        case .failure(let e): throw e
        }
    }
}
