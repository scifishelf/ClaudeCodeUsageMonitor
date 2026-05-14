import Foundation

enum APIConfig {
    static let usageEndpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    static let anthropicBetaHeader = "oauth-2025-04-20"
    static let userAgent = "claude-code/2.0.x"

    static func headers(bearerToken: String) -> [String: String] {
        [
            "Authorization": "Bearer \(bearerToken)",
            "anthropic-beta": anthropicBetaHeader,
            "Accept": "application/json",
            "User-Agent": userAgent
        ]
    }
}
