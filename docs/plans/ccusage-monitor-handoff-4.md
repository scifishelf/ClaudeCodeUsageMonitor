# Handoff: ccusage-monitor — Phase 4 → 5

**Phase:** 4 (UsageViewModel + Auto-Refresh + Backoff + Service-Protokolle)
**Datum:** 2026-05-14
**Commit:** <wird im Phase-Ende-Commit nachgetragen>

## Diff-Zusammenfassung

- `Services/UsageAPIService.swift` — neues `UsageAPIServicing: Sendable`-Protokoll; `UsageAPIService` conformiert.
- `Services/KeychainService.swift` — neues `KeychainReading: Sendable`-Protokoll; `KeychainService` conformiert.
- `ViewModels/UsageViewModel.swift` neu:
  - `UsageLoadState` (`idle / loading / loaded(UsageLimits) / error(UsageErrorKind)`) + `UsageErrorKind` (10 Cases, deckt PRD §5 ab).
  - `@MainActor @Observable final class UsageViewModel` mit:
    - Public State: `state`, `limits` (last-good, überlebt Folge-Fehler für Offline-Fallback), `lastUpdated`, `nextRetryAt`, `isAutoRefreshStopped`.
    - DI: `api: UsageAPIServicing`, `keychain: KeychainReading`, `now: () -> Date`, `sleep: (TimeInterval) async throws -> Void`.
    - API: `start() / stop() / refreshNow() / performRefresh()`. `performRefresh()` ist die testbare Atomic-Operation; `start()`/`runLoop()` ruft sie im Loop.
    - Backoff (PRD §3.4): Start 30s, Verdopplung, Cap 300s. `Retry-After` aus 429 wird honoriert, aber auf `[30, 300]` geklemmt. Erfolg setzt Backoff auf 0 zurück → nächster Sleep nutzt den regulären 60s-Takt.
    - 401/403 → `stopAutoRefresh()`: setzt `isAutoRefreshStopped = true`, cancelt den Loop-Task. Manueller `refreshNow()` ist weiterhin möglich (User-Recovery: Claude Code im Terminal starten, dann Refresh-Button).
- `ClaudeCodeUsageMonitorTests/UsageViewModelTests.swift` neu — 16 XCTest-Cases (`@MainActor`-Klasse):
  - Happy-Path: `loaded`-State, `limits` gesetzt, `lastUpdated` gesetzt, `nextRetryAt == nil`, Token korrekt durchgereicht (`receivedTokens`).
  - 401 → `error(.unauthorized)` + `isAutoRefreshStopped == true` + `nextRetryAt == nil`.
  - 403 → analog.
  - 429 ohne `Retry-After` → Backoff bei 30s.
  - 429 mit `Retry-After: 120` → exakt 120s.
  - 429 mit `Retry-After: 10` (zu klein) → geklemmt auf 30; `Retry-After: 600` (zu groß) → geklemmt auf 300.
  - 5xx-Sequenz: 6 aufeinander folgende Refreshs → 30 / 60 / 120 / 240 / 300 / 300.
  - Reset: 5xx → 5xx → success → `nextRetryAt == nil`; danach 5xx → wieder bei 30s starten.
  - Decoding-/Network-/Unexpected-Status-Fehler → entsprechender ErrorKind + Backoff bei 30s.
  - Keychain `notFound`/`accessDenied`/`malformed` → kein API-Call, Backoff bei 30s (kein Stop — Phase 6 polish entscheidet pro Case).
  - `refreshNow()` ist äquivalent zu einem einzelnen Loop-Tick.
  - `limits` bleibt nach Erfolg → Fehler erhalten (UI-Fallback für Offline).
- Mocks: `MockAPI` + `MockKeychain` als `@unchecked Sendable`-Klassen — Tests sind `@MainActor`, daher kein echter Race.
- `xcodegen generate` → beide neuen Files in `project.pbxproj` registriert (UsageViewModel: 4 Einträge, UsageViewModelTests: 4 Einträge); zweiter `xcodegen`-Run = byte-identische `project.pbxproj` (Idempotenz via Vergleich verifiziert).

## Berührte Files

- `ClaudeCodeUsageMonitor/Services/UsageAPIService.swift` — Protokoll `UsageAPIServicing` ergänzt.
- `ClaudeCodeUsageMonitor/Services/KeychainService.swift` — Protokoll `KeychainReading` ergänzt.
- `ClaudeCodeUsageMonitor/ViewModels/UsageViewModel.swift` — neu.
- `ClaudeCodeUsageMonitorTests/UsageViewModelTests.swift` — neu, 16 Cases.
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — via `xcodegen` automatisch aktualisiert.
- `docs/plans/ccusage-monitor.md` — Phase-4-Status auf ✅.
- `docs/plans/ccusage-monitor-handoff-4.md` — dieser Handoff.

## Getroffene Annahmen

- **`@MainActor` auf der ViewModel-Klasse** — UI-State, Beobachtung läuft auf Main; bewusst auf der Klasse statt nur auf Methoden, damit `state`-Mutationen frei von `MainActor.run`-Wrapping bleiben. Folge: Tests sind ebenfalls `@MainActor`.
- **`@Observable` (Macro)** — laut PRD §11 und Plan-„Offene Punkte". Setzt macOS 14 voraus, deckungsgleich mit `project.yml`.
- **Backoff für Keychain-Fehler statt Stop** — `notFound`/`accessDenied`/`malformed` führen zu Backoff, nicht zu `isAutoRefreshStopped`. Begründung: Setup-Probleme (User installiert/loggt Claude Code ein) sind transient genug für periodischen Retry; explizite User-Recovery (Schlüsselbund-Button etc.) baut Phase 6 ein. Falls Phase 6 / 7 entscheidet, `accessDenied` solle stoppen, ist das ein 2-Zeilen-Patch in `handleKeychainError`.
- **`Retry-After`-Clamping auf `[30, 300]`** — Server-Werte unter 30s würden den Refresh-Drift produzieren, Werte über 300s widersprechen dem PRD-Cap „bis max. 5 Minuten". Test deckt beide Grenzen ab.
- **`limits` überlebt Folge-Fehler** — letzter erfolgreich gelesener Wert bleibt im VM gespeichert, damit Phase 5/6 einen Offline-Footer („zuletzt aktualisiert vor 4min, offline") rendern kann (PRD §5 Network-offline-Row).
- **DI für `sleep`** — Tests injizieren ein No-Op-Sleep, damit Loop-Tests nicht real warten. Default-Implementierung nutzt `Task.sleep(nanoseconds:)`.
- **`@unchecked Sendable` für Mocks** — pragmatisch, weil Tests auf `@MainActor` serialisieren. Kein Concurrency-Race in der Praxis. Strikter wäre eine Actor-Mock — overkill für diesen Phasen-Umfang.
- **`receivedTokens` als Array statt `Set`** — bewusst, damit Tests ggf. Aufruf-Reihenfolge prüfen könnten (aktuell nur Count + Inhalt).
- **`runLoop()` cancelt sich selbst bei `isAutoRefreshStopped`** — Belt-and-Suspenders: `stopAutoRefresh()` setzt das Flag UND cancelt den Task. Falls `start()` direkt nach `stopAutoRefresh()` aufgerufen wird, setzt es das Flag zurück und der Loop startet neu.

## Was bereits funktionierte (ohne Xcode)

- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über alle 8 App-Sources (App + 2 Views + 3 Services + 1 Model + 1 ViewModel) → exit 0.
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über jede Test-Datei einzeln (4 Dateien) → alle exit 0.
- `xcodegen generate` ausgeführt, zweiter Run = byte-identisches `project.pbxproj`.
- `grep`: `UsageViewModel.swift` und `UsageViewModelTests.swift` jeweils 4 Einträge in `project.pbxproj`.

## Startvoraussetzungen für Phase 5

1. **Xcode 15+ installiert** (Build-/Test-Verifikation aus Phase 0–4 nachholen). Erwartete Test-Summe:
   - Phase 2: 11 (UsageAPIServiceTests)
   - Phase 3: 9 (KeychainPayloadParserTests)
   - Phase 4: 16 (UsageViewModelTests)
   - **Total: 36 Tests grün**
   - Kommandos:
     - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
     - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build`
     - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'`
2. **Live-Smoke** (Phase 4 wirklich erst hier, weil ohne Xcode der App-Run aussteht):
   - Erster App-Run im Debugger triggert macOS-Keychain-Dialog für `Claude Code-credentials` → „Immer erlauben".
   - Innerhalb <3s müssen die drei Werte erscheinen (PRD §8 Akzeptanz).
   - Nach 60s zweite Aktualisierung (Last-Updated-Anzeige tickt sichtbar) — in Phase 5 visuell verifizieren.
3. **App-Datei verdrahten** — `ClaudeCodeUsageMonitorApp.swift` erzeugt aktuell `PopoverView()` ohne ViewModel-Injection. Phase 5 muss:
   - `@State` (oder besser `@Bindable`) auf der App-Ebene anlegen: `let viewModel = UsageViewModel(api: UsageAPIService(), keychain: KeychainService())`.
   - `viewModel.start()` in `.task { ... }` auf der Wurzel-View.
   - `PopoverView(viewModel: viewModel)` + `MenuBarLabel(viewModel: viewModel)`.
4. **Phase-5-Aufgabe gemäß Plan:** Popover-UI gegen ViewModel binden, ProgressRow extrahieren, Farb-Helper, MenuBarLabel-Final (Dot-Farbe nach Max-Utilization, Opus weglassen wenn `null`). Dummy-Daten aus Phase 1 ersetzen.

## Offene Risiken

- **Xcode-Install bleibt der einzige echte Blocker (HOCH):** `swiftc -parse` deckt syntactic + Datei-lokales Type-Checking ab, nicht `@testable import`-Auflösung. Insbesondere die `@MainActor`-Conformance der Mocks gegen `Sendable`-Protokolle braucht den Compiler — falls Swift-Concurrency-Strict-Checking moniert, ist es ein lokaler Fix in den Mocks.
- **Live-Verifikation der API-Spezifikation steht aus (MITTEL):** Endpoint und Keychain-Format sind PRD-getreu modelliert, aber noch nie gegen Live-Daten geprüft. Wenn Anthropic / Claude Code zwischenzeitlich ein Schema gedreht hat, schlägt der erste echte Refresh als `decoding` oder `keychainMalformed` mit aussagekräftiger Message zu → in Phase 5/6 sichtbar, Fix-Pfad jeweils Einzeiler.
- **`Task.sleep`-Cancellation im Loop (NIEDRIG):** `runLoop()` fängt `Task.isCancelled` an zwei Punkten ab. Im Production-Pfad bedeutet `stop()` ein `loopTask?.cancel()`. Risiko: zwischen dem `cancel()`-Aufruf und dem Wakeup vom Sleep liegt theoretisch noch ein `performRefresh()`-Tick (nur sichtbar, wenn `stop()` während eines aktiven API-Calls aufgerufen wird). Akzeptabler Tradeoff — der Tick wird ohnehin abgeschlossen, nur das Folge-Sleep entfällt.
- **`@Observable` + State-Mutationen aus async-Methoden:** Phase 5 muss prüfen, ob die SwiftUI-View-Bindings die State-Änderungen aus `performRefresh()` (läuft auf `@MainActor`, also synchron für die View) sauber rendern. Erwartung: ja, weil `@Observable` auf Property-Reads tracked.
- **Keychain-Backoff statt Stop (NIEDRIG):** Bewusste Entscheidung (siehe Annahmen). Phase 6 könnte das je nach UX-Polish revidieren.
