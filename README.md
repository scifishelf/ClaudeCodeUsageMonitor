# Claude Code Usage Monitor

A lightweight, native macOS menu bar app that displays your Claude Code usage limits in real time.

```
●  6% · 35%
```

Three metrics at a glance — **5-hour session**, **7-day all-models**, and **7-day Opus** — color-coded and auto-refreshing every 60 seconds.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)
![No Dependencies](https://img.shields.io/badge/Dependencies-None-brightgreen)

---

## Installation

### Option A: Download (Recommended)

1. Go to [**Releases**](https://github.com/scifishelf/ClaudeCodeUsageMonitor/releases)
2. Download the latest `ClaudeCodeUsageMonitor.zip`
3. Unzip and drag `ClaudeCodeUsageMonitor.app` to your **Applications** folder

#### Opening the app for the first time

This app is open-source and ad-hoc signed. It is **not notarized** by Apple (notarization requires a paid Apple Developer Program membership). Because of this, macOS Gatekeeper will block the app on first launch with a message like *"ClaudeCodeUsageMonitor.app cannot be opened because it is from an unidentified developer."*

This is normal and expected for open-source macOS apps distributed outside the App Store. You have two ways to open it:

**Option 1 — Right-click (recommended):**

1. **Right-click** (or Control-click) on `ClaudeCodeUsageMonitor.app` in Finder
2. Select **"Open"** from the context menu
3. In the dialog that appears, click **"Open"**

This only needs to be done once. After that, the app opens normally like any other app.

**Option 2 — Terminal:**

```bash
xattr -cr /Applications/ClaudeCodeUsageMonitor.app
open /Applications/ClaudeCodeUsageMonitor.app
```

The `xattr -cr` command removes the quarantine flag that macOS places on downloaded files. This is a [standard macOS mechanism documented by Apple](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

#### Keychain access

No keychain prompt is needed. The app reads the OAuth token through `/usr/bin/security`, the same tool Claude Code uses to store it, so the existing keychain permission applies.

### Option B: Build from Source

```bash
git clone https://github.com/scifishelf/ClaudeCodeUsageMonitor.git
cd ClaudeCodeUsageMonitor
xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj \
           -scheme ClaudeCodeUsageMonitor \
           -configuration Release \
           build
```

The built app will be in `~/Library/Developer/Xcode/DerivedData/.../Build/Products/Release/`.

Alternatively, open `ClaudeCodeUsageMonitor.xcodeproj` in Xcode and press **Cmd+R**.

### Prerequisites

- **macOS 14 (Sonoma)** or later
- **Claude Code** installed and signed in at least once (so OAuth credentials exist in the keychain)
- **Xcode 15+** (only if building from source)

---

## Features

| Feature | Details |
|---|---|
| **Menu bar label** | Color-coded status dot with percentage values (`<80%` green, `80–94%` orange, `>=95%` red) |
| **Detail popover** | Progress bars, reset countdown with local clock time, manual refresh |
| **Fable share** | The weekly bar shows the Fable share as its own segment, with a marker at the Fable cap. The Fable limit also drives the menu bar status dot |
| **Multiple accounts** | Detects every Claude Code login automatically (`~/.claude` plus each `~/.claude-*` directory used via `CLAUDE_CONFIG_DIR`) and shows them side by side, e.g. `DEV 6% · 35%   SOL 12% · 41%` |
| **Codex limits** | If Codex is installed, its 5-hour and weekly limits (whichever your plan has) appear as their own section and as `CX 3%` in the menu bar. Read from the local Codex session logs (`~/.codex/sessions`, or `$CODEX_HOME`), so no token and no network call. The values are as current as your last Codex turn. The menu bar segment can be hidden in Settings |
| **Auto-refresh** | Every 60 seconds with exponential backoff on errors (30s → 60s → 120s → 240s → 300s cap) |
| **Smart error handling** | Stops retrying on 401/403, backs off on 429/5xx, shows offline badge on network loss |
| **Last-good fallback** | Keeps showing the last successful data while displaying an error banner |
| **Launch at Login** | Toggle in Settings, powered by `SMAppService` |
| **Opus toggle** | Show or hide the Opus weekly limit |
| **Dock icon (optional)** | "Show in Dock" in Settings adds a Dock icon, a click on it opens the usage view in a window |
| **Light & Dark mode** | Follows system appearance |
| **Zero dependencies** | Built entirely with Apple frameworks — no CocoaPods, no SPM packages |
| **No telemetry** | No analytics, no tracking, no data leaves your machine except the single API call |

---

## How It Works

The app reads the OAuth token that **Claude Code** stores in the macOS Keychain (service `Claude Code-credentials`, or `Claude Code-credentials-<hash>` for each `CLAUDE_CONFIG_DIR`) and queries an undocumented Anthropic API endpoint for usage data. There is no separate login flow — if Claude Code is signed in, the app works automatically.

```
┌─────────────┐     SecItemCopyMatching     ┌───────────────────────┐
│  macOS       │ ◄────────────────────────── │  Claude Code Usage    │
│  Keychain    │                             │  Monitor              │
└─────────────┘                              └───────────┬───────────┘
                                                         │
                                                 GET (Bearer token)
                                                         │
                                                         ▼
                                             ┌───────────────────────┐
                                             │  api.anthropic.com    │
                                             │  /api/oauth/usage     │
                                             └───────────────────────┘
```

---

## Architecture

```
ClaudeCodeUsageMonitor/
├── ClaudeCodeUsageMonitorApp.swift     @main, MenuBarExtra
├── AppDelegate.swift                   Optional Dock icon and window
├── Models/
│   ├── UsageLimits.swift               Codable structs, ISO 8601 microsecond parser
│   └── CodexUsage.swift                Codex limits model and session-log parser
├── Services/
│   ├── APIConfig.swift                 Endpoint URL & headers
│   ├── UsageAPIService.swift           Async fetch, typed error handling
│   ├── KeychainService.swift           /usr/bin/security, payload parser
│   └── CodexUsageReader.swift          Finds the latest limits in the Codex session logs
├── ViewModels/
│   ├── AccountsStore.swift             All Claude accounts plus Codex
│   ├── UsageViewModel.swift            @Observable, auto-refresh loop, backoff logic
│   └── CodexMonitor.swift              60s refresh of the Codex limits
└── Views/
    ├── MenuBarLabel.swift              Compact label with status dot
    ├── PopoverView.swift               Detail popover with rows and footer
    ├── ProgressRow.swift               Progress bar with reset countdown
    ├── ErrorCard.swift                 Full/banner error presentation
    ├── SettingsView.swift              Launch at Login, Opus, Codex, Dock toggles
    ├── DonateView.swift                Support page
    └── UsageFormatting.swift           Time formatting helpers
```

---

## Tests

```bash
xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj \
                -scheme ClaudeCodeUsageMonitor \
                -destination 'platform=macOS'
```

63 test cases covering API responses, keychain parsing, decoding edge cases, backoff sequences, and error classification.

---

## Disclaimer

This app is **unofficial** and not affiliated with Anthropic. It reads data from an **undocumented** internal API endpoint (`/api/oauth/usage`) that is not part of the public Anthropic API. This endpoint may change or be removed at any time without notice.

The app does not store any data, send telemetry, or make network requests to any service other than `api.anthropic.com`. It exclusively uses OAuth credentials that Claude Code has already stored in the macOS Keychain.

---

## Support

If you find this app useful, you can support its development:

[Donate via PayPal](https://paypal.me/resopath)

All proceeds fund the continued development of this app and [scifi-and-beyond.com](https://www.scifi-and-beyond.com).

---

## License

MIT — see [LICENSE](./LICENSE).
