import XCTest
@testable import Make_It_Sound_Natural

final class MemorySessionStore: SessionStore {
    var values: [String: String] = [:]
    var locked = false
    /// The items that can be neither written nor deleted.
    var failing: Set<String> = []
    /// What has changed, in this order: `+` for a write, `-` for a deletion.
    private(set) var changes: [String] = []
    /// Runs before each read, on the queue of the store.
    var onRead: ((String) throws -> Void)?

    func read(account: String) throws -> String {
        try onRead?(account)
        if locked { throw HostedError.keychain }
        return values[account] ?? ""
    }

    func write(_ value: String, account: String) throws {
        if locked || failing.contains(account) { throw HostedError.keychain }
        values[account] = value
        changes.append("+" + account)
    }

    func delete(account: String) throws {
        if locked || failing.contains(account) { throw HostedError.keychain }
        values.removeValue(forKey: account)
        changes.append("-" + account)
    }
}

let hostedUser = #"""
{"user":{"id":"a","email":"a@example.com","plan":"free"},
"quota":{"limit":2,"used":0,"remaining":2,"windowDays":7,"resetAt":null}}
"""#

@MainActor
final class HostedSessionTests: XCTestCase {
    private let store = MemorySessionStore()
    private let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
    private let client = HostedClient(protocolClasses: [ScriptedURLProtocol.self])

    private var sessionItem: String { "misn.session." + (client.baseURL.host ?? "") }
    private var markerItem: String { "misn.trial-ended." + (client.baseURL.host ?? "") }

    private func session() -> HostedSession {
        HostedSession(client: client, store: store, defaults: defaults)
    }

    private func exchangeBody(_ token: String = "first") -> String {
        hostedUser.replacingOccurrences(of: "{\"user\"", with: "{\"token\":\"\(token)\",\"user\"")
    }

    func testCoalescesRefreshAfterWake() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, exchangeBody()), (200, hostedUser)])
        defer { transport.invalidate() }
        let service = session()
        try await service.exchange(ott: "a")
        let first = Task { @MainActor in try await service.refresh() }
        let second = Task { @MainActor in try await service.refresh() }
        try await first.value
        try await second.value
        XCTAssertEqual(transport.requests.map { $0.httpMethod }, ["POST", "GET"])
    }

    func testStaleMeAndOld401() async throws {
        for status in [200, 401] {
            let body = exchangeBody()
            let next = exchangeBody("new")
            let service = session()
            ScriptedURLProtocol.handler = { request in
                if request.httpMethod == "GET" {
                    // Queue the mode change before the response can be applied.
                    DispatchQueue.main.async { service.selectMode(.byok) }
                    return (status, hostedUser)
                }
                if request.url?.path == "/v1/auth/logout" { return (200, "{}") }
                return (200, body)
            }
            defer { ScriptedURLProtocol.handler = nil }
            try await service.exchange(ott: "a")
            _ = try? await service.refresh()
            XCTAssertEqual(service.mode, .byok)
            XCTAssertTrue(service.hasSession)
            try await service.logout()
            ScriptedURLProtocol.handler = { _ in (200, next) }
            try await service.exchange(ott: "b")
            XCTAssertTrue(service.hasSession)
            XCTAssertEqual(store.values[sessionItem], "new")
        }
    }

    func testModeReadback() {
        let service = session()
        service.configureMode(.undecided)
        let initial = service.snapshot()
        service.selectMode(.byok)
        let latest = service.snapshot()
        XCTAssertEqual(latest["mode"] as? String, "byok")
        XCTAssertNotEqual(initial["generation"] as? Int, latest["generation"] as? Int)
        let next = session()
        next.configureMode(.misn)
        XCTAssertEqual(next.snapshot()["mode"] as? String, "byok")
        // Dart sends the settings of this route before it configures the mode.
        let unconfigured = session()
        XCTAssertEqual(unconfigured.snapshot()["mode"] as? String, "byok")
        XCTAssertEqual(unconfigured.snapshot()["configured"] as? Bool, false)
        XCTAssertFalse(unconfigured.canStart)
        next.selectMode(ProcessingMode(name: "unknown"))
        XCTAssertFalse(next.canStart)
    }

    func testRestoresOnlyActiveAccount() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, exchangeBody()), (200, hostedUser), (200, "{}")
        ])
        defer { transport.invalidate() }
        let service = session()
        service.configureMode(.undecided)
        try await service.exchange(ott: "code")
        XCTAssertEqual(service.snapshot()["mode"] as? String, "misn")
        XCTAssertNil(service.snapshot()["token"])
        service.selectMode(.byok)
        let restarted = session()
        restarted.configureMode(.misn)
        try await restarted.restore()
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertTrue(restarted.hasSession)
        restarted.selectMode(.misn)
        try await restarted.refresh()
        XCTAssertEqual(transport.requests.last?.url?.path, "/v1/me")
        restarted.selectMode(.byok)
        try await restarted.logout()
        XCTAssertEqual(restarted.snapshot()["mode"] as? String, "byok")
        XCTAssertFalse(restarted.hasSession)
    }

    func testSignInKeepsTheRouteWithAnOwnKey() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, exchangeBody())])
        defer { transport.invalidate() }
        let service = session()
        service.configureMode(.byok)
        try await service.restore()
        var changes = 0
        service.beforeChange = { changes += 1 }
        let generation = service.generation

        try await service.exchange(ott: "code")

        XCTAssertEqual(service.mode, .byok)
        XCTAssertEqual(service.generation, generation)
        XCTAssertEqual(changes, 0)
        XCTAssertTrue(service.hasSession)
        XCTAssertEqual(service.snapshot()["email"] as? String, "a@example.com")
    }

    /// A rewrite has brought a newer balance while the old one was on its way.
    func testLateBalanceIsIgnored() async throws {
        let read = "GET /v1/me"
        for status in [200, 401] {
            let server = HostedServer([
                "POST /v1/auth/desktop/exchange": [(200, exchangeBody())],
                read: [(status, hostedUser)], "POST /v1/rewrite": [(200, variantsLeftBody)]
            ], holding: [read])
            let service = HostedSession(
                client: server.client, store: MemorySessionStore(),
                defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard
            )
            try await service.exchange(ott: "code")
            let late = Task { @MainActor in try await service.refresh() }
            let isAsked = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in server.calls.contains(read) }, object: nil
            )
            await fulfillment(of: [isAsked], timeout: 5)

            let result = await withCheckedContinuation { continuation in
                service.rewrite(text: "text", task: RewriteTask()) {
                    continuation.resume(returning: $0)
                }
            }
            XCTAssertNoThrow(try result.get())
            server.release(read)
            _ = await late.result

            XCTAssertEqual(service.quota?.remaining, 1, "\(status)")
            XCTAssertTrue(service.hasSession, "\(status)")
        }
    }

    func testQuotaIsOutdatedFromTheResetOn() throws {
        let body = #"{"used":2,"limit":2,"remaining":0,"resetAt":"2027-01-13T12:00:00.000Z"}"#
        let quota = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(body.utf8))
        let reset = try XCTUnwrap(quota.resetDate)

        XCTAssertFalse(quota.isOutdated(at: reset.addingTimeInterval(-0.001)))
        XCTAssertTrue(quota.isOutdated(at: reset))
    }

    func testExchangeUsesOnlyOtt() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, exchangeBody()), (200, hostedUser), (200, "{}")
        ])
        defer { transport.invalidate() }
        let response = try await client.exchange(ott: "temporary")
        _ = try await client.me(token: response.token)
        try await client.logout(token: response.token)
        let requests = transport.requests
        XCTAssertEqual(requests.map { $0.url?.path }, [
            "/v1/auth/desktop/exchange", "/v1/me", "/v1/auth/logout"
        ])
        let body = try XCTUnwrap(requests.first?.httpBody)
        XCTAssertEqual(try JSONDecoder().decode([String: String].self, from: body), ["ott": "temporary"])
        XCTAssertNil(requests.first?.value(forHTTPHeaderField: "Authorization"))
        for request in requests {
            XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        }
        for request in requests.dropFirst() {
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer first")
        }
    }

    /// The token must not go to another server.
    func testFollowsNoRedirect() async throws {
        let transport = ScriptedLLMTransport(responses: [(302, "{}"), (200, hostedUser)])
        defer { transport.invalidate() }
        do {
            _ = try await client.me(token: "first")
            XCTFail("Redirect accepted")
        } catch {
            XCTAssertEqual(error as? HostedError, .unavailable)
        }
        XCTAssertEqual(transport.requests.map { $0.url?.host }, [client.baseURL.host])
    }

    func testRestoreByEnvironment() async throws {
        let key = "misn.session.\(try XCTUnwrap(client.baseURL.host))"
        store.values["misn.session.other"] = "other"
        let service = session()
        try await service.restore()
        XCTAssertFalse(service.hasSession)
        store.locked = true
        do {
            try await service.restore()
            XCTFail("Locked storage treated as empty")
        } catch HostedError.keychain {}
        store.locked = false
        store.values[key] = "first"
        try await service.restore()
        XCTAssertTrue(service.hasSession)
    }

    func testWriteFailureRevokesSession() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, exchangeBody()), (200, "{}")])
        defer { transport.invalidate() }
        store.locked = true
        let service = session()
        do {
            try await service.exchange(ott: "one")
            XCTFail("Write unexpectedly succeeded")
        } catch HostedError.keychain {}
        XCTAssertFalse(service.hasSession)
        XCTAssertEqual(transport.requests.last?.url?.path, "/v1/auth/logout")
    }

    func testOfflineLogout() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, exchangeBody()), (503, "{}")])
        defer { transport.invalidate() }
        let service = session()
        try await service.exchange(ott: "one")
        do {
            try await service.logout()
            XCTFail("Revocation unconfirmed")
        } catch HostedError.unconfirmed {}
        XCTAssertNil(store.values[sessionItem])
        XCTAssertEqual(store.values[markerItem], "1")
        XCTAssertFalse(service.hasSession)
    }

    func testDeletionSurvivesRestart() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, exchangeBody()), (200, "{}")])
        defer { transport.invalidate() }
        let service = session()
        try await service.exchange(ott: "one")
        store.locked = true
        do {
            try await service.logout()
            XCTFail("Deletion unexpectedly succeeded")
        } catch HostedError.deletion {}
        let restarted = session()
        XCTAssertTrue(restarted.deletionPending)
        store.locked = false
        try await restarted.restore()
        XCTAssertNil(store.values[sessionItem])
        XCTAssertEqual(store.values[markerItem], "1")
        XCTAssertFalse(restarted.hasSession)
    }

    /// The server may still know the session. That is told once it is deleted
    /// here, no matter how late.
    func testUnconfirmedLogoutIsToldAfterDeletion() async throws {
        for restarts in [false, true] {
            let transport = ScriptedLLMTransport(responses: [(200, exchangeBody()), (503, "{}")])
            defer { transport.invalidate() }
            let service = session()
            try await service.exchange(ott: "one")
            store.failing = [sessionItem]
            await check(.deletion) { try await service.logout() }

            store.failing = []
            let next = restarts ? session() : service
            await check(.unconfirmed) {
                if restarts { try await next.restore() } else { try await next.logout() }
            }
            XCTAssertFalse(next.deletionPending)
            XCTAssertNil(store.values[sessionItem])

            // Nobody asks the server here, so the warning stays.
            next.report(.unconfirmed)
            try await next.refresh()
            XCTAssertEqual(next.snapshot()["error"] as? String, "unconfirmed")
            try await session().restore()
            XCTAssertEqual(transport.requests.count, 2)
        }
    }

    func testQuitDuringLogoutIsToldAtTheNextLaunch() async throws {
        let revoke = "POST /v1/auth/logout"
        let server = HostedServer([
            "POST /v1/auth/desktop/exchange": [(200, exchangeBody())], revoke: [(200, "{}")]
        ], holding: [revoke])
        let service = HostedSession(client: server.client, store: store, defaults: defaults)
        try await service.exchange(ott: "one")
        let leaving = Task { @MainActor in try await service.logout() }
        let isAsked = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in server.calls.contains(revoke) }, object: nil
        )
        await fulfillment(of: [isAsked], timeout: 5)

        await check(.unconfirmed) { try await session().restore() }

        server.release(revoke)
        _ = await leaving.result
    }

    private func check(
        _ expected: HostedError, line: UInt = #line, _ action: () async throws -> Void
    ) async {
        do {
            try await action()
            XCTFail("Expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? HostedError, expected, line: line)
        }
    }

    func testUnauthorizedVersusUnavailable() async {
        let transport = ScriptedLLMTransport(responses: [(401, "{}"), (503, "{}")])
        defer { transport.invalidate() }
        for expected in [HostedError.unauthorized, .unavailable] {
            do {
                _ = try await client.me(token: "first")
                XCTFail("Expected refusal")
            } catch {
                XCTAssertEqual(error as? HostedError, expected)
            }
        }
    }

    /// Its failure would stand where the next sign-in tells how it has ended.
    func testCancelledExchangeDoesNotFail() async throws {
        let call = "POST /v1/auth/desktop/exchange"
        for answer in [(503, "{}"), (0, ""), (200, "{}")] {
            let server = HostedServer([call: [answer]], holding: [call])
            let service = HostedSession(
                client: server.client, store: MemorySessionStore(),
                defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard
            )
            let late = Task { @MainActor in try await service.exchange(ott: "code") }
            let isAsked = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in server.calls == [call] }, object: nil
            )
            await fulfillment(of: [isAsked], timeout: 5)

            service.cancelSignIn()
            server.release(call)

            await check(.cancelled) { try await late.value }
        }
    }

    func testLateExchangeAfterCancel() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, exchangeBody()), (200, "{}"), (200, exchangeBody("second"))
        ])
        defer { transport.invalidate() }
        let service = session()
        let late = Task { @MainActor in
            try await service.exchange(ott: "stale")
        }
        // The exchange suspends at the network boundary on the main actor.
        await Task { @MainActor in service.cancelSignIn() }.value
        _ = await late.result
        try await service.exchange(ott: "new")
        XCTAssertEqual(store.values[sessionItem], "second")
        XCTAssertEqual(transport.requests[1].url?.path, "/v1/auth/logout")
    }
}
