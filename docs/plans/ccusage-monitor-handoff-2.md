# Handoff: ccusage-monitor — Phase 2 → 3

**Phase:** 2 (Models + UsageAPIService + Unit-Tests)
**Datum:** 2026-05-14
**Commit:** 3cc9aa0 (Phase-2-Inhalte; nachgereichter SHA-Eintrag in Folge-Commit)

## Diff-Zusammenfassung
- `Services/APIConfig.swift` neu — Single Source of Truth für Endpoint (`https://api.anthropic.com/api/oauth/usage`) und Required Headers (`Authorization`, `anthropic-beta: oauth-2025-04-20`, `Accept`, `User-Agent: claude-code/2.0.x`); Helper `headers(bearerToken:)`.
- `Models/UsageLimits.swift` neu — Codable-Struct `UsageLimits { fiveHour, sevenDay, sevenDayOpus: Window { utilization, resetsAt: Date? } }` mit `snake_case`-CodingKeys; eigener `JSONDecoder`-Builder via `UsageLimitsDecoder.make()`; `ISO8601Parsing.parse(_:)` als reine Funktion, die Mikrosekunden-Precision (`...943648+00:00`) verarbeitet, indem Fractional-Seconds auf 3 Stellen gekürzt werden, mit Fallback auf plain ISO8601.
- `Services/UsageAPIService.swift` neu — `struct` mit injizierbarer `URLSession`, `async throws -> UsageLimits`; typed `UsageAPIError` mit Cases `unauthorized / forbidden / rateLimited(retryAfter:) / serverError(status:) / unexpectedStatus / decoding(message:) / network(message:)`; `Retry-After`-Header als `TimeInterval?` parsen.
- `ClaudeCodeUsageMonitorTests/UsageAPIServiceTests.swift` neu — 11 XCTest-Cases:
  - 200-Happy-Path inkl. Header-Validierung
  - `seven_day_opus.resets_at == null` decodiert als `nil`
  - 401 / 403 / 429 (mit + ohne `Retry-After`) / 500
  - Malformed JSON → `.decoding`
  - `ISO8601Parsing`: Microseconds (6 digits), Milliseconds (3 digits), no fractional
  - Inkl. `MockURLProtocol` als Test-Hilfe (statisch, mit `handler`-Closure)
- `ClaudeCodeUsageMonitorTests/PlaceholderTests.swift` entfernt — durch echte Tests ersetzt (war bereits in Phase 0 explizit als "replaced by real tests in Phase 2" markiert).
- `xcodegen generate` ausgeführt → alle 4 neuen Files in `project.pbxproj` als `PBXFileReference` + Sources-Build-Phase registriert; zweiter `xcodegen`-Run = exit 0 + Byte-für-Byte identische `project.pbxproj` (Idempotenz bestätigt).

## Berührte Files
- `ClaudeCodeUsageMonitor/Services/APIConfig.swift` — Endpoint + Header-SoT
- `ClaudeCodeUsageMonitor/Services/UsageAPIService.swift` — Netz-Layer + typed Errors
- `ClaudeCodeUsageMonitor/Models/UsageLimits.swift` — Codable + Date-Parser
- `ClaudeCodeUsageMonitorTests/UsageAPIServiceTests.swift` — Tests + MockURLProtocol
- `ClaudeCodeUsageMonitorTests/PlaceholderTests.swift` — gelöscht
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — automatisch via xcodegen aktualisiert
- `docs/plans/ccusage-monitor.md` — Phase-2-Status auf ✅
- `docs/plans/ccusage-monitor-handoff-2.md` — dieser Handoff

## Getroffene Annahmen
- **Mikrosekunden-Genauigkeit (`...943648+00:00`)** wird via String-Truncation auf 3 Fractional-Digits gelöst, dann mit `ISO8601DateFormatter.withFractionalSeconds` geparst. Begründung: Apples ISO8601-Parser unterstützt offiziell nur Millisekunden. Trade-off: Microsecond-Information geht verloren — für UI-Anzeige ("Reset in 4h 23min") irrelevant.
- **`UsageAPIError.decoding` enthält `message: String`** statt das untypisierte `Error`-Original, damit der Enum `Equatable` sein kann (vereinfacht Tests via `XCTAssertEqual`).
- **`UsageAPIService` ist `struct`** und `init(session:)` ist `internal` — Tests greifen via `@testable import` zu. Injektion eines Mock-`URLSession` über `URLSessionConfiguration.ephemeral` + `MockURLProtocol`.
- **`MockURLProtocol` ist in `UsageAPIServiceTests.swift` inline** statt eigener Datei. Bei Bedarf in Phase 3 (KeychainService-Tests) oder Phase 4 (ViewModel-Tests) ggf. in `TestSupport/MockURLProtocol.swift` extrahieren.
- **Service-Protokoll (`UsageAPIServicing`) NICHT in Phase 2 eingeführt** — Plan sieht das explizit erst in Phase 4 vor, und Tests funktionieren via konkreter Klasse + URLSession-Injektion sauber.
- **`UsageAPIError.network(message:)`** statt direktem `URLError`-Durchreichen — vereinfacht Stringifizierung + Equatable. UI kann später aus `URLError.Code`-Daten differenzierter mappen, falls nötig (V1-Out-of-Scope).

## Was bereits funktionierte (ohne Xcode)
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über alle App-Sources (APIConfig, UsageAPIService, UsageLimits, App, PopoverView, MenuBarLabel) → exit 0
- `swiftc -parse` über `UsageAPIServiceTests.swift` (allein) → exit 0
- `xcodegen generate` ausgeführt, zweiter Run = byte-identisches `project.pbxproj`
- `grep` über `project.pbxproj`: jede der 4 neuen Source-Dateien hat exakt zwei Einträge (`PBXFileReference` + `Sources`-Build-Phase), Placeholder-Test ist weg

## Startvoraussetzungen für Phase 3
1. **Build-Verifikation aus Phase 0/1/2 nachholen, sobald Xcode 15+ installiert ist** (s. Handoff-1):
   - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
   - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build` → erwartet exit 0
   - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'` → erwartet exit 0 mit 11 Tests grün
2. **XcodeGen 2.45+ installiert** (`brew install xcodegen` falls fehlt). Vor jeder Phase-3-Datei-Aktion einmal `xcodegen generate`.
3. **Für Phase 3 (KeychainService)** wird der Live-Keychain-Eintrag `Claude Code-credentials` benötigt — d.h. Claude Code muss mindestens einmal lokal eingeloggt worden sein. Falls fehlt: Phase 3 testet nur den Error-Pfad `.notFound`, der `.success`-Pfad lässt sich erst nach erstem Claude-Code-Login (oder per manuellem `security add-generic-password`) integrationstesten.
4. **Live-Smoke gegen Endpoint** (laut Plan §Phase 2 Verifikation) kann jetzt manuell mit per `security`-CLI gezogenem Token geprüft werden — wurde noch NICHT ausgeführt. Vorschlag: in Phase 3 abdecken, sobald `KeychainService` da ist (dann hat der Smoke einen sauberen Pfad ohne Token-Hardcoding im Repo).

## Offene Risiken
- **Xcode-Install bleibt der einzige echte Blocker (HOCH):** Build/Test-Verifikation der Phase-2-Logik gegen den XCTest-Runner steht aus. `swiftc -parse` deckt Syntax + Type-Checking auf Datei-Ebene ab, aber nicht Module-Auflösung (`@testable import ClaudeCodeUsageMonitor`).
- **Endpoint-Smoke ungetestet (MITTEL):** Der echte Anthropic-Endpoint wurde noch nicht mit einem echten Token geschlagen. Theoretisch möglich, dass das tatsächliche Response-Schema kleinere Abweichungen hat (z. B. `utilization` als Integer statt Double, zusätzliche Felder, andere Datums-Präzision). Mitigation: Decoder ist tolerant (Optional `resetsAt`, Doubles, ignoriert unbekannte Keys per Default).
- **`Retry-After` als HTTP-Date (RFC 7231) nicht implementiert (NIEDRIG):** Anthropic schickt laut Praxis Sekunden-Werte. Falls jemals als Datum kommt, fällt der Parser silently auf `nil` zurück → Backoff in Phase 4 verwendet dann den Default-Backoff (akzeptabel).
- **Date-Parser verliert Microsekunden-Anteil:** Akzeptabler Tradeoff für die UI; falls später API-Anteile auf Microsekunden-Genauigkeit angewiesen wären (sehr unwahrscheinlich), müsste der Parser auf manuelles Component-Parsing umgestellt werden.
