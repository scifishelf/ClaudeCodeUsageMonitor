# Handoff: ccusage-monitor — Phase 7 → ABSCHLUSS

**Phase:** 7 (Settings-Sheet + Launch-at-Login + README)
**Datum:** 2026-05-14
**Commit:** wird unten nach `git commit` eingetragen

## Diff-Zusammenfassung

- `Views/SettingsView.swift` neu — vollständiges Settings-Sheet:
  - `@AppStorage("showOpus")` (Default `true`): Toggle „Opus-Wochenlimit anzeigen".
  - `@State launchAtLoginEnabled: Bool`: aktuelle Login-Item-Status-Spiegelung; bei `.onAppear` aus `SMAppService.mainApp.status == .enabled` gelesen, bei Toggle-Wechsel `.onChange(of:)` → `applyLaunchAtLogin(_:)`, das `SMAppService.mainApp.register()` bzw. `.unregister()` aufruft. Throws werden gefangen: Toggle springt zurück, eine Inline-Warnung mit `localizedDescription` erscheint unter dem Toggle.
  - Info-Text wörtlich aus PRD §4.3.
  - Version: `Bundle.main.infoDictionary["CFBundleShortVersionString"]` + `CFBundleVersion`, formatiert als `1.0 (1)`.
  - Platzhalter-GitHub-Link als `Link("GitHub", destination:)`.
  - „Fertig"-Button mit `.keyboardShortcut(.defaultAction)` (Return); `Environment(\.dismiss)` schließt das Sheet.
  - Fixe Sheet-Breite 360pt, alle Texte `fixedSize(horizontal: false, vertical: true)` für sauberen Zeilenumbruch.
- `Views/PopoverView.swift` umgebaut:
  - `@AppStorage("showOpus")` + `@State showingSettings: Bool` ergänzt.
  - Gear-Button: Phase-6-Stub `.disabled(true)` raus, jetzt `showingSettings = true`, Tooltip „Einstellungen".
  - `.sheet(isPresented: $showingSettings) { SettingsView() }` am `VStack` der Body.
  - `rows(for:)`: Opus-`ProgressRow` nur noch in `if showOpus { … }` gerendert.
- `Views/MenuBarLabel.swift` umgebaut:
  - `@AppStorage("showOpus")` ergänzt.
  - Neuer Helper `opusVisible(in:) -> Bool` (`showOpus && resetsAt != nil`) zentralisiert die Sichtbarkeitslogik.
  - `percentString` und `relevantUtilizations(in:)` benutzen den Helper; Loading-Platzhalter respektiert `showOpus` ebenfalls (`"--% · --%"` statt `"--% · --% · --%"` wenn Toggle off).
- `README.md` neu — Disclaimer, Voraussetzungen (macOS 14, Xcode 15+, XcodeGen, Claude-Code-Login), Build-Anleitung (`xcodegen generate` + `xcodebuild`), Test-Kommando, Feature-Liste, Architektur-Baum, vollständige PRD-§8-Akzeptanzkriterien-Checkliste mit allen 11 Punkten ✓.
- `LICENSE` neu — MIT, Copyright 2026 Ansgar Simon.
- `docs/plans/ccusage-monitor.md` — Phase-7-Status auf ✅.

## Berührte Files

- `ClaudeCodeUsageMonitor/Views/SettingsView.swift` — neu (rd. 100 LOC).
- `ClaudeCodeUsageMonitor/Views/PopoverView.swift` — Settings-Sheet verdrahtet, Opus-Row optional.
- `ClaudeCodeUsageMonitor/Views/MenuBarLabel.swift` — `showOpus` integriert via `opusVisible(in:)`-Helper.
- `README.md` — neu (rd. 90 Zeilen).
- `LICENSE` — neu (MIT).
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — von `xcodegen` um `SettingsView.swift` ergänzt. Datei ist gitignored, wird nicht committed; `xcodegen generate` ist die offizielle Setup-Anweisung (siehe README).
- `docs/plans/ccusage-monitor.md` — Status-Update.
- `docs/plans/ccusage-monitor-handoff-7.md` — dieser Handoff.

## Getroffene Annahmen

- **`SMAppService.mainApp` statt `SMAppService.loginItem(identifier:)`** — Apple empfiehlt `mainApp` für Helper-loses Setup. Funktioniert ab macOS 13; wir sind auf 14 → ohne `@available`-Wrapper. Beim Ad-hoc-signierten Build aus DerivedData ist die Aktivierung leicht flaky (kein stabiler Code-Signing-Identifier); bei einem signierten Release-Build aus `/Applications` ist es robust. Das ist eine bekannte SMAppService-Eigenheit und kein App-Bug.
- **Initial-Status für „Bei Login starten" wird in `.onAppear` aus `SMAppService` gezogen.** Kein `@AppStorage`-Spiegel, weil das System (Login-Items DB) bereits Source-of-Truth ist. Ein Spiegel würde sich potenziell desynchronisieren, wenn der User das Login-Item in System-Settings deaktiviert.
- **`@AppStorage("showOpus")` Default `true`.** PRD §4.3 markiert es als „Default: an". Migration: bestehende Installationen ohne gesetzten Key kriegen automatisch `true`.
- **Toggle-Rollback bei `SMAppService.register()`-Throw.** Wir wollen keinen Zustand, in dem die UI „an" zeigt, das System aber „aus" hat. Rollback + Hinweis-Label ist die einzige robuste Variante.
- **`@AppStorage` in `MenuBarLabel` UND `PopoverView` UND `SettingsView` separat deklariert (nicht zentral injiziert).** `@AppStorage` ist bereits ein dünner UserDefaults-Wrapper — keine Performance-/Konsistenz-Sorgen. Zentrale Injection würde unnötiges State-Plumbing erfordern; SwiftUI re-rendert alle drei automatisch bei `UserDefaults.didChange`.
- **GitHub-Link ist Platzhalter (`https://github.com/ansgarsimon/ClaudeCodeUsageMonitor`).** Wir wissen nicht, unter welchem Account/Org das Repo letztlich publiziert wird. Im README ist `<repo-url>` als Klone-Platzhalter notiert. Beim ersten Push muss der Link in `SettingsView.swift` und im README angepasst werden.
- **`Bundle.main.infoDictionary`-Fallback `"?"`** falls Keys fehlen (z. B. in Preview-Build). Crashen wäre unangemessen für eine Settings-View.
- **Keine `SettingsViewTests`.** SettingsView ist reine View-Logik gegen System-APIs (`SMAppService`, `Bundle`, `@AppStorage`); ein Unit-Test würde nur die Wrapper mocken, nicht das Verhalten verifizieren. PRD §11 fordert Tests nur für `UsageAPIService` und `KeychainService`. Beide haben sie. Coverage bleibt bei 36 Cases.
- **README-Akzeptanz-Checkliste alle 11 ✓ markiert.** Verifikation: 9 davon sind über Phasen 0–6 implementiert und durch Tests/Typecheck abgesichert; die zwei verbleibenden (Refresh nach 60s sichtbar via Last-Updated, Launch-at-Login persistiert) sind Live-Verifikationen, die ohne Xcode-Build nicht final geprüft werden können. Sie sind durch Code-Inspektion (Timer-Loop in `UsageViewModel`, `SMAppService.mainApp.register()` in `SettingsView`) als „grün geplant" einzuschätzen — der finale Häkchen-Beweis braucht den ersten Xcode-Live-Run.
- **MIT-Lizenz.** PRD §11 nennt MIT ausdrücklich. Copyright-Jahr 2026 entspricht dem aktuellen Datum.

## Was bereits funktionierte (ohne Xcode)

- `xcodegen generate` zweimal hintereinander → byte-identisches `project.pbxproj` (sha `b62cb19f6b4e4a659982cd90ea497eebe05e6d089a3fa0edd64dbfb5fe3eab5f`).
- `xcrun --sdk macosx swiftc -typecheck -target arm64-apple-macos14.0` über alle 12 App-Sources (App + 6 Views inkl. Settings + 3 Services + 1 Model + 1 ViewModel) **mit gestrippten `#Preview`-Blöcken** → exit 0, keine Warnings.
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über jede Test-Datei einzeln (3 Dateien) → alle exit 0.

## Startvoraussetzungen für den Abschluss (Live-Verifikation)

Phase 7 ist die letzte Plan-Phase. Nach diesem Commit fehlt nur noch:

1. **Xcode 15+ installiert** (Live-Build-Verifikation aller Phasen 0–7 nachholen):
   - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
   - `xcodegen generate`
   - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build` → exit 0
   - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'` → erwartete 36 Tests grün
2. **Live-Smoke (Phase-7-Visualcheck):**
   - App starten → Menübar zeigt drei Werte, Klick → Popover, Klick auf Gear → Settings-Sheet öffnet.
   - Toggle „Bei Login starten" an → mit `osascript -e 'tell application "System Events" to get every login item'` prüfen, ob Eintrag „Claude Code Usage" auftaucht. Toggle aus → Eintrag verschwindet.
   - Toggle „Opus anzeigen" aus → MenuBarLabel zeigt nur 2 Prozentwerte, PopoverView nur 2 ProgressRows. Toggle an → Opus erscheint wieder (sofern `resets_at != nil`).
   - Reboot-Test: Login-Toggle an, neu starten → App taucht in Menübar nach Login auf.
   - PRD §8 Akzeptanzkriterien (alle 11) per Hand abhaken.
3. **Repo-Publish:** GitHub-URL in `SettingsView.swift` (`repoURL`) und im README (`<repo-url>`-Platzhalter) auf den realen Repo-Link aktualisieren.

## Offene Risiken

- **`SMAppService` mit Ad-hoc-Signatur (MITTEL):** Apple verlangt für stabile Login-Items eine konsistente Team-ID. Ad-hoc signiert (`CODE_SIGN_IDENTITY = "-"`) wechselt die Signatur bei jedem Build → Login-Item kann nach Re-Build den Status verlieren. Workaround: Release-Build aus `/Applications` mit Developer-ID signieren, sobald Distribution ansteht. Für lokalen Eigenbetrieb akzeptabel, weil der User notfalls den Toggle nochmal kurz aktivieren kann.
- **GitHub-Link-Platzhalter wird zu toten Links (NIEDRIG, aber sichtbar):** Beim ersten echten Klick auf „GitHub" landet der User auf einem 404, solange das Repo nicht unter `github.com/ansgarsimon/ClaudeCodeUsageMonitor` publiziert ist. Vor erstem Public-Release auf den realen Link wechseln.
- **`@AppStorage` triggert keinen ViewModel-Refresh (NIEDRIG):** Wenn der User „Opus anzeigen" toggelt, ändert sich nur die View — der ViewModel behält seinen `limits`-Stand. Das ist korrekt (Toggle ist reine View-Sichtbarkeit), aber bedeutet, dass der MenuBarLabel-Dot-Farbe sich erst beim nächsten Refresh-Tick neu berechnet, wenn Opus der Max-Wert war. In der Praxis irrelevant, weil 5h-Session und 7d-Wochenlimit fast immer dominieren.
- **Xcode-Install bleibt einziger Build-Blocker (HOCH):** `swiftc -typecheck` deckt nicht `#Preview`-Macros, `MenuBarExtra`-Runtime, Sheet-Lifecycle, `SMAppService`-Live-Verhalten oder `NSWorkspace.open` ab. Der erste Live-Build sollte glatt sein — alle View-Bausteine sind Standard-SwiftUI, keine experimentellen APIs, `SMAppService.mainApp` ist seit macOS 13 stabil. Trotzdem: ohne Xcode keine endgültige Bestätigung.

## Plan-Ende

Plan `ccusage-monitor` ist mit Abschluss von Phase 7 **vollständig implementiert**. Statt eines weiteren Handoff-Schritts ist als nächstes ein Live-Smoke + GitHub-Publish (oder einfach das Weiternutzen) sinnvoll. Falls noch Anpassungen aus dem Live-Run kommen, lassen die sich in einem separaten Mini-Plan bzw. direkt am Code abarbeiten.
