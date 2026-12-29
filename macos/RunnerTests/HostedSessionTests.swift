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
                    DispatchQueue.main.async { service.selectMode("byok") }
                    return (status, hostedUser)
                }
                if request.url?.path == "/v1/auth/logout" { return (200, "{}") }
                return (200, body)
            }
            defer { ScriptedURLProtocol.handler = nil }
            try await service.exchange(ott: "a")
            _ = try? await service.refresh()
            XCTAssertEqual(service.mode, "byok")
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
        service.configureMode("undecided")
        let initial = service.snapshot()
        service.selectMode("byok")
        let latest = service.snapshot()
        XCTAssertEqual(latest["mode"] as? String, "byok")
        XCTAssertNotEqual(initial["generation"] as? Int, latest["generation"] as? Int)
        let next = session()
        next.configureMode("misn")
        XCTAssertEqual(next.snapshot()["mode"] as? String, "byok")
        next.selectMode("unknown")
        XCTAssertFalse(next.canStart)
    }

    func testRestoresOnlyActiveAccount() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, exchangeBody()), (200, hostedUser), (200, "{}")
        ])
        defer { transport.invalidate() }
        let service = session()
        service.configureMode("undecided")
        try await service.exchange(ott: "code")
        XCTAssertEqual(service.snapshot()["mode"] as? String, "misn")
        XCTAssertNil(service.snapshot()["token"])
        service.selectMode("byok")
        let restarted = session()
        restarted.configureMode("misn")
        try await restarted.restore()
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertTrue(restarted.hasSession)
        restarted.selectMode("misn")
        try await restarted.refresh()
        XCTAssertEqual(transport.requests.last?.url?.path, "/v1/me")
        restarted.selectMode("byok")
        try await restarted.logout()
        XCTAssertEqual(restarted.snapshot()["mode"] as? String, "byok")
        XCTAssertFalse(restarted.hasSession)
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
        let redirects = ScriptedLLMTransport(responses: [(302, "{}")])
        defer { redirects.invalidate() }
        do {
            _ = try await client.me(token: "first")
            XCTFail("Redirect accepted")
        } catch {
            XCTAssertEqual(redirects.requests.count, 1)
        }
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
