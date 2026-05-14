# PRD: Claude Code Usage Monitor (macOS Menübar-App)

**Version:** 1.0
**Autor:** Ansgar
**Status:** Ready for Implementation
**Zielplattform:** macOS 13+ (Ventura aufwärts)
**Stack:** SwiftUI + `MenuBarExtra`

---

## 1. Problem & Motivation

Claude Code zeigt Usage-Limits aktuell nur reaktiv an (Warnung kurz vor Limit, `/status`-Command). Während längerer Coding-Sessions — insbesondere im Sparkle-Projekt mit dem Nine-Agent-Pipeline-Workflow — fehlt eine **passive, jederzeit sichtbare** Anzeige der aktuellen Auslastung. Wer in Flow ist, will nicht in den Terminal tabben und einen Befehl tippen, um zu sehen, wie weit das 5h-Window noch trägt.

Ziel: Eine minimal-invasive macOS-Menübar-App, die die Werte aus dem (inoffiziellen) Claude-Code-OAuth-Usage-Endpoint anzeigt und automatisch refresht.

---

## 2. Ziele

### In Scope (MVP)
- **Menübar-Icon** mit drei Live-Werten: 5h-Session, 7d-Wochenlimit, 7d-Opus-Limit
- **Popover** beim Klick mit Progress-Bars, Reset-Zeiten, Refresh-Button
- **Auto-Refresh** alle 60 Sekunden
- **Keychain-Lesezugriff** auf `Claude Code-credentials` (kein eigener Login-Flow)
- **Farbcodierung** bei kritischen Schwellwerten (>80% gelb, >95% rot)
- **Launch-at-Login** als Option in den App-Settings

### Out of Scope (V1)
- Historische Verlaufsgraphen
- Notifications/Alerts (lassen sich später ergänzen)
- Windows/Linux-Support
- Konfigurierbare Refresh-Intervalle
- Eigene Authentifizierung — die App nutzt ausschließlich vorhandene Claude-Code-Credentials
- Manuelle API-Key-Konfiguration

---

## 3. Technische Architektur

### 3.1 Datenquelle

**Endpoint** (undokumentiert, von Claude Code intern genutzt):
```
GET https://api.anthropic.com/api/oauth/usage
```

**Required Headers:**
```
Authorization: Bearer <oauth_token>
anthropic-beta: oauth-2025-04-20
Accept: application/json
User-Agent: claude-code/2.0.x
```

**Response-Schema:**
```json
{
  "five_hour": {
    "utilization": 6.0,
    "resets_at": "2025-11-04T04:59:59.943648+00:00"
  },
  "seven_day": {
    "utilization": 35.0,
    "resets_at": "2025-11-06T03:59:59.943679+00:00"
  },
  "seven_day_opus": {
    "utilization": 0.0,
    "resets_at": null
  }
}
```

### 3.2 Credential-Quelle

Claude Code speichert OAuth-Credentials im macOS-Keychain unter:
- **Service:** `Claude Code-credentials`
- **Format:** JSON mit Struktur `{ "claudeAiOauth": { "accessToken": "sk-ant-oat01-...", "refreshToken": "...", "expiresAt": ... } }`

**Zugriff via `Security.framework`** (`SecItemCopyMatching`), **nicht** via Shell-Out auf `security`. Beim ersten Zugriff erscheint ein macOS-Dialog "App XY möchte auf Claude Code-credentials im Schlüsselbund zugreifen" — User bestätigt einmalig mit "Immer erlauben".

### 3.3 Module / Code-Struktur

```
ClaudeCodeUsageMonitor/
├── ClaudeCodeUsageMonitorApp.swift     # @main, MenuBarExtra-Setup
├── Models/
│   └── UsageLimits.swift                # Codable structs für API-Response
├── Services/
│   ├── KeychainService.swift            # OAuth-Token aus Keychain lesen
│   └── UsageAPIService.swift            # API-Call, Decoding, Error-Handling
├── ViewModels/
│   └── UsageViewModel.swift             # @Observable, Timer, State
├── Views/
│   ├── MenuBarLabel.swift               # Kompakte Anzeige in der Menübar
│   ├── PopoverView.swift                # Detail-Popover beim Klick
│   └── ProgressRow.swift                # Wiederverwendbare Progress-Bar-Zeile
└── Resources/
    └── Assets.xcassets                  # App-Icon
```

### 3.4 Refresh-Logik

- **Initial fetch** beim App-Start
- **Periodischer fetch** alle 60 Sekunden via `Timer.publish`
- **Manueller refresh** über Button im Popover
- **Backoff bei 401/403:** Stop Auto-Refresh, Statusanzeige "Auth-Fehler — bitte Claude Code starten" (Token wird von Claude Code selbst rotiert)
- **Backoff bei 429/5xx:** Exponential backoff bis max. 5 Minuten

---

## 4. UI-Spezifikation

### 4.1 Menübar-Label

**Format (kompakt, ein Zeile):**
```
●  6% · 35% · 0%
```

- Punkt-Indikator-Farbe = höchster der drei Werte (grün <80%, gelb 80-95%, rot >95%)
- Drei Prozentwerte: 5h · 7d · Opus
- Bei `null` für Opus: weglassen → `●  6% · 35%`
- Font: SF Mono, fixed-width für stabile Breite

### 4.2 Popover (Klick auf Menübar-Icon)

Breite: ~320pt, Höhe dynamisch (~260pt).

```
┌─────────────────────────────────────┐
│ Claude Code Usage          🔄 ⚙︎    │
├─────────────────────────────────────┤
│                                     │
│ 5-Stunden-Session                   │
│ ████░░░░░░░░░░░░░░░░  6%            │
│ Reset in 4h 23min                   │
│                                     │
│ Wochenlimit (alle Modelle)          │
│ ███████░░░░░░░░░░░░░  35%           │
│ Reset in 2d 8h                      │
│                                     │
│ Wochenlimit (Opus)                  │
│ ░░░░░░░░░░░░░░░░░░░░  0%            │
│ Kein aktiver Zeitraum               │
│                                     │
├─────────────────────────────────────┤
│ Zuletzt aktualisiert: vor 12s       │
│              Quit ⌘Q                │
└─────────────────────────────────────┘
```

**Komponenten:**
- **Header:** Titel "Claude Code Usage", Refresh-Button, Settings-Button
- **Drei ProgressRows:** Label, Bar, Reset-Zeitangabe (relativ formatiert, z. B. "Reset in 4h 23min")
- **Footer:** "Zuletzt aktualisiert: vor Xs", Quit-Button
- **Error-State:** Statt der drei Bars eine Card mit Fehlertext + Retry-Button

### 4.3 Settings-Panel (Sheet)

Minimal:
- ☐ Bei Login starten (via `SMAppService.mainApp`)
- ☐ Opus-Wochenlimit anzeigen (Default: an)
- Info-Text: "Diese App liest Usage-Daten aus dem inoffiziellen Claude-Code-API-Endpoint. Der Endpoint ist nicht dokumentiert und kann sich jederzeit ändern."
- Version + GitHub-Link

### 4.4 Farbschema

- **Hintergrund:** System (folgt Light/Dark Mode)
- **Progress-Bar-Farben:**
  - 0–79%: System Green
  - 80–94%: System Orange
  - 95–100%: System Red
- **Text:** Primary/Secondary System Colors

---

## 5. Edge Cases & Error Handling

| Szenario | Verhalten |
|---|---|
| Keychain-Eintrag fehlt (Claude Code nie installiert) | Popover zeigt: "Claude Code-Credentials nicht gefunden. Bitte Claude Code starten und einloggen." |
| Keychain-Zugriff vom User verweigert | Popover zeigt: "Keychain-Zugriff verweigert. Schlüsselbundverwaltung öffnen?" + Button |
| 401 Unauthorized (Token expired) | Stop Auto-Refresh, Hinweis: "Token abgelaufen. Bitte Claude Code im Terminal starten." (Claude Code rotiert den Token bei Start.) |
| 429 Rate Limit | Backoff, Hinweis: "API-Rate-Limit. Nächster Versuch in Xs" |
| Network offline | Cache letzten Wert, Indikator "offline" am Footer |
| `seven_day_opus.resets_at` ist `null` | "Kein aktiver Zeitraum" anzeigen |
| Endpoint-Schema ändert sich (Anthropic Breaking Change) | Decoding-Error sauber anzeigen, kein Crash |
| User hat Claude Code mit `ANTHROPIC_API_KEY` statt OAuth → keine OAuth-Credentials im Keychain | Selbe Fehlermeldung wie "Keychain-Eintrag fehlt" |

---

## 6. Nicht-funktionale Anforderungen

- **Performance:** App-Footprint <30 MB RAM idle, CPU <1% (Timer-driven)
- **Privacy:** Keine Telemetrie, keine externen Dependencies außer Apple-Frameworks
- **Distribution:** Lokaler Build, signed mit Developer-ID oder ad-hoc. **Keine** App-Store-Distribution (Sandbox erlaubt keinen Keychain-Zugriff auf fremde Items).
- **Hardened Runtime:** Aus (oder mit Keychain-Entitlement) — App muss auf Claude-Code-Keychain-Items zugreifen können

---

## 7. Build & Run

```bash
# Voraussetzungen
- Xcode 15+
- macOS 13+ Target
- Apple Silicon oder Intel

# Build
xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj \
           -scheme ClaudeCodeUsageMonitor \
           -configuration Release \
           build

# App liegt unter
~/Library/Developer/Xcode/DerivedData/.../ClaudeCodeUsageMonitor.app
```

---

## 8. Akzeptanzkriterien

- [ ] App startet als reine Menübar-App (kein Dock-Icon, kein Hauptfenster)
- [ ] Menübar zeigt nach max. 3s nach Start die drei aktuellen Werte
- [ ] Werte aktualisieren sich automatisch alle 60s (nachweisbar via Last-Updated-Anzeige)
- [ ] Klick öffnet Popover, Klick außerhalb schließt es
- [ ] Refresh-Button im Popover triggert sofortigen API-Call
- [ ] Reset-Zeiten werden korrekt in lokaler Zeitzone als Countdown angezeigt
- [ ] Farbschwellwerte (80%/95%) funktionieren für alle drei Werte
- [ ] App reagiert sauber auf fehlende/abgelaufene Credentials (keine Crashes)
- [ ] App folgt Light/Dark Mode der Systemeinstellung
- [ ] Quit-Button beendet die App vollständig
- [ ] "Launch at Login" persistiert über Reboots

---

## 9. Risiken & Mitigationen

| Risiko | Wahrscheinlichkeit | Impact | Mitigation |
|---|---|---|---|
| Anthropic ändert/entfernt OAuth-Usage-Endpoint | Mittel | Hoch | Endpoint-URL und Header in einer Config-Konstante isolieren, damit ein Update einen Einzeiler-Fix ist |
| Token-Rotation bricht Caching | Niedrig | Mittel | Keychain bei jedem Request neu lesen statt cachen |
| Keychain-Format ändert sich (Claude-Code-Update) | Niedrig | Hoch | Resilientes JSON-Decoding mit `Optional`-Feldern, Fehler statt Crash |
| macOS-Permissions blockieren Keychain-Zugriff | Mittel | Mittel | Klare User-Anleitung im Error-State + Link zur Schlüsselbundverwaltung |

---

## 10. Zukünftige Erweiterungen (V2+)

- Notifications bei Schwellwerten (>80%, >95%)
- Historische Verlaufsgraphen (lokale SQLite)
- Mehrere Accounts (Switch zwischen Pro/Work)
- CLI-Companion (`ccusage status`)
- Apple Watch Complication
- Status-Bar-Klick → direkter Sprung zu Anthropic-Settings-Page

---

## 11. Hinweise für Claude Code (Implementation Notes)

- **Disclaimer im README:** Endpoint ist undokumentiert. App ist unofficial. Kein Anthropic-Affiliation-Claim.
- **Single source of truth** für Endpoint + Headers: eine einzige `APIConfig.swift`-Datei
- **`@Observable` (iOS 17/macOS 14)** für ViewModel, NICHT `@ObservedObject` (alter Stack)
- **MenuBarExtra-Style:** `.window` für Popover-Verhalten (nicht `.menu`, da Custom-Views drin sind)
- **App-Lifecycle:** `LSUIElement = YES` in Info.plist → keine Dock-Präsenz
- **Keine externen Dependencies** — nur Foundation, SwiftUI, Security, ServiceManagement
- **Tests:** Mindestens Unit-Tests für `UsageAPIService` (mit Mock-URLProtocol) und `KeychainService` (sofern testbar). UI-Tests optional.

---

**Implementierungs-Reihenfolge (empfohlen):**
1. Skeleton: Xcode-Projekt, MenuBarExtra mit statischem Dummy-Label
2. Models + APIService mit hardcoded Token (Test)
3. KeychainService anbinden
4. ViewModel + Timer
5. Popover-UI ausarbeiten
6. Error-States polieren
7. Settings-Sheet + Launch-at-Login
8. README + Build-Anleitung
