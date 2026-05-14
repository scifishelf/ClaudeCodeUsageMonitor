# Handoff: ccusage-monitor — Phase 0 → 1

**Phase:** 0 (Repo- & Projekt-Setup)
**Datum:** 2026-05-14
**Commit:** wird beim Commit ergänzt

## Diff-Zusammenfassung
- Repo initialisiert (`git init -b main`), `.gitignore` mit Xcode/macOS-Patterns angelegt
- Plan-Datei nach `docs/plans/ccusage-monitor.md` gespiegelt (Protokoll-konform)
- `project.yml` (XcodeGen-Spec) — App-Target `ClaudeCodeUsageMonitor` + Test-Target `ClaudeCodeUsageMonitorTests`, macOS 14 Deployment-Target, ad-hoc-Signing, Hardened Runtime aus, Frameworks `Security` + `ServiceManagement`, `LSUIElement: true`
- Skeleton-Sourcen:
  - `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` — `@main` mit `MenuBarExtra(.window)`, Dummy-Label `●  --% · --% · --%` in SF Mono, Quit-Button via `NSApp.terminate(nil)`
  - `ClaudeCodeUsageMonitorTests/PlaceholderTests.swift` — Trivial-Smoke (`XCTAssertTrue(true)`)
- `xcodegen generate` ausgeführt → `.xcodeproj` erstellt (nicht eingecheckt, regenerierbar)

## Berührte Files
- `.gitignore` — Xcode-/macOS-Artefakte ausschließen, `.xcodeproj/` regeneriert sich aus `project.yml`
- `project.yml` — Single source of truth fürs Projekt-Layout
- `docs/plans/ccusage-monitor.md` — Plan-Mirror (Protokoll-konform)
- `ClaudeCodeUsageMonitor/ClaudeCodeUsageMonitorApp.swift` — App-Entry
- `ClaudeCodeUsageMonitorTests/PlaceholderTests.swift` — Test-Target-Smoke

## Getroffene Annahmen
- **Deployment-Target macOS 14** (statt PRD §0 „13+") — Grund: `@Observable`-Macro (PRD §11) braucht macOS 14
- **Bundle-Identifier:** `dev.ansgar.ClaudeCodeUsageMonitor` (eindeutig pro User, keine echte Domain nötig fürs ad-hoc-Sign)
- **App-Icon:** Vorerst nicht — Menübar nutzt Text-Label `●  --% · --% · --%`, Asset-Icon kommt später
- **`.xcodeproj` wird nicht eingecheckt** — Regenerierung aus `project.yml` via `xcodegen generate`; vermeidet Merge-Konflikte und ist explizit über `.gitignore` ausgeschlossen

## Startvoraussetzungen für Phase 1
1. **⚠ Xcode 15+ muss installiert sein** (Mac App Store oder Apple Developer Portal). Aktuell sind auf dieser Maschine nur Command Line Tools aktiv (`/Library/Developer/CommandLineTools`), daher konnte `xcodebuild build` und `xcodebuild test` in Phase 0 **nicht** ausgeführt werden.
   - Nach Xcode-Install: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` ausführen
   - Verifikation: `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build` muss exit 0 liefern
   - Sowie: `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'`
2. XcodeGen ist installiert (`brew install xcodegen` wurde in Phase 0 erledigt → `xcodegen 2.45.4`).
3. Vor Phase-1-Code-Änderungen einmal `xcodegen generate` laufen lassen.

## Was bereits funktionierte (ohne Xcode)
- `swiftc -parse` über `ClaudeCodeUsageMonitorApp.swift` und `PlaceholderTests.swift` → exit 0 (Syntax/Imports korrekt)
- `xcodegen generate` ist idempotent — zweimal hintereinander → identischer Projekt-Stand
- Git-Status ist sauber: nur Repo-Files (.gitignore, project.yml, docs/, sourcen), keine generierten Artefakte

## Offene Risiken
- **Xcode-Install-Voraussetzung (HOCH):** Phase 1 kann nicht abgeschlossen werden, solange Xcode fehlt — keine Build-Verifikation möglich. Erste Aktion in Phase 1: Xcode-Verfügbarkeit prüfen, sonst stoppen und User informieren.
- **macOS-14-Baseline (NIEDRIG):** PRD nennt 13+, wir bauen auf 14. Falls Test-Maschine auf macOS 13 läuft, App startet nicht. Bei Bedarf in Phase 4 auf `ObservableObject`-Fallback wechseln und Deployment-Target zurück auf 13.
- **Bundle-Identifier-Kollision (NIEDRIG):** Falls jemand anderes `dev.ansgar.ClaudeCodeUsageMonitor` schon registriert hat — unwahrscheinlich, da nur ad-hoc-Sign.
