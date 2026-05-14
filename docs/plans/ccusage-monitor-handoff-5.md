# Handoff: ccusage-monitor — Phase 5 → 6

**Phase:** 5 (Popover-UI gegen ViewModel binden, ProgressRow, MenuBarLabel-Final)
**Datum:** 2026-05-14
**Commit:** <wird im Phase-Ende-Commit nachgetragen>

## Diff-Zusammenfassung

- `Views/UsageFormatting.swift` neu — zwei pure Helper-Enums:
  - `UsageColor.color(for:)` — PRD §4.4 Schwellwerte: `<80 green / 80–94 orange / ≥95 red`. Eingabe ist Prozent (0–100), nicht Fraktion — passend zum API-Schema (`utilization: 6.0` = 6%).
  - `UsageFormatting.resetCountdown(to:now:)` — "Reset in 4h 23min", "Reset in 2d 8h", "Reset in <1min", "Reset überfällig", "Kein aktiver Zeitraum" (für `nil`). Bewusst custom statt `RelativeDateTimeFormatter`/`DateComponentsFormatter`, weil diese in `de_DE` "vor 4 Std." liefern und das PRD-Wording exakt verlangt.
  - `UsageFormatting.lastUpdatedRelative(_:now:)` — "vor 12s" / "vor 4min" / "vor 1h 23min" / "noch nie aktualisiert".
- `Views/ProgressRow.swift` neu — wiederverwendbare Bar-Zeile (Title + Prozent + `ProgressView(value:)` mit `.tint(UsageColor.color(...))` + `TimelineView(.periodic(by: 1))`-Countdown). Wert wird über `min(max(percent / 100, 0), 1)` geklemmt, damit ein hypothetischer >100%-Wert die Bar nicht zerschießt.
- `Views/PopoverView.swift` komplett überarbeitet — gegen `UsageViewModel` gebunden:
  - Header: Titel + Refresh-Button (Spinner während `state == .loading`, sonst `arrow.clockwise`; Click → `Task { await viewModel.refreshNow() }`) + Settings-Button (Phase 7, `.disabled(true)`).
  - Content-Branch: `viewModel.limits != nil` → drei `ProgressRow`s; sonst `LoadingPlaceholder` (idle/loading) oder `ErrorPlaceholder` (state == .error, kein last-good). Wenn `limits != nil` UND state == .error → drei Bars + zarter `ErrorBanner` darunter (Offline-/Backoff-Fallback aus PRD §5).
  - Footer: `TimelineView(.periodic(by: 1))` rendert "Zuletzt aktualisiert: vor Xs" live; Quit-Button mit `⌘Q`.
  - Phase-5-internes `usageErrorMessage(for:)`-Mapping deckt alle 11 `UsageErrorKind`-Cases mit menschlich-lesbarem Text ab; Phase 6 zerlegt das in dedizierte Karten mit Action-Buttons (Schlüsselbund öffnen etc.).
- `Views/MenuBarLabel.swift` komplett überarbeitet — gegen `UsageViewModel`:
  - `circle.fill` in Max-Utilization-Farbe + SF-Mono-Text "X% · Y% [· Z%]". Wenn `seven_day_opus.resets_at == nil` → Opus weggelassen UND aus dem Max-Vergleich ausgenommen (sonst würde eine permanent grüne 0%-Opus-Zeile die Farbcodierung blockieren).
  - `.task { viewModel.start() }` — Auto-Refresh-Loop startet, sobald die Menübar gerendert ist. `start()` ist gegen Mehrfach-Aufruf gegated (`loopTask == nil`-Guard), also idempotent.
  - Fallback `--% · --% · --%` solange `limits == nil`. Dot-Farbe = `.secondary` (idle) / `.orange` (Fehler ohne last-good).
- `ClaudeCodeUsageMonitorApp.swift` — `@State`-`UsageViewModel` injiziert konkrete `UsageAPIService()` + `KeychainService()`, gibt das VM an `PopoverView` und `MenuBarLabel`. Keine Dummy-Daten mehr.
- `ViewModels/UsageViewModel.swift` — zwei Eingriffe:
  - `init` jetzt `nonisolated`, damit `@State`-Initialisierung im `App`-Struct nicht in MainActor-Friktion läuft. Der Initializer berührt keinen `@MainActor`-State.
  - Storage-Properties `api / keychain / now / sleep` als `private nonisolated let` mit `@Sendable`-Closures. `now: @MainActor () -> Date` → `now: @Sendable () -> Date`; das Call-Site (`handleSuccess`, `scheduleBackoff`) lebt sowieso auf `@MainActor`, und ein `@Sendable`-Callable lässt sich von dort frei aufrufen. Default-Wert war `Date.init` (nicht `@Sendable`) und wurde durch `{ Date() }` ersetzt, damit der Sendable-Konvertierung Warning verschwindet.
  - Effekt: `swiftc -typecheck` für `-target arm64-apple-macos14.0` exit 0 ohne Warnings.

## Berührte Files

- `ClaudeCodeUsageMonitor/Views/UsageFormatting.swift` — neu, pure Helper.
- `ClaudeCodeUsageMonitor/Views/ProgressRow.swift` — neu.
- `ClaudeCodeUsageMonitor/Views/PopoverView.swift` — vollständig überarbeitet.
- `ClaudeCodeUsageMonitor/Views/MenuBarLabel.swift` — vollständig überarbeitet.
- `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` — ViewModel-DI ergänzt.
- `ClaudeCodeUsageMonitor/ViewModels/UsageViewModel.swift` — `nonisolated init`, `@Sendable`-Storage.
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — via `xcodegen` regeneriert (5 betroffene .swift-Dateien × 4 Einträge = 20 Matches verifiziert).
- `docs/plans/ccusage-monitor.md` — Phase-5-Status auf ✅.
- `docs/plans/ccusage-monitor-handoff-5.md` — dieser Handoff.

## Getroffene Annahmen

- **`utilization` ist Prozent (0–100), nicht Fraktion (0–1).** Das PRD-Schema (`"utilization": 6.0` bei 6%) belegt das. `ProgressRow` rechnet `percent / 100` für `ProgressView(value:)` (das nimmt 0–1).
- **Opus aus Max-Vergleich raus, wenn `resets_at == nil`.** Sonst würde eine permanent 0%-Opus-Zeile die Dot-Farbe auf grün zwingen, obwohl `five_hour` evtl. rot ist. Konsistent mit der „Opus weglassen"-Regel im Label.
- **`.task { viewModel.start() }` auf `MenuBarLabel`.** Die Label-View wird gerendert, sobald die App im Menübar erscheint, und bleibt der gesamten App-Laufzeit präsent — guter Ort für den Lifecycle-Hook. `start()` hat einen `loopTask == nil`-Guard; Doppelaufrufe sind unproblematisch.
- **`#Preview`-Blöcke sind nur in Xcode auflösbar.** Standalone-`swiftc -typecheck` schlägt fehl, weil das `PreviewsMacros`-Plugin nur die Xcode-Toolchain mitbringt. Für die Phase-5-Validierung wurden die Preview-Blöcke per `perl -ne 'last if /^#Preview/'` aus Temp-Kopien gestrippt; in Xcode bauen sie sauber.
- **`now: @Sendable () -> Date` statt `@MainActor () -> Date`.** Strict-Isolation-konformes Storage in der `nonisolated init`. Der Read-Pfad bleibt auf `@MainActor`, also semantisch unverändert.
- **`Date.init`-Default ersetzt durch `{ Date() }`.** Sonst meckert der Compiler über non-Sendable Funktionswert. Verhalten identisch.
- **Custom Reset-Format statt `DateComponentsFormatter`.** Letzteres liefert in `de_DE` "4 Std., 23 Min." — PRD will exakt "4h 23min". Eigene String-Concatenation ist deterministisch und Locale-frei.
- **Settings-Button im Header bleibt `.disabled(true)`.** Phase 7 baut das Settings-Sheet; sichtbarer Platzhalter signalisiert dem User, dass da was kommt.
- **Phase-6-Mapping als Inline-Funktion `usageErrorMessage(for:)`.** Phase 6 wird das in eine dedizierte `ErrorCard`-View verlagern und Action-Buttons (Schlüsselbund öffnen, Claude Code starten) anhängen.

## Was bereits funktionierte (ohne Xcode)

- `xcrun --sdk macosx swiftc -typecheck -target arm64-apple-macos14.0` über alle 10 App-Sources (App + 4 Views + 3 Services + 1 Model + 1 ViewModel) **mit gestrippten `#Preview`-Blöcken** → exit 0, keine Warnings.
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über jede Test-Datei einzeln (3 Dateien) → alle exit 0.
- `xcodegen generate` zweimal hintereinander → byte-identisches `project.pbxproj` (Idempotenz). `grep` auf die 5 betroffenen Swift-Files: 20 Matches (4 je Datei, wie erwartet von xcodegen).

## Startvoraussetzungen für Phase 6

1. **Xcode 15+ installiert** (Live-Build-/Test-Verifikation aus Phasen 0–5 nachholen).
   - Erwartete Test-Summe weiterhin **36** (Phase 5 fügt keine neuen Unit-Tests hinzu — UI-Tests sind out of scope laut PRD §11):
     - Phase 2: 11 (UsageAPIServiceTests)
     - Phase 3: 9 (KeychainPayloadParserTests)
     - Phase 4: 16 (UsageViewModelTests)
   - Kommandos:
     - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
     - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build`
     - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'`
2. **Live-Smoke (Phase-5-Visualcheck):**
   - Erster Run → macOS-Keychain-Dialog für `Claude Code-credentials` → "Immer erlauben".
   - Innerhalb <3s drei Bars + Werte (PRD §8 Akzeptanz).
   - Footer-Counter ("Zuletzt aktualisiert: vor Xs") tickt sichtbar; nach 60s zweite Aktualisierung.
   - Refresh-Button im Header zeigt Spinner während `loading`, danach `arrow.clockwise`.
   - Dot-Farbe in der Menübar entspricht Max-Utilization (z. B. grün/orange/rot je nach Werten).
   - Light-/Dark-Mode-Wechsel via Systemeinstellung: alle Texte/Bars lesbar.
3. **Phase-6-Aufgabe:** PRD §5 Error-Cases mit dedizierten Cards umsetzen — insbesondere:
   - `keychainNotFound` → Anleitung "Claude Code starten und einloggen".
   - `keychainAccessDenied` → Button "Schlüsselbundverwaltung öffnen" (`NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app"))` oder eleganter via `x-apple.systempreferences:`-URL).
   - Offline-Fallback: wenn `limits != nil` UND `state == .network(...)` → Footer-Badge "offline · vor 4min" (statt nur Caption-Text).
   - Backoff-Countdown im Banner: `viewModel.nextRetryAt` per `TimelineView` als "Nächster Versuch in Xs".
   - Decoding-Error: technischen `String(describing: ...)`-Output in Disclosure-Group verstecken, primärer Text nur "Antwort konnte nicht gelesen werden" + "Endpoint-Schema evtl. geändert".

## Offene Risiken

- **Xcode-Install bleibt der einzige Build-Blocker (HOCH):** `swiftc -typecheck` deckt Semantik + Sendable-Modell, aber NICHT die `#Preview`-Macros, `@testable import`-Auflösung und das `MenuBarExtra`-Runtime-Verhalten (Popover-Sizing, Light/Dark, `.window`-Style-Quirks) ab. Erster `xcodebuild`-Lauf in Phase 6 bringt das ans Licht; erwartete Fixes sind Einzeiler (View-Padding, etc.).
- **`.task`-Lifecycle auf `MenuBarLabel` (NIEDRIG):** Wenn macOS die Menübar-View aus irgendeinem Grund verwirft und neu rendert (z. B. Display-Mode-Wechsel), läuft `.task` neu — `start()` ist idempotent (Guard), aber wenn der Loop währenddessen aktiv im `Task.sleep` hängt, läuft der alte Loop weiter. Im Worst Case zwei Loops, die beide refreshen → doppelter API-Call alle 60s. Fix wäre `stop()` in einem `onDisappear`, aber da `.window`-Style das Disappear-Verhalten der Label-View unklar definiert (Apple-API), wird das Phase 6 erst dann fixen, wenn der Live-Smoke das Verhalten zeigt.
- **`TimelineView(.periodic(by: 1))`-Stromverbrauch (NIEDRIG):** Drei `TimelineView`s im Popover + einer im Footer rendern jede Sekunde neu, solange das Popover sichtbar ist. PRD §6 fordert "CPU <1%". Im geschlossenen Popover ist die View nicht montiert → CPU-Last entsteht nur beim aktiven Hinschauen. Wenn das Verhalten doch zu schaukeln beginnt, kann Phase 6 auf `.periodic(by: 5)` reduzieren oder den Footer auf `Date.now`-on-render umstellen.
- **Live-Verifikation der API-Spezifikation weiterhin offen (MITTEL):** Endpoint und Keychain-Format sind PRD-getreu modelliert, aber noch nie gegen Live-Daten geprüft. Erster echter App-Run in Phase 5/6-Smoke bringt das ans Licht.
- **`Date.init` → `{ Date() }`-Wechsel (NIEDRIG):** Semantisch identisch. Tests in Phase 4 nutzen einen festen `Self.fixedNow` und sind nicht betroffen.
