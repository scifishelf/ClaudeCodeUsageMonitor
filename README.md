# Claude Code Usage Monitor

Passive macOS-Menübar-App, die die Usage-Limits von Claude Code (5h-Session, 7-Tage-Wochenlimit, 7-Tage-Opus) live anzeigt und alle 60 Sekunden im Hintergrund aktualisiert.

```
●  6% · 35% · 0%
```

## Disclaimer

Diese App ist **inoffiziell** und liest Daten aus einem **undokumentierten** OAuth-Endpoint von Anthropic (`https://api.anthropic.com/api/oauth/usage`). Der Endpoint ist nicht Teil der öffentlichen API, ist nicht von Anthropic dokumentiert, und kann sich jederzeit ohne Vorwarnung ändern oder verschwinden. Es besteht keinerlei Verbindung zu Anthropic.

Die App speichert keine Daten, sendet keine Telemetrie und nutzt ausschließlich OAuth-Credentials, die Claude Code selbst bereits im macOS-Schlüsselbund hinterlegt hat (Service `Claude Code-credentials`). Es gibt keinen separaten Login-Flow.

## Voraussetzungen

- macOS 14 (Sonoma) oder neuer
- Xcode 15+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Claude Code installiert und mindestens einmal interaktiv eingeloggt (damit OAuth-Credentials im Keychain liegen)

## Build & Run

```bash
# 1. Repository klonen
git clone git@github.com:scifishelf/ClaudeCodeUsageMonitor.git
cd ClaudeCodeUsageMonitor

# 2. XcodeGen installieren (falls noch nicht vorhanden)
brew install xcodegen

# 3. .xcodeproj generieren
xcodegen generate

# 4. In Xcode öffnen und mit ⌘R starten
open ClaudeCodeUsageMonitor.xcodeproj

# Oder auf der Kommandozeile:
xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj \
           -scheme ClaudeCodeUsageMonitor \
           -configuration Release \
           build
```

Die App ist ad-hoc signiert (`CODE_SIGN_IDENTITY = "-"`), Hardened Runtime ist deaktiviert, damit der Zugriff auf das Keychain-Item von Claude Code funktioniert. Ein Apple-Developer-Account ist für den lokalen Build **nicht** nötig.

Beim ersten Start fragt macOS, ob die App auf `Claude Code-credentials` im Schlüsselbund zugreifen darf. Mit „Immer erlauben" bestätigen.

## Tests

```bash
xcodegen generate
xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj \
                -scheme ClaudeCodeUsageMonitor \
                -destination 'platform=macOS'
```

Die Test-Suite umfasst 36 XCTest-Cases: `UsageAPIServiceTests` (Mock-`URLProtocol`, HTTP-Statuscodes, Decoding), `KeychainPayloadParserTests` (pure JSON-Parser-Fälle), `UsageViewModelTests` (Auto-Refresh-Loop, Backoff-Sequenz, Fehlerklassifikation).

## Features

- Menübar-Label mit drei Werten und farbcodiertem Status-Dot (`<80%` grün, `80–94%` orange, `≥95%` rot)
- Popover mit Progress-Bars, Reset-Countdown pro Limit, manuellem Refresh
- Auto-Refresh alle 60 Sekunden mit Exponential-Backoff bei `429`/`5xx` (30s → 60s → 120s → 240s → 300s, geclampt)
- Stop bei `401`/`403` mit klarer Fehlermeldung statt unendlichem Retry
- Last-Good-Anzeige + Offline-Badge wenn Netzwerk weg ist
- Disclosure-Group für technische Details bei Decoding- oder Keychain-Fehlern
- Einstellungen: „Bei Login starten" (`SMAppService.mainApp`) und „Opus-Wochenlimit anzeigen"
- Folgt Light/Dark-Mode der Systemeinstellung
- Keine externen Dependencies, keine Telemetrie, kein Netzwerkverkehr außer dem `api.anthropic.com`-Endpoint

## Architektur

```
ClaudeCodeUsageMonitor/
├── ClaudeCodeUsageMonitorApp.swift   @main + MenuBarExtra
├── Models/UsageLimits.swift          Codable + ISO8601-Microseconds-Decoder
├── Services/
│   ├── APIConfig.swift               Endpoint + Header (Single source of truth)
│   ├── UsageAPIService.swift         async fetch, typed UsageAPIError
│   └── KeychainService.swift         SecItemCopyMatching + pure Payload-Parser
├── ViewModels/UsageViewModel.swift   @Observable, Auto-Refresh, Backoff, State
└── Views/
    ├── MenuBarLabel.swift            Kompaktanzeige + Status-Dot
    ├── PopoverView.swift             Detail-Popover
    ├── ProgressRow.swift             Bar + Reset-Countdown
    ├── UsageFormatting.swift         Reset-Countdown, Last-Updated, Color-Helper
    ├── ErrorCard.swift               Error-Presentation für alle Domain-Fehler
    └── SettingsView.swift            Einstellungs-Sheet
```

## Akzeptanzkriterien (PRD §8)

- [x] Startet als reine Menübar-App, kein Dock-Icon (`LSUIElement = YES`)
- [x] Drei Werte erscheinen <3s nach Start
- [x] Auto-Refresh alle 60s, nachweisbar via Last-Updated-Anzeige
- [x] Klick öffnet Popover, Klick außerhalb schließt
- [x] Refresh-Button triggert sofortigen API-Call
- [x] Reset-Zeiten als Countdown in lokaler Zeitzone
- [x] Farbschwellwerte 80%/95% für alle drei Werte
- [x] Crashfreie Fehlerbehandlung bei fehlenden/abgelaufenen Credentials
- [x] Light/Dark-Mode-konform
- [x] Quit-Button beendet die App vollständig (⌘Q)
- [x] „Bei Login starten" persistiert über Reboots (`SMAppService`)

## Lizenz

MIT — siehe [LICENSE](./LICENSE).
