import SwiftUI
import AppKit

/// Mapping aus `UsageErrorKind` auf die in PRD §5 beschriebenen User-Facing-Cases.
/// Reine Daten — keine View-Referenzen, damit die Logik separat testbar bleibt.
struct UsageErrorPresentation {
    enum ActionTarget {
        case openKeychainAccess
        case retry
    }

    struct Action {
        let title: String
        let target: ActionTarget
    }

    let symbolName: String
    let symbolColor: Color
    let title: String
    let body: String
    /// Technisches Detail (z. B. Decoding-Message). Wird in einer DisclosureGroup versteckt,
    /// damit der primäre Text knapp bleibt.
    let technicalDetail: String?
    let primaryAction: Action?
    let allowRetry: Bool

    static func make(for kind: UsageErrorKind) -> UsageErrorPresentation {
        switch kind {
        case .keychainNotFound:
            return .init(
                symbolName: "key.slash",
                symbolColor: .orange,
                title: "Keine Claude-Code-Anmeldung gefunden",
                body: "Bitte Claude Code im Terminal starten und einloggen — danach erscheinen die Werte automatisch.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .keychainAccessDenied:
            return .init(
                symbolName: "lock.shield",
                symbolColor: .orange,
                title: "Keychain-Zugriff verweigert",
                body: "macOS hat den Zugriff auf den Keychain-Eintrag „Claude Code-credentials“ blockiert. In der Schlüsselbundverwaltung kann der Zugriff dauerhaft erlaubt werden.",
                technicalDetail: nil,
                primaryAction: .init(title: "Schlüsselbundverwaltung öffnen", target: .openKeychainAccess),
                allowRetry: true
            )
        case .keychainMalformed(let detail):
            return .init(
                symbolName: "exclamationmark.octagon",
                symbolColor: .red,
                title: "Keychain-Eintrag unlesbar",
                body: "Der Keychain-Eintrag konnte nicht geparst werden. Vermutlich hat sich das Format von Claude Code geändert.",
                technicalDetail: detail,
                primaryAction: nil,
                allowRetry: true
            )
        case .keychainOSStatus(let status):
            return .init(
                symbolName: "exclamationmark.octagon",
                symbolColor: .red,
                title: "Keychain-Fehler",
                body: "Der Zugriff auf den Schlüsselbund ist unerwartet fehlgeschlagen.",
                technicalDetail: "OSStatus \(status)",
                primaryAction: nil,
                allowRetry: true
            )
        case .unauthorized:
            return .init(
                symbolName: "person.crop.circle.badge.exclamationmark",
                symbolColor: .orange,
                title: "Anmeldung abgelaufen",
                body: "Der OAuth-Token wird von Claude Code beim nächsten Start automatisch aktualisiert. Bitte Claude Code im Terminal starten — danach „Erneut versuchen“.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .forbidden:
            return .init(
                symbolName: "hand.raised",
                symbolColor: .red,
                title: "Zugriff verweigert (403)",
                body: "Der Endpoint verweigert den Zugriff. Möglicherweise ist dein Konto nicht für die Usage-API freigeschaltet.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: false
            )
        case .rateLimited(let retryAfter):
            let secs = retryAfter.map { "Nächster Versuch in ca. \(Int($0))s." } ?? "Der Backoff läuft."
            return .init(
                symbolName: "hourglass",
                symbolColor: .orange,
                title: "API-Rate-Limit aktiv",
                body: "Anthropic hat die Anfragen vorübergehend gedrosselt. \(secs)",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .server(let status):
            return .init(
                symbolName: "exclamationmark.icloud",
                symbolColor: .orange,
                title: "Server-Fehler (\(status))",
                body: "Der Anthropic-Server antwortet gerade nicht stabil. Ein neuer Versuch erfolgt automatisch.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .unexpectedStatus(let status):
            return .init(
                symbolName: "questionmark.diamond",
                symbolColor: .orange,
                title: "Unerwartete Antwort (HTTP \(status))",
                body: "Der Endpoint hat einen unbekannten Status zurückgegeben.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .decoding(let message):
            return .init(
                symbolName: "doc.badge.gearshape",
                symbolColor: .orange,
                title: "Antwort konnte nicht gelesen werden",
                body: "Das Antwort-Schema des Endpoints scheint sich geändert zu haben.",
                technicalDetail: message,
                primaryAction: nil,
                allowRetry: true
            )
        case .network(let message):
            return .init(
                symbolName: "wifi.exclamationmark",
                symbolColor: .orange,
                title: "Keine Verbindung",
                body: "Der Endpoint ist nicht erreichbar. Sobald die Verbindung wieder steht, aktualisiert sich die Anzeige automatisch.",
                technicalDetail: message,
                primaryAction: nil,
                allowRetry: true
            )
        }
    }
}

/// Volle Fehlerkarte für den „kein last-good vorhanden"-Fall (Erst-Start / harter Reset).
struct ErrorCard: View {
    let kind: UsageErrorKind
    let nextRetryAt: Date?
    let onRetry: () -> Void

    var body: some View {
        let p = UsageErrorPresentation.make(for: kind)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: p.symbolName)
                    .foregroundStyle(p.symbolColor)
                    .imageScale(.large)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.title)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(p.body)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let detail = p.technicalDetail {
                DisclosureGroup("Technische Details") {
                    Text(detail)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .font(.caption)
            }

            if let nextRetryAt {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let secs = max(0, Int(nextRetryAt.timeIntervalSince(ctx.date).rounded()))
                    Text(secs > 0 ? "Nächster Versuch in \(secs)s" : "Nächster Versuch jetzt …")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                if let action = p.primaryAction {
                    Button(action.title) { runAction(action.target) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                if p.allowRetry {
                    Button("Erneut versuchen", action: onRetry)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    private func runAction(_ target: UsageErrorPresentation.ActionTarget) {
        switch target {
        case .openKeychainAccess:
            let url = URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app")
            NSWorkspace.shared.open(url)
        case .retry:
            onRetry()
        }
    }
}

/// Kompakter Banner für den „last-good vorhanden + neuer Fehler"-Fall. Sitzt unterhalb
/// der Rows und zeigt den Fehlertitel + Backoff-Countdown in einer Zeile.
struct ErrorBanner: View {
    let kind: UsageErrorKind
    let nextRetryAt: Date?

    var body: some View {
        let p = UsageErrorPresentation.make(for: kind)
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: p.symbolName)
                .foregroundStyle(p.symbolColor)
                .imageScale(.small)
            Text(p.title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let nextRetryAt {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let secs = max(0, Int(nextRetryAt.timeIntervalSince(ctx.date).rounded()))
                    Text(secs > 0 ? "Retry in \(secs)s" : "Retry läuft …")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.4))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(p.symbolColor.opacity(0.35), lineWidth: 0.5)
        )
    }
}

/// Indikator für „Werte sind veraltet (offline)" — sitzt im Footer neben der
/// Last-Updated-Zeit, wenn `limits != nil` aber state == .error mit Netz-Bezug.
struct OfflineBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "wifi.slash")
                .imageScale(.small)
            Text("offline")
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.orange.opacity(0.4), lineWidth: 0.5)
        )
    }
}

#Preview("Card – Keychain not found") {
    ErrorCard(kind: .keychainNotFound, nextRetryAt: nil) {}
        .frame(width: 320)
        .padding()
}

#Preview("Card – Access denied") {
    ErrorCard(kind: .keychainAccessDenied, nextRetryAt: Date().addingTimeInterval(30)) {}
        .frame(width: 320)
        .padding()
}

#Preview("Card – Decoding") {
    ErrorCard(
        kind: .decoding("keyNotFound(CodingKeys(stringValue: \"five_hour\", intValue: nil), …)"),
        nextRetryAt: Date().addingTimeInterval(45)
    ) {}
    .frame(width: 320)
    .padding()
}

#Preview("Banner – Rate limited") {
    ErrorBanner(kind: .rateLimited(retryAfter: 90), nextRetryAt: Date().addingTimeInterval(90))
        .frame(width: 320)
        .padding()
}

#Preview("OfflineBadge") {
    OfflineBadge().padding()
}
