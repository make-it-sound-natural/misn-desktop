import XCTest
@testable import Make_It_Sound_Natural

/// What the server says of a guest: the trial with a token, and its balance.
let guestBody = #"{"token":"gst_secret","quota":{"kind":"guest","used":0,"limit":3,"remaining":3}}"#
let guestUnavailable = #"{"error":{"code":"guest_unavailable","message":"private"}}"#

func guestStatus(remaining: Int) -> String {
    #"{"quota":{"kind":"guest","used":\#(3 - remaining),"limit":3,"remaining":\#(remaining)}}"#
}

let guestVariantsBody = #"""
{"meta":{"quota":{"kind":"guest","limit":3,"used":1,"remaining":2}},
"variants":{"balanced":"a","casual":"b","formal":"c","concise":"d"}}
"""#

/// Answers each call by its method and path, in the given order. The status 0
/// loses the answer. A held call waits until it is released.
final class HostedServer {
    typealias Answer = (status: Int, body: String)

    private let lock = NSLock()
    private var answers: [String: [Answer]]
    private var held: [String: () -> Void] = [:]
    private var seen: [String] = []
    private let holding: Set<String>
    /// Runs before a call is answered.
    var onCall: ((String) -> Void)?

    let client = HostedClient(protocolClasses: [HostedServerProtocol.self])

    init(_ answers: [String: [Answer]], holding: Set<String> = []) {
        self.answers = answers
        self.holding = holding
        HostedServerProtocol.server = self
    }

    var calls: [String] {
        lock.lock()
        defer { lock.unlock() }
        return seen
    }

    fileprivate func take(_ call: String, _ reply: @escaping (Answer) -> Void) {
        onCall?(call)
        lock.lock()
        seen.append(call)
        guard var rest = answers[call], !rest.isEmpty else {
            lock.unlock()
            XCTFail("Unexpected \(call)")
            return reply((500, "{}"))
        }
        let answer = rest.removeFirst()
        answers[call] = rest
        let isHeld = holding.contains(call)
        if isHeld { held[call] = { reply(answer) } }
        lock.unlock()
        if !isHeld { reply(answer) }
    }

    func release(_ call: String) {
        lock.lock()
        let reply = held.removeValue(forKey: call)
        lock.unlock()
        reply?()
    }
}

private final class HostedServerProtocol: URLProtocol {
    static weak var server: HostedServer?
    private var answer: HostedServer.Answer?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let thread = Thread.current
        let call = (request.httpMethod ?? "") + " " + (request.url?.path ?? "")
        Self.server?.take(call) { [self] in
            answer = $0
            perform(#selector(respond), on: thread, with: nil, waitUntilDone: false)
        }
    }

    @objc private func respond() {
        guard let answer, let url = request.url, let response = HTTPURLResponse(
            url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil
        ), answer.status != 0 else {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
final class HostedGuestTests: XCTestCase {
    private let client = HostedClient(protocolClasses: [ScriptedURLProtocol.self])

    // MARK: - The client

    func testIssueSendsNoBodyAndNoCredentials() async throws {
        let transport = ScriptedLLMTransport(responses: [(201, guestBody)])
        defer { transport.invalidate() }

        let (code, reply) = await client.issueGuest()

        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/guest")
        XCTAssertNil(request.httpBody)
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(code, 201)
        XCTAssertEqual(reply?.token, "gst_secret")
        XCTAssertEqual(reply?.quota?.remaining, 3)
        XCTAssertNil(reply?.quota?.windowDays)
        XCTAssertNil(reply?.quota?.resetAt)
    }

    func testStatusUsesGuestBearer() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, guestStatus(remaining: 0)), (401, "{}"), (404, "{}"),
            (503, guestUnavailable), (503, #"{"error":{"code":"unavailable"}}"#)
        ])
        defer { transport.invalidate() }

        let quota = try await client.guest(token: "gst_secret")

        XCTAssertEqual(quota.remaining, 0)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/v1/guest")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"), "Bearer gst_secret"
        )
        for expected in [HostedError.unauthorized, .guest, .guest, .unavailable] {
            do {
                _ = try await client.guest(token: "gst_secret")
                XCTFail("Expected \(expected)")
            } catch {
                XCTAssertEqual(error as? HostedError, expected)
            }
        }
    }

    func testExchangeCarriesGuestTokenInHeaderOnly() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)])
        defer { transport.invalidate() }

        _ = try await client.exchange(ott: "code", guest: "gst_secret")

        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"), "Bearer gst_secret"
        )
        let body = try XCTUnwrap(request.httpBody)
        XCTAssertEqual(
            try JSONDecoder().decode([String: String].self, from: body), ["ott": "code"]
        )
    }

    // MARK: - Rewriting

    private static let issue = "POST /v1/guest"
    private static let status = "GET /v1/guest"
    private static let account = "GET /v1/me"
    private static let send = "POST /v1/rewrite"
    private static let exchange = "POST /v1/auth/desktop/exchange"

    private var store = MemorySessionStore()
    private var guestItem: String { "misn.guest." + (client.baseURL.host ?? "") }
    private var markerItem: String { "misn.trial-ended." + (client.baseURL.host ?? "") }

    /// - Parameter token: Stored by an earlier launch.
    private func guest(
        of server: HostedServer, token: String? = nil, accepts: Bool = true
    ) async throws -> HostedSession {
        store = MemorySessionStore()
        store.values[guestItem] = token
        let service = HostedSession(
            client: server.client, store: store,
            defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard
        )
        service.configureMode("misn")
        try await service.restore()
        if accepts { service.acceptNotice() }
        return service
    }

    private func run(
        _ service: HostedSession, text: String = "text", task: RewriteTask = RewriteTask()
    ) async -> Result<String, RewriteEnd> {
        await withCheckedContinuation { continuation in
            service.rewrite(text: text, task: task) { continuation.resume(returning: $0) }
        }
    }

    private func refusal(_ reason: RewriteFailureReason) -> Result<String, RewriteEnd> {
        .failure(.failed(RewriteFailure(reason: reason, message: "")))
    }

    private func remaining(_ service: HostedSession) -> Int? {
        (service.snapshot()["quota"] as? [String: Any])?["remaining"] as? Int
    }

    private func value(_ key: String, of service: HostedSession) -> String? {
        service.snapshot()[key] as? String
    }

    private func wait(until condition: @escaping () -> Bool) async {
        let isTrue = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() }, object: nil
        )
        await fulfillment(of: [isTrue], timeout: 5)
    }

    private func signedInBody(remaining: Int, resetAt: String) -> String {
        accountBody
            .replacingOccurrences(of: #""remaining":2"#, with: #""remaining":\#(remaining)"#)
            .replacingOccurrences(of: #""resetAt":null"#, with: #""resetAt":"\#(resetAt)""#)
    }

    func testFirstRewriteIssuesThenSends() async throws {
        let server = HostedServer([
            Self.issue: [(201, guestBody)], Self.send: [(200, guestVariantsBody)]
        ])
        let service = try await guest(of: server)
        let item = guestItem
        var storedBeforeText: String?
        server.onCall = { [store] in
            if $0 == Self.send { storedBeforeText = store.values[item] }
        }
        let generation = service.generation

        let result = await run(service)

        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(server.calls, [Self.issue, Self.send])
        XCTAssertEqual(storedBeforeText, "gst_secret")
        XCTAssertEqual(remaining(service), 2)
        XCTAssertEqual(service.generation, generation)
        XCTAssertEqual(service.snapshot()["trialStarted"] as? Bool, true)
    }

    func testParallelRewritesShareOneTrial() async throws {
        let server = HostedServer([
            Self.issue: [(201, guestBody)],
            Self.send: [(200, guestVariantsBody), (200, guestVariantsBody)]
        ])
        let service = try await guest(of: server)

        async let first = run(service)
        async let second = run(service)
        let results = await [first, second]

        for result in results { XCTAssertNoThrow(try result.get()) }
        XCTAssertEqual(server.calls, [Self.issue, Self.send, Self.send])
    }

    func testNothingIsIssuedWithoutNeed() async throws {
        let server = HostedServer([:])
        let service = try await guest(of: server, accepts: false)
        try await service.refresh()
        let empty = await run(service, text: "  ")
        let long = await run(service, text: String(repeating: "a", count: 3001))
        let unaccepted = await run(service)
        XCTAssertEqual(empty, refusal(.misnInput))
        XCTAssertEqual(long, refusal(.misnLength))
        XCTAssertEqual(unaccepted, refusal(.misnTerms))

        service.acceptNotice()
        store.locked = true
        try? await service.restore()
        let unread = await run(service)
        XCTAssertEqual(unread, refusal(.misnKeychain))
        XCTAssertEqual(server.calls, [])
    }

    func testKnownZeroStaysLocal() async throws {
        let server = HostedServer([
            Self.status: [(200, guestStatus(remaining: 0))],
            Self.exchange: [(200, signedInBody(remaining: 0, resetAt: "2099-02-01T15:30:00.000Z"))]
        ])
        let service = try await guest(of: server, token: "g")
        try await service.refresh()
        let spentTrial = await run(service)
        XCTAssertEqual(spentTrial, refusal(.misnQuota))

        try await service.exchange(ott: "code")
        let spentWeek = await run(service)
        XCTAssertEqual(spentWeek, refusal(.misnQuota))
        XCTAssertEqual(server.calls, [Self.status, Self.exchange])
    }

    func testDoubtfulBalanceIsReadWithoutText() async throws {
        let reads: [(answer: HostedServer.Answer, reason: RewriteFailureReason)] = [
            ((200, guestStatus(remaining: 0)), .misnQuota), ((401, "{}"), .misnSignIn),
            ((404, "{}"), .misnGuest), ((503, guestUnavailable), .misnGuest),
            ((503, "{}"), .misnUnavailable), ((0, ""), .misnUnavailable)
        ]
        for (answer, reason) in reads {
            let server = HostedServer([Self.status: [answer]])
            let service = try await guest(of: server, token: "g")
            let result = await run(service)
            XCTAssertEqual(result, refusal(reason))
            XCTAssertEqual(server.calls, [Self.status])
            // Without a balance the window would go on showing the check.
            XCTAssertEqual(value("error", of: service) == nil, reason == .misnQuota)
        }

        let left = HostedServer([
            Self.status: [(200, guestStatus(remaining: 1))], Self.send: [(200, guestVariantsBody)]
        ])
        let result = await run(try await guest(of: left, token: "g"))
        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(left.calls, [Self.status, Self.send])

        let unwritable = HostedServer([Self.status: [(401, "{}")]])
        let service = try await guest(of: unwritable, token: "g")
        store.failing = [markerItem]
        let blocked = await run(service)
        XCTAssertEqual(blocked, refusal(.misnKeychain))
        XCTAssertEqual(value("error", of: service), "keychain")
    }

    func testPastResetIsReadWithoutText() async throws {
        let past = "2020-02-01T15:30:00.000Z"
        let spent = signedInBody(remaining: 0, resetAt: "2099-02-01T15:30:00.000Z")
        let reads: [(answer: HostedServer.Answer, reason: RewriteFailureReason?)] = [
            ((200, hostedUser), nil), ((200, spent), .misnQuota),
            ((401, "{}"), .misnSignIn), ((503, "{}"), .misnUnavailable)
        ]
        for (answer, reason) in reads {
            let server = HostedServer([
                Self.exchange: [(200, signedInBody(remaining: 0, resetAt: past))],
                Self.account: [answer], Self.send: [(200, variantsBody)]
            ])
            let service = try await guest(of: server)
            try await service.exchange(ott: "code")

            let result = await run(service)

            if let reason {
                XCTAssertEqual(result, refusal(reason))
                XCTAssertEqual(server.calls, [Self.exchange, Self.account])
            } else {
                XCTAssertNoThrow(try result.get())
                XCTAssertEqual(server.calls, [Self.exchange, Self.account, Self.send])
            }
        }
    }

    func testUnavailableGuestKeepsBalance() async throws {
        for answer in [(404, "{}"), (503, guestUnavailable)] {
            let server = HostedServer([Self.issue: [answer]])
            let service = try await guest(of: server)
            let result = await run(service)
            XCTAssertEqual(result, refusal(.misnGuest))
            XCTAssertEqual(value("status", of: service), "guest")
            XCTAssertEqual(server.calls, [Self.issue])
        }

        let server = HostedServer([
            Self.status: [(200, guestStatus(remaining: 2)), (200, guestStatus(remaining: 1))],
            Self.send: [(503, guestUnavailable), (503, "{}")]
        ])
        let service = try await guest(of: server, token: "g")
        try await service.refresh()
        let refused = await run(service)
        XCTAssertEqual(refused, refusal(.misnGuest))
        XCTAssertEqual(remaining(service), 2)
        let failed = await run(service)
        XCTAssertEqual(failed, refusal(.misnUnavailable))
        await wait { self.remaining(service) == 1 }
        XCTAssertEqual(server.calls, [Self.status, Self.send, Self.send, Self.status])
    }

    func testRefusedTokenIsNotReplaced() async throws {
        for fails in [false, true] {
            let server = HostedServer([
                Self.status: [(200, guestStatus(remaining: 2))], Self.send: [(401, "{}")]
            ])
            let service = try await guest(of: server, token: "g")
            try await service.refresh()
            if fails { store.failing = [markerItem] }
            let generation = service.generation

            let refused = await run(service)

            XCTAssertEqual(refused, refusal(.misnSignIn))
            XCTAssertEqual(service.generation, generation)
            XCTAssertNil(remaining(service))
            XCTAssertEqual(value("status", of: service), fails ? "unknown" : "signedOut")
            XCTAssertEqual(value("error", of: service), fails ? "keychain" : nil)
            let next = await run(service)
            XCTAssertEqual(next, refusal(fails ? .misnKeychain : .misnSignIn))

            store.failing = []
            try await service.refresh()
            XCTAssertEqual(value("status", of: service), "signedOut")
            XCTAssertNil(value("error", of: service))
            XCTAssertEqual(server.calls, [Self.status, Self.send])
        }
    }

    func testIssuanceFailuresSendNoText() async throws {
        let answers: [(HostedServer.Answer, RewriteFailureReason)] = [
            ((429, "{}"), .misnRate), ((0, ""), .misnUnavailable)
        ]
        for (answer, reason) in answers {
            let server = HostedServer([Self.issue: [answer]])
            let service = try await guest(of: server)
            let result = await run(service)
            XCTAssertEqual(result, refusal(reason))
            XCTAssertEqual(value("status", of: service), "guest")
            XCTAssertEqual(server.calls, [Self.issue])
        }

        let server = HostedServer([Self.issue: [(201, guestBody)]])
        let service = try await guest(of: server)
        store.failing = [guestItem]
        let result = await run(service)
        XCTAssertEqual(result, refusal(.misnKeychain))
        XCTAssertEqual(value("status", of: service), "unknown")
        XCTAssertEqual(value("error", of: service), "keychain")
        XCTAssertEqual(server.calls, [Self.issue])

        try await service.refresh()
        XCTAssertEqual(value("status", of: service), "guest")
        XCTAssertNil(value("error", of: service))
    }

    func testCancelOrSignInDuringIssuance() async throws {
        for fails in [false, true] {
            let server = HostedServer([
                Self.issue: [(201, guestBody)], Self.exchange: [(200, accountBody)]
            ], holding: [Self.issue])
            let service = try await guest(of: server)
            if fails { store.failing = [guestItem] }
            async let result = run(service)
            await wait { server.calls == [Self.issue] }

            try await service.exchange(ott: "code")
            let revision = service.revision
            server.release(Self.issue)
            let ended = await result

            XCTAssertEqual(ended, .failure(.cancelled))
            XCTAssertEqual(server.calls, [Self.issue, Self.exchange])
            XCTAssertEqual(value("status", of: service), "signedIn")
            XCTAssertEqual(remaining(service), 2)
            XCTAssertEqual(service.revision, revision)
            XCTAssertEqual(store.values[guestItem], fails ? nil : "gst_secret")
        }

        let server = HostedServer([Self.issue: [(201, guestBody)]], holding: [Self.issue])
        let service = try await guest(of: server)
        let task = RewriteTask()
        async let result = run(service, task: task)
        await wait { server.calls == [Self.issue] }
        task.cancel()
        server.release(Self.issue)
        let ended = await result
        XCTAssertEqual(ended, .failure(.cancelled))
        XCTAssertEqual(server.calls, [Self.issue])
        XCTAssertEqual(remaining(service), 3)
    }

    func testStoppedTaskEndsAsCancelledAfterStatus() async throws {
        let server = HostedServer(
            [Self.status: [(200, guestStatus(remaining: 0))]], holding: [Self.status]
        )
        let service = try await guest(of: server, token: "g")
        let task = RewriteTask()
        async let result = run(service, task: task)
        await wait { server.calls == [Self.status] }

        task.cancel()
        server.release(Self.status)

        let ended = await result
        XCTAssertEqual(ended, .failure(.cancelled))
        XCTAssertEqual(remaining(service), 0)
    }

    /// The state can change between the press and the first request.
    func testChangeBeforeFirstRequestOpensNoTrial() async throws {
        let server = HostedServer([:])
        let service = try await guest(of: server)
        let result = await withCheckedContinuation { continuation in
            service.rewrite(text: "text", task: RewriteTask()) {
                continuation.resume(returning: $0)
            }
            service.selectMode("byok")
        }

        XCTAssertEqual(result, .failure(.cancelled))
        XCTAssertEqual(server.calls, [])

        try await service.choose("misn")
        let revoked = await withCheckedContinuation { continuation in
            service.rewrite(text: "text", task: RewriteTask()) {
                continuation.resume(returning: $0)
            }
            service.credentials.beginDeletion()
        }
        XCTAssertEqual(revoked, refusal(.misnKeychain))
        XCTAssertEqual(server.calls, [])
    }
}
