import Foundation

enum UsageAPIError: Error, Equatable {
    case unauthorized
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case serverError(status: Int)
    case unexpectedStatus(Int)
    case decoding(message: String)
    case network(message: String)

    static func == (lhs: UsageAPIError, rhs: UsageAPIError) -> Bool {
        switch (lhs, rhs) {
        case (.unauthorized, .unauthorized): return true
        case (.forbidden, .forbidden): return true
        case let (.rateLimited(a), .rateLimited(b)): return a == b
        case let (.serverError(a), .serverError(b)): return a == b
        case let (.unexpectedStatus(a), .unexpectedStatus(b)): return a == b
        case let (.decoding(a), .decoding(b)): return a == b
        case let (.network(a), .network(b)): return a == b
        default: return false
        }
    }
}

protocol UsageAPIServicing: Sendable {
    func fetchUsageLimits(token: String) async throws -> UsageLimits
}

struct UsageAPIService: UsageAPIServicing {
    let session: URLSession
    let decoder: JSONDecoder

    init(session: URLSession = .shared, decoder: JSONDecoder = UsageLimitsDecoder.make()) {
        self.session = session
        self.decoder = decoder
    }

    func fetchUsageLimits(token: String) async throws -> UsageLimits {
        var request = URLRequest(url: APIConfig.usageEndpoint)
        request.httpMethod = "GET"
        for (key, value) in APIConfig.headers(bearerToken: token) {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw UsageAPIError.network(message: error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw UsageAPIError.network(message: "Non-HTTP response")
        }

        switch http.statusCode {
        case 200:
            do {
                return try decoder.decode(UsageLimits.self, from: data)
            } catch {
                throw UsageAPIError.decoding(message: String(describing: error))
            }
        case 401:
            throw UsageAPIError.unauthorized
        case 403:
            throw UsageAPIError.forbidden
        case 429:
            throw UsageAPIError.rateLimited(retryAfter: parseRetryAfter(http))
        case 500...599:
            throw UsageAPIError.serverError(status: http.statusCode)
        default:
            throw UsageAPIError.unexpectedStatus(http.statusCode)
        }
    }

    private func parseRetryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        if let seconds = TimeInterval(raw.trimmingCharacters(in: .whitespaces)) {
            return seconds
        }
        return nil
    }
}
