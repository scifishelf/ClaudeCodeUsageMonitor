import Foundation
import Observation

/// State des Usage-Refreshs. Ein `loaded`-Wert wird auch nach Folge-Fehlern in
/// `limits` zwischengespeichert, damit die UI im Offline-Fall den letzten guten
/// Wert weiterzeigen kann (PRD §5 "Network offline").
enum UsageLoadState: Equatable {
    case idle
    case loading
    case loaded(UsageLimits)
    case error(UsageErrorKind)
}

/// View-facing Fehlerklassifikation. Mapping aller Service-Errors auf die in
/// PRD §5 beschriebenen Anzeigefälle. Phase 6 setzt das visuell um — hier reicht
/// die Klassifikation.
enum UsageErrorKind: Equatable {
    case keychainNotFound
    case keychainAccessDenied
    case keychainMalformed(String)
    case keychainOSStatus(Int32)
    case unauthorized
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case server(status: Int)
    case unexpectedStatus(Int)
    case decoding(String)
    case network(String)
}

@MainActor
@Observable
final class UsageViewModel {

    // MARK: - Public State

    private(set) var state: UsageLoadState = .idle
    /// Letzter erfolgreich gelesener Wert (überlebt Folge-Fehler, PRD §5 Offline-Fallback).
    private(set) var limits: UsageLimits?
    private(set) var lastUpdated: Date?
    /// Geplanter Zeitpunkt des nächsten Refresh-Versuchs. `nil` solange der reguläre
    /// 60s-Takt läuft oder Auto-Refresh gestoppt ist.
    private(set) var nextRetryAt: Date?
    /// Wird bei 401/403 auf `true` gesetzt. Stoppt den Auto-Loop. Manueller
    /// `refreshNow()` ist weiterhin möglich (User-Recovery).
    private(set) var isAutoRefreshStopped: Bool = false

    // MARK: - Dependencies

    /// Storage `nonisolated`, weil das ViewModel `@MainActor` ist — die Sendable
    /// Dependencies werden im (nonisolated) Initializer geschrieben und danach nur
    /// gelesen. `now` ist `@Sendable () -> Date` statt `@MainActor`, damit die
    /// Schreibzuweisung in einem nonisolated init nicht die Swift-6-Strict-Isolation
    /// verletzt — der Lesepfad lebt ohnehin im `@MainActor`-Kontext.
    private nonisolated let api: UsageAPIServicing
    private nonisolated let keychain: KeychainReading
    private nonisolated let now: @Sendable () -> Date
    private nonisolated let sleep: @Sendable (TimeInterval) async throws -> Void

    // MARK: - Refresh-Konfiguration (PRD §3.4)

    /// Regulärer Refresh-Takt.
    static let regularInterval: TimeInterval = 60
    /// Backoff-Startwert (PRD §3.4 "Backoff bei 429/5xx: bis max. 5min").
    static let backoffStart: TimeInterval = 30
    /// Backoff-Obergrenze.
    static let backoffCap: TimeInterval = 300

    /// Aktueller Backoff-Wert in Sekunden. `0` heißt "kein aktiver Backoff —
    /// nächster Schlaf folgt dem regulären Takt".
    private var currentBackoff: TimeInterval = 0
    private var loopTask: Task<Void, Never>?

    // MARK: - Init

    /// `nonisolated`, damit das ViewModel aus `@State`-Initialisierung der App-Struct
    /// (nicht garantiert `@MainActor`) konstruiert werden kann. Der Konstruktor speichert
    /// nur Werte und berührt keinen `@MainActor`-State — sicher außerhalb der Isolation.
    nonisolated init(
        api: UsageAPIServicing,
        keychain: KeychainReading,
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { interval in
            try await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
        }
    ) {
        self.api = api
        self.keychain = keychain
        self.now = now
        self.sleep = sleep
    }

    // MARK: - Lifecycle

    func start() {
        guard loopTask == nil else { return }
        isAutoRefreshStopped = false
        loopTask = Task { [weak self] in
            await self?.runLoop()
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
    }

    /// Manueller Refresh. Bricht Backoff-Wait NICHT aktiv ab — der nächste
    /// Loop-Tick übernimmt. Aber `nextRetryAt` und Backoff werden je nach
    /// Resultat dieses Aufrufs aktualisiert.
    func refreshNow() async {
        await performRefresh()
    }

    // MARK: - Refresh

    /// Ein einzelner Refresh-Schritt. Public-internal für Tests; der Auto-Loop
    /// ruft das genauso auf wie `refreshNow()`.
    func performRefresh() async {
        state = .loading

        let token: String
        do {
            token = try keychain.readAccessToken()
        } catch let e as KeychainError {
            handleKeychainError(e)
            return
        } catch {
            handleUnknownError(error)
            return
        }

        do {
            let result = try await api.fetchUsageLimits(token: token)
            handleSuccess(result)
        } catch let e as UsageAPIError {
            handleAPIError(e)
        } catch {
            handleUnknownError(error)
        }
    }

    // MARK: - Handlers

    private func handleSuccess(_ result: UsageLimits) {
        limits = result
        lastUpdated = now()
        state = .loaded(result)
        currentBackoff = 0
        nextRetryAt = nil
    }

    private func handleAPIError(_ error: UsageAPIError) {
        switch error {
        case .unauthorized:
            state = .error(.unauthorized)
            stopAutoRefresh()
        case .forbidden:
            state = .error(.forbidden)
            stopAutoRefresh()
        case .rateLimited(let retryAfter):
            state = .error(.rateLimited(retryAfter: retryAfter))
            scheduleBackoff(honoring: retryAfter)
        case .serverError(let status):
            state = .error(.server(status: status))
            scheduleBackoff(honoring: nil)
        case .unexpectedStatus(let status):
            state = .error(.unexpectedStatus(status))
            scheduleBackoff(honoring: nil)
        case .decoding(let message):
            state = .error(.decoding(message))
            scheduleBackoff(honoring: nil)
        case .network(let message):
            state = .error(.network(message))
            scheduleBackoff(honoring: nil)
        }
    }

    private func handleKeychainError(_ error: KeychainError) {
        switch error {
        case .notFound:
            state = .error(.keychainNotFound)
        case .accessDenied:
            state = .error(.keychainAccessDenied)
        case .malformedPayload(let message):
            state = .error(.keychainMalformed(message))
        case .unexpectedStatus(let status):
            state = .error(.keychainOSStatus(status))
        }
        scheduleBackoff(honoring: nil)
    }

    private func handleUnknownError(_ error: Error) {
        state = .error(.network(error.localizedDescription))
        scheduleBackoff(honoring: nil)
    }

    // MARK: - Backoff / Stop

    private func stopAutoRefresh() {
        isAutoRefreshStopped = true
        currentBackoff = 0
        nextRetryAt = nil
        loopTask?.cancel()
        loopTask = nil
    }

    /// Setzt `currentBackoff` und `nextRetryAt`. Wenn der Server ein `Retry-After`
    /// liefert, wird dieser Wert (auf `[backoffStart, backoffCap]` geklemmt)
    /// genommen — sonst wird die Sequenz 30 → 60 → 120 → 240 → 300 → 300 fortgesetzt.
    private func scheduleBackoff(honoring retryAfter: TimeInterval?) {
        if let retryAfter, retryAfter > 0 {
            currentBackoff = min(max(retryAfter, Self.backoffStart), Self.backoffCap)
        } else if currentBackoff == 0 {
            currentBackoff = Self.backoffStart
        } else {
            currentBackoff = min(currentBackoff * 2, Self.backoffCap)
        }
        nextRetryAt = now().addingTimeInterval(currentBackoff)
    }

    // MARK: - Loop

    private func runLoop() async {
        while !Task.isCancelled && !isAutoRefreshStopped {
            await performRefresh()
            if Task.isCancelled || isAutoRefreshStopped { return }
            let delay = currentBackoff == 0 ? Self.regularInterval : currentBackoff
            do {
                try await sleep(delay)
            } catch {
                return
            }
        }
    }
}
