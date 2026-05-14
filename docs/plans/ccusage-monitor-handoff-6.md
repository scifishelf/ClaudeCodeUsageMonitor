# Handoff: ccusage-monitor — Phase 6 → 7

**Phase:** 6 (Error-State-Polish, alle PRD §5 Cases)
**Datum:** 2026-05-14
**Commit:** 4845ced6649ef32381cd84710f49cde0e0163d4b

## Diff-Zusammenfassung

- `Views/ErrorCard.swift` neu — drei zusammengehörige Bausteine in einer Datei:
  - `UsageErrorPresentation` (Struct + Builder `make(for:)`): reines Mapping `UsageErrorKind → (symbolName, symbolColor, title, body, technicalDetail?, primaryAction?, allowRetry)`. Pur — keine View-Referenzen, damit das Mapping isoliert lesbar/testbar bleibt. Deckt alle 11 `UsageErrorKind`-Cases ab.
  - `ErrorCard` (volle Karte): SF-Symbol-Icon links, Titel + Body rechts; `DisclosureGroup "Technische Details"` für `technicalDetail` (Decoding-Messages, OSStatus, Keychain-Parse-Detail); `TimelineView(.periodic(by:1))`-Countdown unter dem Body, wenn `viewModel.nextRetryAt != nil`; Action-Buttons in einer HStack — `Schlüsselbundverwaltung öffnen` (nur bei `keychainAccessDenied`, via `NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app"))`) und `Erneut versuchen` (in allen Cases außer `forbidden`, weil dort ein Retry semantisch nichts ändert).
  - `ErrorBanner` (Kompakt-Variante): einzeiliger Banner mit Icon + Titel + rechtsseitigem Retry-Countdown, ausgelegt zum Anhängen unterhalb der drei `ProgressRow`s im „last-good vorhanden + neuer Fehler"-Fall. Roundend-Rect-Hintergrund + Border in Symbolfarbe (35% opacity) für visuelles Gewicht ohne UI-Lärm.
  - `OfflineBadge`: kleines Capsule-Pill `wifi.slash · "offline"` in orange, fürs Footer.
- `Views/PopoverView.swift` umgebaut:
  - Inline-`usageErrorMessage(for:)` und Phase-5-Stub-`ErrorPlaceholder`/`ErrorBanner` ENTFERNT — durch die neuen Bausteine aus `ErrorCard.swift` ersetzt.
  - Content-Branch im „kein last-good"-Pfad rendert jetzt `ErrorCard(kind:, nextRetryAt: viewModel.nextRetryAt) { Task { await viewModel.refreshNow() } }`.
  - Content-Branch im „last-good vorhanden"-Pfad rendert weiter die drei Rows + neuen `ErrorBanner(kind:, nextRetryAt:)` darunter.
  - Footer hat jetzt ein berechnetes `showOfflineBadge` (`limits != nil && state == .error(.network)`) und zeigt dann `OfflineBadge()` zwischen Last-Updated und Quit-Button.
- `docs/plans/ccusage-monitor.md` — Phase-6-Status auf ✅.

## Berührte Files

- `ClaudeCodeUsageMonitor/Views/ErrorCard.swift` — neu (rd. 230 LOC: Presentation-Struct + 3 Views).
- `ClaudeCodeUsageMonitor/Views/PopoverView.swift` — refactored gegen ErrorCard/ErrorBanner/OfflineBadge, Phase-5-Stubs entfernt.
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — via `xcodegen` automatisch um die neue Datei ergänzt (4 zusätzliche Matches → +4 = 24 statt 20). Datei ist gitignored, wird also NICHT committet; `xcodegen generate` ist die Setup-Anweisung im README (Phase 7).
- `docs/plans/ccusage-monitor.md` — Status-Update.
- `docs/plans/ccusage-monitor-handoff-6.md` — dieser Handoff.

## Getroffene Annahmen

- **`UsageErrorPresentation` als reine Daten-Struct, nicht Enum mit assoc. Values.** Hält das Mapping flach und macht künftige Cases (z. B. Phase 7 Settings-Fehler) ergänzbar, ohne dass jede View-Datei das Enum kennen muss.
- **`primaryAction` nur dort, wo es einen konkreten Recovery-Pfad gibt.** Aktuell nur `keychainAccessDenied → Schlüsselbundverwaltung öffnen`. `keychainNotFound` zeigt explizit den Text „Bitte Claude Code im Terminal starten", aber KEIN Button — wir wissen nicht zuverlässig, wo `claude` installiert ist (Homebrew, npm-global, manuelles Setup), und ein „Öffnen"-Button, der ins Leere zeigt, ist schlechter als kein Button.
- **`allowRetry = false` bei `forbidden`.** Ein 403 ist eine Konto-Berechtigung; ein Retry-Tick ändert daran nichts. Bei allen anderen Cases bleibt Retry aktiv, weil:
  - Keychain-Fehler: User kann zwischen „Erlauben" im Dialog hin/her wechseln und dann Retry drücken.
  - Rate-Limit/Server/Network/Decoding/Unexpected: alles transient.
  - `unauthorized`: erlaubt Retry, weil User Claude Code im Terminal starten und dann zurückkommen kann.
- **`OfflineBadge` nur bei `.network`-Case, NICHT bei `.rateLimited`/`.server`.** PRD §5 spricht explizit von „Network offline" als eigenem Anzeigefall. Bei `.rateLimited` ist die Verbindung intakt, das wäre irreführend. Decoding-Errors sind ebenfalls kein Offline.
- **`ErrorBanner` zeigt nur Retry-Countdown, keinen Body.** Beim „last-good vorhanden"-Fall sehen User die echten Zahlen — der Banner muss nur signalisieren „Werte sind veraltet, neuer Versuch in Xs". Voller Body wäre redundant. Wer mehr Info braucht, sieht in der Headerzeile (Refresh-Button) und kann manuell `Refresh` klicken; bei Bedarf kann Phase 7 einen Disclosure am Banner anhängen.
- **`DisclosureGroup` für technische Details statt Inline-Code-Block.** Decoding-Messages sind oft 200+ Zeichen Swift-typed-Error-Output, die das Layout zerschlagen würden. Default-eingeklappt → primärer Text bleibt sauber, Power-User kann aufklappen + per `.textSelection(.enabled)` copy-pasten.
- **`NSWorkspace.shared.open(...)` mit File-URL statt `x-apple.systempreferences:`-URL.** Letzteres öffnet System-Settings, was unter macOS 14 sehr unzuverlässig auf Keychain-Sub-Panes ankommt. Schlüsselbundverwaltung.app bleibt der präzise Anlaufpunkt.
- **Hintergrund-/Border-Farben im `ErrorBanner`/`OfflineBadge` mit Opacity gerendert, nicht Custom-Color-Asset.** Hält den Mode-Switch Light/Dark trivial (`Color(nsColor: .windowBackgroundColor)` adaptiert sich automatisch). Asset-Catalog-Pflege spart das.

## Was bereits funktionierte (ohne Xcode)

- `xcodegen generate` zweimal hintereinander → byte-identisches `project.pbxproj` (sha verifiziert `68c9788c…` = `68c9788c…`).
- `xcrun --sdk macosx swiftc -typecheck -target arm64-apple-macos14.0` über alle 11 App-Sources (App + 5 Views + 3 Services + 1 Model + 1 ViewModel) **mit gestrippten `#Preview`-Blöcken** → exit 0, keine Warnings.
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über jede Test-Datei einzeln (3 Dateien) → alle exit 0.
- `grep -c "ErrorCard" ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` → **4** (PBXBuildFile, PBXFileReference, PBXGroup, PBXSourcesBuildPhase — Standard-xcodegen-Pattern).

## Startvoraussetzungen für Phase 7

1. **Xcode 15+ installiert** (Live-Build-/Test-Verifikation aller Phasen 0–6 nachholen):
   - Erwartete Test-Summe weiterhin **36** (Phase 6 fügt keine neuen Tests hinzu — `ErrorCard` ist View-Code, das Mapping liegt bewusst rein und ist trivial-deterministisch; ein Test-File wäre Overhead).
   - Kommandos:
     - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
     - `xcodegen generate`
     - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build`
     - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'`
2. **Live-Smoke (Phase-6-Visualcheck):**
   - Keychain-Eintrag temp. umbenennen (`security set-generic-password-partition-list -S '' -k '<login-pw>' -s 'Claude Code-credentials-disabled'`) → App muss `ErrorCard` mit Titel „Keine Claude-Code-Anmeldung gefunden" zeigen, „Erneut versuchen"-Button reagiert.
   - Bei Keychain-Dialog-Verweigerung → `ErrorCard` mit „Keychain-Zugriff verweigert" + funktionierendem „Schlüsselbundverwaltung öffnen"-Button.
   - WLAN aus → Offline-Footer-Badge erscheint (sobald ein last-good geladen war); Banner unter den Rows zeigt Retry-Countdown, der live tickt.
   - `httpstat.us/429`-Fallback (via temp. `URLSession`-Hijack — out-of-MVP) → `ErrorCard.kind == .rateLimited` mit Countdown.
   - Decoding-Error simulieren (Mock-API liefert kaputtes JSON in Preview) → DisclosureGroup-„Technische Details" aufklappen, Inhalt selektierbar.
3. **Phase-7-Aufgabe:** Settings-Sheet + Launch-at-Login + README. Konkret:
   - `Views/SettingsView.swift` als `.sheet`-Aufruf aus dem Header-Gear-Button — Toggle `Bei Login starten` (`SMAppService.mainApp.register()` / `.unregister()`) + Toggle `Opus-Wochenlimit anzeigen` (`@AppStorage("showOpus")` — wenn `false`, im `MenuBarLabel` + `PopoverView`-Rows den Opus-Block weglassen, auch wenn `resets_at != nil`).
   - PRD §4.3 Info-Text wörtlich + Version aus `Bundle.main.infoDictionary["CFBundleShortVersionString"]`.
   - `README.md` neu: Disclaimer „Endpoint inoffiziell, keine Anthropic-Affiliation", Build-Anleitung (`brew install xcodegen && xcodegen generate && open ClaudeCodeUsageMonitor.xcodeproj`), MIT-Lizenz, Screenshots.
   - Akzeptanzkriterien aus PRD §8 (alle 11) als Checkliste durchgehen.

## Offene Risiken

- **Xcode-Install bleibt der einzige Build-Blocker (HOCH):** `swiftc -typecheck` deckt nicht die `#Preview`-Macros, `MenuBarExtra`-Runtime, `NSWorkspace.open`-Live-Verhalten oder `SMAppService` (Phase 7) ab. Erster Live-Build sollte glatt sein — alle View-Bausteine sind Standard-SwiftUI, keine experimentellen APIs.
- **`Schlüsselbundverwaltung öffnen`-Pfad-Hardcode (NIEDRIG):** `/System/Applications/Utilities/Keychain Access.app` existiert auf macOS 14/15 zuverlässig. Falls Apple das verschiebt (sehr unwahrscheinlich für Utilities), greift `NSWorkspace.shared.open` ins Leere — nicht crash-relevant, nur funktionslos. Fallback wäre `NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preferences.password")!)`, aber das öffnet die System-Settings-„Passwörter"-Sektion, was nicht ganz das gleiche ist. Phase 7 könnte das mit `NSWorkspace.URLForApplicationWithBundleIdentifier("com.apple.keychainaccess")` robuster machen.
- **`TimelineView`-Stromverbrauch bleibt MITTEL bei aktivem Fehler:** Zwischen `ErrorCard`-Countdown, drei `ProgressRow`-Countdowns und Footer-Tick rendern jetzt bis zu 5 Timeline-Views jede Sekunde, solange das Popover offen IST. Im geschlossenen Popover ist das alles ausgehängt → keine CPU-Last. PRD §6 „<1%" wird erst verifizierbar mit Live-App.
- **`viewModel.nextRetryAt` in der `ErrorCard` ist nur ein einzelner Snapshot beim View-Build (NIEDRIG):** Der `TimelineView` tickt zwar lokal, aber wenn das ViewModel `nextRetryAt` während eines Refresh-Cycles aktualisiert, baut SwiftUI die `ErrorCard` neu, weil `@Observable`-Read-Tracking greift. Verifikation in Phase 7 Live-Smoke.
- **`@AppStorage("showOpus")` für Phase 7 bricht eventuell die `Opus aus Max-Vergleich raus`-Logik (NIEDRIG):** Aktuell ist Sichtbarkeit an `resets_at != nil` gekoppelt; mit User-Toggle muss das in `MenuBarLabel.relevantUtilizations` UND in `PopoverView.rows(for:)` mitberücksichtigt werden. Phase 7 muss das sauber sequenzieren.
