import Foundation

struct AccountUser: Decodable {
    let id: String
    let email: String
    let plan: String
}

struct QuotaSnapshot: Decodable {
    let used: Int
    let limit: Int
    let remaining: Int
    /// Only the quota of an account has a window. That of a guest never resets.
    let windowDays: Int?
    let resetAt: String?

    /// When a used up quota is full again.
    var resetDate: Date? {
        guard let resetAt else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: resetAt) ?? ISO8601DateFormatter().date(from: resetAt)
    }

    /// Nothing is left, but the server may have filled the quota since.
    var isOutdated: Bool { remaining <= 0 && (resetDate ?? .distantFuture) <= Date() }

    /// The map that goes over the method channel.
    var arguments: [String: Any] {
        [
            "used": used, "limit": limit, "remaining": remaining,
            "windowDays": windowDays as Any? ?? NSNull(),
            "resetAt": resetAt as Any? ?? NSNull()
        ]
    }
}

struct DesktopExchangeResponse: Decodable {
    let token: String
    let user: AccountUser
    let quota: QuotaSnapshot
}

struct AccountStatusResponse: Decodable {
    let user: AccountUser
    let quota: QuotaSnapshot
}

enum HostedError: String, Error {
    case unauthorized, unavailable, keychain, deletion, unconfirmed, cancelled
    /// The server does not serve guests now.
    case guest
}

/// The server has opened a session that this Mac cannot use.
struct UnreadableSession: Error {}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

struct HostedReply: Decodable {
    struct Meta: Decodable {
        let quota: QuotaSnapshot?
    }

    struct Failure: Decodable {
        let code: String
    }

    let meta: Meta?
    let variants: CorrectionVariantsJSON?
    let token: String?
    let quota: QuotaSnapshot?
    let error: Failure?

    /// Whether guests cannot use MISN now. A server that knows no guests has no
    /// such path at all.
    static func refusesGuests(_ status: Int, _ reply: HostedReply?) -> Bool {
        status == 404 || status == 503 && reply?.error?.code == "guest_unavailable"
    }
}

final class HostedClient {
    #if DEBUG
    private static let host = "misn-staging.maximtop.dev"
    #else
    private static let host = "misn.maximtop.dev"
    #endif

    let baseURL: URL
    private let session: URLSession

    init(protocolClasses: [AnyClass]? = nil) {
        guard let url = URL(string: "https://" + Self.host) else {
            preconditionFailure("Invalid environment")
        }
        baseURL = url
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        if let protocolClasses { config.protocolClasses = protocolClasses }
        session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    private func request(_ path: String, token: String? = nil, body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        if let token {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        return request
    }

    /// The status is 0 when no answer came.
    private func load(_ request: URLRequest) async -> (status: Int, body: Data) {
        guard let (body, response) = try? await session.data(for: request),
              let response = response as? HTTPURLResponse else { return (0, Data()) }
        return (response.statusCode, body)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (status, body) = await load(request)
        if status == 401 { throw HostedError.unauthorized }
        guard (200..<300).contains(status) else { throw HostedError.unavailable }
        return body
    }

    /// Opens a trial. The status is 0 when no answer came.
    func issueGuest() async -> (Int, HostedReply?) {
        var post = request("v1/guest")
        post.httpMethod = "POST"
        let (status, body) = await load(post)
        return (status, try? JSONDecoder().decode(HostedReply.self, from: body))
    }

    /// The balance of a trial.
    func guest(token: String) async throws -> QuotaSnapshot {
        let (status, body) = await load(request("v1/guest", token: token))
        let reply = try? JSONDecoder().decode(HostedReply.self, from: body)
        if status == 401 { throw HostedError.unauthorized }
        if HostedReply.refusesGuests(status, reply) { throw HostedError.guest }
        guard status == 200, let quota = reply?.quota else { throw HostedError.unavailable }
        return quota
    }

    /// - Parameter guest: The token of the trial that ends with this sign-in.
    /// - Throws: `UnreadableSession` when the server has signed the user in, but
    ///   its answer cannot be read.
    func exchange(ott: String, guest: String? = nil) async throws -> DesktopExchangeResponse {
        let body = try JSONEncoder().encode(["ott": ott])
        var post = request("v1/auth/desktop/exchange", token: guest, body: body)
        post.httpMethod = "POST"
        let data = try await send(post)
        guard let result = try? JSONDecoder().decode(DesktopExchangeResponse.self, from: data),
              !result.token.isEmpty else { throw UnreadableSession() }
        return result
    }

    func me(token: String) async throws -> AccountStatusResponse {
        let data = try await send(request("v1/me", token: token))
        guard let result = try? JSONDecoder().decode(AccountStatusResponse.self, from: data) else {
            throw HostedError.unavailable
        }
        return result
    }

    func rewrite(
        text: String, token: String, task: RewriteTask,
        completion: @escaping (Int, HostedReply?) -> Void
    ) {
        let payload = ["text": text, "targetProfile": "americanEnglish"]
        guard let data = try? JSONEncoder().encode(payload) else {
            completion(400, nil)
            return
        }
        var post = request("v1/rewrite", token: token, body: data)
        post.httpMethod = "POST"
        task.send(session.dataTask(with: post) { data, response, error in
            guard error == nil, let response = response as? HTTPURLResponse else {
                completion(0, nil)
                return
            }
            let reply = data.flatMap { try? JSONDecoder().decode(HostedReply.self, from: $0) }
            completion(response.statusCode, reply)
        })
    }

    func logout(token: String) async throws {
        var post = request("v1/auth/logout", token: token)
        post.httpMethod = "POST"
        _ = try await send(post)
    }
}
