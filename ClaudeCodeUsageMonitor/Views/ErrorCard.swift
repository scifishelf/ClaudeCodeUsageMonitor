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
                title: "No Claude Code login found",
                body: "Please launch Claude Code in the terminal and sign in — usage data will appear automatically.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .keychainAccessDenied:
            return .init(
                symbolName: "lock.shield",
                symbolColor: .orange,
                title: "Keychain access denied",
                body: "macOS blocked access to the \"Claude Code-credentials\" keychain entry. You can grant permanent access in Keychain Access.",
                technicalDetail: nil,
                primaryAction: .init(title: "Open Keychain Access", target: .openKeychainAccess),
                allowRetry: true
            )
        case .keychainMalformed(let detail):
            return .init(
                symbolName: "exclamationmark.octagon",
                symbolColor: .red,
                title: "Keychain entry unreadable",
                body: "The keychain entry could not be parsed. The format used by Claude Code may have changed.",
                technicalDetail: detail,
                primaryAction: nil,
                allowRetry: true
            )
        case .keychainOSStatus(let status):
            return .init(
                symbolName: "exclamationmark.octagon",
                symbolColor: .red,
                title: "Keychain error",
                body: "An unexpected error occurred while accessing the keychain.",
                technicalDetail: "OSStatus \(status)",
                primaryAction: nil,
                allowRetry: true
            )
        case .unauthorized:
            return .init(
                symbolName: "person.crop.circle.badge.exclamationmark",
                symbolColor: .orange,
                title: "Login expired",
                body: "The OAuth token will be refreshed automatically the next time Claude Code starts. Please launch Claude Code in the terminal, then tap \"Retry\".",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .forbidden:
            return .init(
                symbolName: "hand.raised",
                symbolColor: .red,
                title: "Access denied (403)",
                body: "The endpoint denied access. Your account may not be authorized for the usage API.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: false
            )
        case .rateLimited(let retryAfter):
            let secs = retryAfter.map { "Next retry in ~\(Int($0))s." } ?? "Backing off."
            return .init(
                symbolName: "hourglass",
                symbolColor: .orange,
                title: "API rate limit active",
                body: "Anthropic has temporarily throttled requests. \(secs)",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .server(let status):
            return .init(
                symbolName: "exclamationmark.icloud",
                symbolColor: .orange,
                title: "Server error (\(status))",
                body: "The Anthropic server is currently unstable. Retrying automatically.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .unexpectedStatus(let status):
            return .init(
                symbolName: "questionmark.diamond",
                symbolColor: .orange,
                title: "Unexpected response (HTTP \(status))",
                body: "The endpoint returned an unknown status code.",
                technicalDetail: nil,
                primaryAction: nil,
                allowRetry: true
            )
        case .decoding(let message):
            return .init(
                symbolName: "doc.badge.gearshape",
                symbolColor: .orange,
                title: "Response could not be read",
                body: "The endpoint's response schema appears to have changed.",
                technicalDetail: message,
                primaryAction: nil,
                allowRetry: true
            )
        case .network(let message):
            return .init(
                symbolName: "wifi.exclamationmark",
                symbolColor: .orange,
                title: "No connection",
                body: "The endpoint is unreachable. The display will update automatically once connectivity is restored.",
                technicalDetail: message,
                primaryAction: nil,
                allowRetry: true
            )
        }
    }
}

/// Volle Fehlerkarte für den "kein last-good vorhanden"-Fall (Erst-Start / harter Reset).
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
                DisclosureGroup("Technical Details") {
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
                    Text(secs > 0 ? "Next retry in \(secs)s" : "Retrying now…")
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
                    Button("Retry", action: onRetry)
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

/// Kompakter Banner für den "last-good vorhanden + neuer Fehler"-Fall. Sitzt unterhalb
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
                    Text(secs > 0 ? "Retry in \(secs)s" : "Retrying…")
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

/// Indikator für "Werte sind veraltet (offline)" — sitzt im Footer neben der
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
