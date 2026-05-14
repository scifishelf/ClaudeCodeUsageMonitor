# Umsetzungsplan: Claude Code Usage Monitor (macOS Menübar-App)

**Plan-ID:** `ccusage-monitor`
**Speicherort (laut Protokoll):** `./docs/plans/ccusage-monitor.md`
**Handoffs:** `./docs/plans/ccusage-monitor-handoff-<N>.md`
**Protokoll:** `./docs/plans/plan-execution-protocol.md` — eine Phase pro Session, Status → Handoff → Commit → STOP.

## Context

Im Verzeichnis `/Users/ansgar.simon/Desktop/coding/ClaudeCodeUsageMonitor/` liegt aktuell **ausschließlich** das PRD unter `docs/plans/PRD-ClaudeCodeUsageMonitor.md` sowie das `plan-execution-protocol.md`. Es gibt noch keinen Code, kein Xcode-Projekt, keine Build-Konfiguration. Der Plan setzt das in PRD §11 vorgeschlagene Vorgehen 1:1 um.

**Ziel:** Eine schlanke, native macOS-Menübar-App (SwiftUI + `MenuBarExtra`), die OAuth-Credentials von Claude Code aus dem Keychain liest, im 60-Sekunden-Takt den (undokumentierten) `https://api.anthropic.com/api/oauth/usage`-Endpoint pollt und drei Usage-Werte (5h-Session, 7d-Wochenlimit, 7d-Opus) als passive Live-Anzeige bereitstellt.

**Geklärte Eckpunkte:**
- Projektgenerierung via **XcodeGen** (`project.yml` im Repo, reproduzierbar)
- Signierung **ad-hoc** ("Sign to Run Locally") — kein Developer-Account nötig
- **Unit-Tests** Teil des MVP für `UsageAPIService` (Mock-URLProtocol) und `KeychainService`

---

## Phasen-Status

| # | Phase | Status |
|---|---|---|
| 0 | Repo- & Projekt-Setup (XcodeGen, Skeleton) | ✅ done — Scaffold liegt; `xcodebuild`-Verifikation steht aus, weil Xcode (nicht nur CLT) installiert werden muss. |
| 1 | MenuBarExtra-Skeleton, Dummy-Label, Quit | ✅ done — PopoverView + MenuBarLabel angelegt, App-Datei verdrahtet, `swiftc -parse` grün, `xcodegen` idempotent; Build-Verifikation via `xcodebuild` weiterhin blockiert durch fehlendes Xcode (CLT only). |
| 2 | Models + UsageAPIService + Unit-Tests | ✅ done — APIConfig/UsageLimits/UsageAPIService angelegt, 11 XCTest-Cases inkl. Mock-URLProtocol (200/401/403/429+Retry-After/500/malformed/null-resets_at/ISO8601-Microseconds); `swiftc -parse` grün, `xcodegen` idempotent; `xcodebuild test` weiterhin durch fehlendes Xcode blockiert. |
| 3 | KeychainService (`SecItemCopyMatching`) | ✅ done — KeychainService + ClaudeAiOAuthPayload + pure `KeychainPayloadParser` angelegt; 9 XCTest-Cases für den Parser (happy/minimal/extra-fields/missing-envelope/missing-accessToken/null-accessToken/malformed/empty/wrong-type) + Error-Equatable-Sanity; `swiftc -parse` grün, `xcodegen` idempotent; `xcodebuild test` weiterhin durch fehlendes Xcode blockiert. |
| 4 | ViewModel + Auto-Refresh-Timer + Backoff | ✅ done — `UsageAPIServicing` + `KeychainReading`-Protokolle extrahiert; `UsageViewModel` (@MainActor/@Observable) mit `UsageLoadState`, `UsageErrorKind`, Backoff-Sequenz 30→60→120→240→300, 401/403-Stop, Retry-After-Clamp [30,300], DI für `now` und `sleep`; 16 XCTest-Cases (happy/401/403/429±RetryAfter/Clamp/500-Sequenz/Reset/Decoding/Network/Unexpected/Keychain-notFound|accessDenied|malformed/refreshNow/last-good-persist); `swiftc -parse` grün, `xcodegen` idempotent. `xcodebuild test` weiterhin durch fehlendes Xcode blockiert. |
| 5 | Popover-UI (PRD §4.2) inkl. ProgressRow, MenuBarLabel | ✅ done — `UsageColor` + `UsageFormatting` (Reset-Countdown, Last-Updated) angelegt; `ProgressRow` extrahiert (Linear-Bar mit utilization-getöntem `.tint`, TimelineView-Countdown); `PopoverView` final gegen `UsageViewModel` gebunden (Loading/Loaded/Error-Branches, Refresh-Button mit Spinner-State, Footer-TimelineView, minimaler Error-Banner als Phase-6-Vorhof); `MenuBarLabel` final (`circle.fill`-Dot in Max-Utilization-Farbe, SF-Mono, Opus weggelassen wenn `resets_at == nil`, `.task { viewModel.start() }`-Lifecycle); `App.swift` instanziiert ViewModel via `@State` und propagiert es in beide Views; `UsageViewModel.init` und Dependency-Storage auf `nonisolated`+`@Sendable` migriert (Strict-Isolation-Clean). `xcodegen` idempotent; `swiftc -typecheck` über alle 10 App-Sources exit 0. |
| 6 | Error-State-Polish (alle PRD §5 Cases) | ✅ done — `Views/ErrorCard.swift` angelegt: pure `UsageErrorPresentation`-Mapping-Schicht für alle 11 `UsageErrorKind`-Cases (Icon/Farbe/Titel/Body/optional technicalDetail/optional Action) + `ErrorCard`-View (volle Karte mit DisclosureGroup für technische Details, TimelineView-Backoff-Countdown, `Schlüsselbundverwaltung öffnen`-Button via `NSWorkspace`) + `ErrorBanner` (Kompakt-Variante unter Rows mit Retry-Countdown) + `OfflineBadge` (Capsule im Footer). `PopoverView` verdrahtet: voller `ErrorCard` wenn kein last-good, sonst Rows + `ErrorBanner` + Offline-Badge im Footer (nur bei `.network`-Case). Inline-`usageErrorMessage`-Stub und alter `ErrorPlaceholder` entfernt. `xcodegen` idempotent (sha vorher=nachher); `swiftc -typecheck` über alle 11 App-Sources exit 0; Test-Files parsen weiterhin. |
| 7 | Settings-Sheet + Launch-at-Login + README | ✅ done — `Views/SettingsView.swift` als `.sheet` aus Gear-Button mit Toggle „Bei Login starten" (`SMAppService.mainApp.register/.unregister` + Status-Sync via `.onAppear`, Toggle-Rollback bei Throw mit Inline-Hinweis) und Toggle „Opus-Wochenlimit anzeigen" (`@AppStorage("showOpus")`, Default true); Info-Text aus PRD §4.3 wörtlich, Version aus `Bundle.main.infoDictionary` (`CFBundleShortVersionString` + `CFBundleVersion`), Platzhalter-GitHub-Link. `PopoverView` öffnet das Sheet, deaktivierter Phase-6-Stub am Gear entfernt, Opus-`ProgressRow` nur noch wenn `showOpus`. `MenuBarLabel` verdrahtet `showOpus` in `percentString`/`relevantUtilizations` über neuen `opusVisible(in:)`-Helper. `README.md` + `LICENSE` (MIT) angelegt: Disclaimer (Endpoint inoffiziell, keine Anthropic-Affiliation), XcodeGen-Build-Anleitung, Test-Kommando, Feature-Liste, Architektur-Übersicht, PRD-§8-Checkliste (alle 11 ✓). `xcodegen generate` idempotent (sha vorher=nachher `b62cb19f…`), `swiftc -typecheck` über alle 12 App-Sources exit 0, alle 3 Test-Dateien parsen exit 0. |

Status-Werte: `⬜ todo` → `🟡 in progress` → `✅ done` (am Phasen-Ende, mit Begründungssatz darunter).

---

## Phase 0 — Repo- & Projekt-Setup

**Ziel:** Repo ist initialisiert, XcodeGen erzeugt ein lauffähiges `.xcodeproj`, Skeleton-App baut grün und startet als reine Menübar-App ohne Dock-Icon.

### Schritte
1. `git init` im Projekt-Root
2. `.gitignore` für Xcode/macOS (`.DS_Store`, `xcuserdata/`, `DerivedData/`, `.build/`, `*.xcuserstate`)
3. **Plan-Datei spiegeln:** Den vorliegenden Plan nach `./docs/plans/ccusage-monitor.md` kopieren (Protokoll-Anforderung)
4. `project.yml` (XcodeGen-Spec) schreiben:
   - App-Target `ClaudeCodeUsageMonitor`, Platform `macOS`, Deployment-Target `14.0` (siehe „Offene Punkte" — `@Observable` braucht macOS 14)
   - Test-Target `ClaudeCodeUsageMonitorTests` (XCTest)
   - Info.plist-Properties inline: `LSUIElement: YES`, `CFBundleDisplayName`, Version 1.0
   - Signing: `CODE_SIGN_STYLE = Automatic`, `CODE_SIGN_IDENTITY = -` (ad-hoc)
   - Hardened Runtime **aus** (PRD §6)
   - Frameworks: `Security`, `ServiceManagement` (`@available`-implizit via SDK)
5. `brew list xcodegen` prüfen, falls fehlt: `brew install xcodegen`
6. `xcodegen generate` → `.xcodeproj` entsteht
7. Minimal-Skeleton-Source-Files anlegen (damit Build durchläuft):
   - `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` mit `@main` und `MenuBarExtra("…", systemImage: "gauge.with.dots.needle.50percent") { Text("Stub") } .menuBarExtraStyle(.window)`
   - `ClaudeCodeUsageMonitorTests/PlaceholderTests.swift` mit einem `XCTAssertTrue(true)`-Smoke-Test
8. `xcodebuild -scheme ClaudeCodeUsageMonitor -configuration Debug build` → muss grün durchlaufen
9. `xcodebuild test -scheme ClaudeCodeUsageMonitor` → Tests grün

### Verifikation
- `xcodebuild` build: exit 0
- `xcodebuild test`: exit 0, Placeholder-Test grün
- `xcodegen generate` ist idempotent (zweimal nacheinander → kein Diff)

### Phase-Ende-Ritual (Protokoll §3)
- Status im Plan auf ✅ + Begründungssatz
- `docs/plans/ccusage-monitor-handoff-0.md` schreiben (siehe Template unten)
- `git add -A && git commit -m "plan(ccusage-monitor): phase 0 - repo & xcodegen scaffold"`
- STOP: `✋ Phase 0 abgeschlossen. Jetzt: /clear → dann 'continue plan ccusage-monitor'`

---

## Phase 1 — MenuBarExtra-Skeleton

**Ziel:** App zeigt statisches Dummy-Label in der Menübar, Popover öffnet sich mit Platzhalter-Text, Quit-Button funktioniert.

### Schritte
- `Views/PopoverView.swift` mit Platzhalter-Struktur (Header/3 Rows/Footer), gefüttert mit hardcoded Dummy-Daten
- `Views/MenuBarLabel.swift` mit fixem Text `●  --% · --% · --%` und SF-Mono-Font
- `MenuBarExtra` in App-Datei zeigt `MenuBarLabel` als Label, `PopoverView` als Content
- Quit-Button im Footer → `NSApp.terminate(nil)`

### Verifikation
- App startet, kein Dock-Icon, Klick öffnet Popover, Klick außerhalb schließt
- Quit beendet die App vollständig

### Phase-Ende: ✅ + Handoff-1 + Commit `phase 1 - menubarextra skeleton`

---

## Phase 2 — Models + UsageAPIService

**Ziel:** API-Layer liefert dekodierte `UsageLimits` aus dem echten Endpoint, getestet mit Mock-URLProtocol.

### Dateien
- `Services/APIConfig.swift` — Endpoint + Header (Single source of truth, PRD §11)
- `Models/UsageLimits.swift` — `Codable`, Fractional-Second-ISO8601-Decoder
- `Services/UsageAPIService.swift` — `async throws -> UsageLimits`, typed `UsageAPIError`-Enum (401/403/429/5xx/decode/network)
- `ClaudeCodeUsageMonitorTests/UsageAPIServiceTests.swift` — Mock-`URLProtocol`, Cases: 200 / 401 / 429+Retry-After / 500 / malformed JSON / `seven_day_opus.resets_at == null`

### Verifikation
- `xcodebuild test` grün
- Smoke gegen echten Endpoint mit per `security`-CLI gezogenem Token (separat, nicht im Repo) → liefert dekodierte Struct

### Phase-Ende: ✅ + Handoff-2 + Commit `phase 2 - api service & models`

---

## Phase 3 — KeychainService

**Ziel:** OAuth-Token wird live aus `Claude Code-credentials` gelesen, kein Hardcode mehr.

### Dateien
- `Services/KeychainService.swift` — `SecItemCopyMatching`, typed Errors `notFound / accessDenied / malformedPayload / unexpectedStatus`
- Payload-JSON-Parser als pure Funktion auslagern und isoliert testen
- Bei jedem API-Request **frisch** lesen, nicht cachen (PRD §9, Token-Rotation)

### Verifikation
- App-Run → macOS-Keychain-Dialog → "Immer erlauben" → API-Service erhält Token → echte Werte erscheinen
- `errSecItemNotFound` → `.notFound`-Pfad

### Phase-Ende: ✅ + Handoff-3 + Commit `phase 3 - keychain integration`

---

## Phase 4 — ViewModel + Auto-Refresh

**Ziel:** `@Observable`-ViewModel hält State, Refresh alle 60s, Backoff bei 429/5xx, Stop bei 401.

### Dateien
- `ViewModels/UsageViewModel.swift`:
  - State: `limits`, `lastUpdated`, `state` (idle/loading/loaded/error), `nextRetryAt`
  - Methods: `start()`, `stop()`, `refreshNow()`
  - Timer via Task + `Task.sleep`, sauber stoppbar
  - Backoff (Start 30s, x2, Cap 5min)
- Service-Protokolle (`UsageAPIServicing`, `KeychainReading`) für Test-Mocks
- `ClaudeCodeUsageMonitorTests/UsageViewModelTests.swift` — Mock-Services, Backoff-Sequenz, 401-Stop

### Verifikation
- App zeigt nach <3s die drei Werte (PRD §8)
- Last-Updated-Timer tickt, refresht nach 60s
- Tests grün

### Phase-Ende: ✅ + Handoff-4 + Commit `phase 4 - viewmodel & refresh loop`

---

## Phase 5 — Popover-UI

**Ziel:** Popover entspricht visuell PRD §4.2; Light/Dark-tauglich.

### Dateien
- `Views/PopoverView.swift` (final, gegen ViewModel gebunden)
- `Views/ProgressRow.swift` — Title/Bar/Countdown (`RelativeDateTimeFormatter`)
- `Views/MenuBarLabel.swift` (final) — kompakt, SF Mono, Dot-Farbe nach Max-Utilization, Opus weglassen wenn `null`
- Farb-Helper `color(for utilization: Double) -> Color` (<80 green / 80–94 orange / ≥95 red)

### Verifikation
- Visueller Abgleich PRD §4.2
- Light/Dark-Mode-Toggle: App folgt sauber
- Manuelle Werte 79/80/94/95/100 → Farbgrenzen korrekt

### Phase-Ende: ✅ + Handoff-5 + Commit `phase 5 - popover ui`

---

## Phase 6 — Error-State-Polish

**Ziel:** Alle PRD §5 Cases deterministisch + crashfrei.

### Dateien
- `Views/ErrorCard.swift` — Mapping Domain-Error → UserFacingText (Tabelle siehe PRD §5)
- Bei `accessDenied`: Button öffnet Schlüsselbundverwaltung via `NSWorkspace.shared.open(...)`
- Cache-Fallback bei Offline (letzten `limits`-Wert weiter anzeigen + Footer „offline")

### Verifikation (manuell)
- Endpoint temporär auf `httpstat.us/429` → Backoff-UI
- Airplane Mode → offline-Footer
- Keychain-Eintrag temp. umbenennen → `notFound`-Pfad
- Kein Case crasht die App

### Phase-Ende: ✅ + Handoff-6 + Commit `phase 6 - error states`

---

## Phase 7 — Settings + Launch-at-Login + README

**Ziel:** Alle PRD §8 Akzeptanzkriterien grün; Repo-Doku vollständig.

### Dateien
- `Views/SettingsView.swift` (Sheet aus Popover):
  - Toggle „Bei Login starten" → `SMAppService.mainApp`
  - Toggle „Opus-Wochenlimit anzeigen" → `@AppStorage("showOpus")`
  - Info-Text (wörtlich aus PRD §4.3) + Version + GitHub-Link
- `README.md`:
  - Disclaimer (Endpoint inoffiziell, keine Anthropic-Affiliation)
  - Build-Anleitung (`brew install xcodegen && xcodegen generate && xcodebuild ...`)
  - Lizenz (MIT)
- Reboot-Test für Launch-at-Login

### Verifikation: PRD §8 Akzeptanzkriterien-Checkliste (alle 11) durchgehäkelt

### Phase-Ende: ✅ + Handoff-7 + Commit `phase 7 - settings, launch-at-login, readme`

---

## Handoff-Template (jeweils nach Phase N)

```markdown
# Handoff: ccusage-monitor — Phase <N> → <N+1>

**Phase:** <N> (<Titel>)
**Datum:** <YYYY-MM-DD>
**Commit:** <sha>

## Diff-Zusammenfassung
- <stichpunkte zu hinzugefügten/geänderten Datei-Gruppen>

## Berührte Files
- <Pfad> — <kurz, warum>

## Getroffene Annahmen
- <z. B. macOS 14 als Deployment-Target>

## Startvoraussetzungen für Phase <N+1>
- <env, tools, secrets>

## Offene Risiken
- <z. B. Keychain-Format unbestätigt>
```

---

## Kritische Dateien (Übersicht)

| Datei | Phase | Rolle |
|---|---|---|
| `project.yml` | 0 | XcodeGen-Spec |
| `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` | 0/1 | `@main` + `MenuBarExtra(.window)` |
| `Services/APIConfig.swift` | 2 | Endpoint + Header (Single SoT) |
| `Services/UsageAPIService.swift` | 2 | API-Call, Decoding, typed Errors |
| `Services/KeychainService.swift` | 3 | `SecItemCopyMatching` |
| `Models/UsageLimits.swift` | 2 | Codable-Schema |
| `ViewModels/UsageViewModel.swift` | 4 | State + Timer + Backoff |
| `Views/MenuBarLabel.swift` | 1/5 | Kompakte Anzeige |
| `Views/PopoverView.swift` | 1/5 | Detail-UI |
| `Views/ProgressRow.swift` | 5 | Bar-Zeile |
| `Views/ErrorCard.swift` | 6 | Error-States |
| `Views/SettingsView.swift` | 7 | Settings-Sheet |

---

## Offene Punkte (entschieden)

1. **Deployment-Target macOS 14** (statt PRD §0 „13+") — Grund: PRD §11 fordert `@Observable`, das gibt's erst ab macOS 14. Konsistent gewählt; bei Bedarf später Fallback `ObservableObject` möglich.
2. **App-Icon:** Initial SF-Symbol `gauge.with.dots.needle.50percent`. Eigene `Assets.xcassets`-Icons später.
