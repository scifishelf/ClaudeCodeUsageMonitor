# Handoff: ccusage-monitor — Phase 3 → 4

**Phase:** 3 (KeychainService + Payload-Parser-Tests)
**Datum:** 2026-05-14
**Commit:** 6858614 (Phase-3-Inhalte; nachgereichter SHA-Eintrag in Folge-Commit)

## Diff-Zusammenfassung
- `Services/KeychainService.swift` neu — drei Bausteine:
  1. `ClaudeAiOAuthPayload` (`Decodable, Equatable`) mit `accessToken: String`, `refreshToken: String?`, `expiresAt: Int?` — Optionals laut PRD §9 (Resilienz gegen Format-Drift).
  2. `KeychainError` (`Equatable`) mit `notFound / accessDenied / malformedPayload(message:) / unexpectedStatus(OSStatus)`.
  3. `KeychainPayloadParser.parse(_ data: Data) -> ClaudeAiOAuthPayload` als reine, vom Keychain unabhängige Funktion — entpackt das Envelope `{ "claudeAiOauth": { ... } }`.
  4. `struct KeychainService` mit `readPayload()` / `readAccessToken()` — `SecItemCopyMatching` mit `kSecClassGenericPassword` + `kSecAttrService = "Claude Code-credentials"` + `kSecReturnData = true` + `kSecMatchLimit = kSecMatchLimitOne`; **kein Cache**, jeder Aufruf liest frisch (PRD §9, Token-Rotation).
  5. OSStatus-Mapping: `errSecSuccess` → Data → Parser; `errSecItemNotFound` → `.notFound`; `errSecAuthFailed | errSecInteractionNotAllowed | errSecUserCanceled | errSecMissingEntitlement` → `.accessDenied`; sonst `.unexpectedStatus(status)`.
- `ClaudeCodeUsageMonitorTests/KeychainPayloadParserTests.swift` neu — 9 XCTest-Cases:
  - Happy-Path (alle Felder) + Minimal (nur `accessToken`) + ignoriert Unknown-Fields (`scope`, `subscriptionType`, `otherKey`)
  - `malformedPayload` bei: fehlendem Envelope-Key, fehlendem `accessToken`, `accessToken: null`, malformed JSON, leeren Data, `accessToken` als Zahl
  - `KeychainError`-Equatable-Sanity (alle Cases unterscheidbar)
- `xcodegen generate` ausgeführt → beide neuen Files in `project.pbxproj` registriert (`KeychainService.swift` 4 Einträge, `KeychainPayloadParserTests.swift` 4 Einträge — `PBXFileReference` + `PBXBuildFile` + Sources-Build-Phase + Group); zweiter `xcodegen`-Run = byte-identische `project.pbxproj` (Idempotenz bestätigt).

## Berührte Files
- `ClaudeCodeUsageMonitor/Services/KeychainService.swift` — neu, Keychain-Layer + Payload-Parser + typed Errors
- `ClaudeCodeUsageMonitorTests/KeychainPayloadParserTests.swift` — neu, Parser-Tests + Error-Equatable
- `ClaudeCodeUsageMonitor.xcodeproj/project.pbxproj` — via `xcodegen` automatisch aktualisiert
- `docs/plans/ccusage-monitor.md` — Phase-3-Status auf ✅
- `docs/plans/ccusage-monitor-handoff-3.md` — dieser Handoff

## Getroffene Annahmen
- **Payload-Schema laut PRD §3.2:** Envelope-Key `claudeAiOauth` (camelCase, nicht `claude_ai_oauth`); Innenfelder `accessToken`, `refreshToken`, `expiresAt` ebenfalls camelCase → Default-`JSONDecoder` ohne `keyDecodingStrategy`. Falls die echte Payload doch snake_case verwendet, muss in Phase 4 (Live-Smoke) auf `convertFromSnakeCase` umgestellt werden.
- **`refreshToken` + `expiresAt` als Optional** — die App braucht nur `accessToken`; resilient gegen evtl. Drift im Claude-Code-Format (PRD §9, Risiko „Keychain-Format ändert sich"). `accessToken` ist non-Optional → `null` oder fehlend → `.malformedPayload`.
- **`expiresAt: Int`** — falls Claude Code Microsekunden-Timestamps als `Double` oder ISO8601-String schickt, würde der Decoder werfen. Akzeptabler Tradeoff: V1 ignoriert das Feld funktional komplett (Token-Rotation ist Claude Codes Job). Falls relevant: später auf `String` oder eigene Custom-Decoding-Logik.
- **Kein `KeychainReading`-Protokoll in Phase 3** — der Plan listet das explizit in Phase 4 (für ViewModel-Mocks). Phase 3 testet nur die *Pure*-Function (`KeychainPayloadParser.parse`); das OSStatus-Mapping bleibt ungetestet bis Live-Run.
- **`errSecMissingEntitlement` → `.accessDenied`** — defensiv: falls jemand die App in der Sandbox baut (sollte laut PRD §6 nicht passieren), bekommt der User eine sinnvolle Fehlermeldung.
- **`SecItemCopyMatching` direkt im Service, kein DI** — Test-Strategie nutzt die Pure-Function; das System-Call-Wrapping wäre boilerplate ohne Tests in Phase 3. Falls in Phase 4 nötig: `KeychainReading`-Protokoll dort einführen und einen `MockKeychain` bereitstellen.
- **`JSONDecoder` ohne Wiederverwendung** — pro Parse-Aufruf neu instanziiert. Vernachlässigbar im 60s-Refresh-Takt (PRD §6 Performance).

## Was bereits funktionierte (ohne Xcode)
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über alle 7 App-Sources (App + 2 Views + 3 Services + 1 Model) → exit 0
- `xcrun --sdk macosx swiftc -parse -target arm64-apple-macos14.0` über `KeychainPayloadParserTests.swift` (allein) → exit 0
- `xcodegen generate` ausgeführt, zweiter Run = byte-identisches `project.pbxproj`
- `grep`: `KeychainService.swift` und `KeychainPayloadParserTests.swift` jeweils mit den erwarteten 4 Einträgen in `project.pbxproj`

## Startvoraussetzungen für Phase 4
1. **Xcode 15+ installiert** (Build-Verifikation aus Phase 0/1/2/3 nachholen):
   - `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
   - `xcodebuild -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -configuration Debug -destination 'platform=macOS' build` → erwartet exit 0
   - `xcodebuild test -project ClaudeCodeUsageMonitor.xcodeproj -scheme ClaudeCodeUsageMonitor -destination 'platform=macOS'` → erwartet exit 0 mit 11 (Phase 2) + 9 (Phase 3) = **20 Tests grün**
2. **XcodeGen 2.45+** vorhanden (✓ aktuell installiert). Vor jeder Phase-4-Datei-Aktion einmal `xcodegen generate`.
3. **Live-Smoke (Phase 3 + 4 gemeinsam):** Erster App-Run im Debugger triggert macOS-Keychain-Dialog für `Claude Code-credentials`. „Immer erlauben" klicken. Falls Dialog nicht erscheint und sofort `.notFound` zurückkommt → User hat Claude Code noch nie eingeloggt; alternativ manuell prüfen via `security find-generic-password -s "Claude Code-credentials" -g` (zeigt das JSON-Payload auf stderr, ohne es ins Repo zu schreiben).
4. **Falls Phase-4-ViewModel das Token braucht:** Direkter Aufruf `try KeychainService().readAccessToken()` ist synchron + non-throwing-on-success — passt 1:1 ins `async` ViewModel-`refresh()`.
5. **Service-Protokolle (`UsageAPIServicing`, `KeychainReading`)** sind laut Plan in Phase 4 fällig. `KeychainService` ist bereits als `struct` ohne State strukturiert, dh. Extraktion eines Protokolls ist ein 5-Zeilen-Add.

## Offene Risiken
- **Xcode-Install bleibt der einzige echte Blocker (HOCH):** Build/Test-Verifikation des gesamten Phase-0–3-Stacks gegen den XCTest-Runner steht aus. `swiftc -parse` deckt Syntax + Type-Checking auf Datei-Ebene ab, aber nicht Module-Auflösung (`@testable import ClaudeCodeUsageMonitor`).
- **Live-Keychain-Schema unbestätigt (MITTEL):** Das angenommene Format `{ "claudeAiOauth": { "accessToken": ..., "refreshToken": ..., "expiresAt": Int } }` stammt aus PRD §3.2, wurde aber noch nicht gegen einen echten Eintrag verifiziert. Falls Claude Code das Format in der Zwischenzeit gedreht hat (z. B. snake_case, oder anderer Top-Level-Key), wirft der Parser `.malformedPayload` mit einer aussagekräftigen Decoding-Message — Mitigation in Phase 4: Erst-Run im Debugger zeigt das Live-Payload via Logging, Schema-Anpassung dann ein Einzeiler.
- **`SecItemCopyMatching`-Aufruf nicht direkt unit-testbar (NIEDRIG):** Das OSStatus-Mapping wird erst beim Live-Run gegen den echten Keychain validiert. Da die Status-Werte stabil dokumentiert sind und das Mapping trivial ist (`switch`), niedriges Restrisiko.
- **`expiresAt` Typ-Annahme (NIEDRIG):** Wenn der echte Wert kein Int ist, wirft der Decoder. Da das Feld in V1 nicht genutzt wird (Claude Code rotiert das Token), könnte man `expiresAt` notfalls aus dem Struct entfernen.
- **Hardened Runtime ist aus (laut `project.yml`, PRD §6) — App kann auf andere Keychain-Items zugreifen.** Beim ersten Build wird trotzdem ein Keychain-Dialog auftauchen. Wenn User „Verweigern" wählt: `.accessDenied`-Pfad greift.
