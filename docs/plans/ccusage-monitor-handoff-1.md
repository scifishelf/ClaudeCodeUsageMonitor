# Handoff: ccusage-monitor — Phase 1 → 2

**Phase:** 1 (MenuBarExtra-Skeleton)
**Datum:** 2026-05-14
**Commit:** <wird nach Commit nachgetragen>

## Diff-Zusammenfassung
- `Views/PopoverView.swift` neu — Header (Refresh/Settings als disabled-Stubs), 3 Dummy-`ProgressView`-Zeilen (5h / 7d / Opus mit hardcoded Werten 6 % / 35 % / 0 %), Footer mit "Zuletzt aktualisiert: vor —" + Quit-Button (`NSApp.terminate(nil)`, ⌘Q)
- `Views/MenuBarLabel.swift` neu — fixer Text `●  --% · --% · --%` in SF-Mono (`.system(.body, design: .monospaced)`)
- `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` aktualisiert — Inline-Dummy aus Phase 0 ersetzt durch `MenuBarExtra { PopoverView() } label: { MenuBarLabel() }`, `.menuBarExtraStyle(.window)` beibehalten
- `xcodegen generate` ausgeführt → beide neuen Files automatisch in `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` registriert (XcodeGen-Sources-Globbing greift rekursiv)

## Berührte Files
- `ClaudeCodeUsageMonitor/Views/PopoverView.swift` — Detail-Popover (Skeleton, Dummy-Daten)
- `ClaudeCodeUsageMonitor/Views/MenuBarLabel.swift` — Menübar-Label (Skeleton)
- `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` — auf Skeleton-Komponenten umgestellt
- `docs/plans/ccusage-monitor.md` — Phase-1-Status auf ✅
- `docs/plans/ccusage-monitor-handoff-1.md` — dieser Handoff

## Getroffene Annahmen
- **Refresh-/Settings-Button im Header sind in Phase 1 absichtlich `disabled(true)`** und tragen `.help(...)`-Tooltips mit Phasen-Verweis. Wird in Phase 4 (Refresh) bzw. Phase 7 (Settings) freigeschaltet.
- **`ProgressView(value:)` als Bar-Stand-in** statt eigener `ProgressRow`-Komponente — ProgressRow ist laut Plan in Phase 5 vorgesehen, Phase 1 nutzt SwiftUI-Standard.
- **Quit-Button-Text "Beenden"** (deutsch, konsistent mit PRD §4.2).
- **`#Preview` in beiden Views** belassen (SwiftUI-Preview-Komfort, kein Runtime-Impact).

## Was bereits funktionierte (ohne Xcode)
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0 …` über alle 4 Swift-Files → exit 0
- `xcodegen generate` zweimal hintereinander → keine echten Diffs an Source-Listen (Idempotenz bestätigt)
- `grep` über `project.pbxproj` zeigt `PopoverView.swift` und `MenuBarLabel.swift` korrekt als `PBXFileReference` + `Sources`-Build-Phase

## Startvoraussetzungen für Phase 2
1. **Build-Verifikation aus Phase 0 und 1 nachholen, sobald Xcode 15+ installiert ist:**
   - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
   - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build` muss exit 0 liefern
   - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'` muss exit 0 liefern
   - Bei Erfolg: Menübar zeigt `●  --% · --% · --%`, Klick öffnet Popover mit 3 Dummy-Rows + Quit
2. XcodeGen weiterhin installiert (`xcodegen 2.45.4`). Vor jeder Phase-2-Datei-Aktion einmal `xcodegen generate`.
3. Für Phase 2 (UsageAPIService) wird kein Live-Keychain benötigt — Tests laufen ausschließlich gegen Mock-`URLProtocol`.

## Offene Risiken
- **Xcode-Install bleibt der einzige echte Blocker (HOCH):** Ohne Xcode keine GUI-Validierung. Sobald Xcode da ist, sollte Phase 1 visuell durchgesehen werden (Popover-Größe ~320 pt, Dark-Mode, kein Dock-Icon, kein Hauptfenster). Falls die Werte 0 %/Bar-Rendering schräg aussehen, ist das ein Phase-5-Fix, kein Phase-1-Regress.
- **`MenuBarExtra` mit `.window`-Style hat in einigen macOS-14-Builds bekannte Flackern bei Resize (NIEDRIG):** Falls in Phase 5 sichtbar, ggf. `.frame(width:, height:)` fixieren statt `height` dynamisch.
- **`NSApp.terminate(nil)` im Footer-Quit-Button benötigt AppKit-Bridge** — wird über `import SwiftUI` automatisch sichtbar (kein expliziter AppKit-Import nötig in SwiftUI-Apps).
