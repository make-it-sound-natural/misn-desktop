import XCTest
@testable import Make_It_Sound_Natural

extension ScriptedLLMTransport {
    /// What the server was asked, in this order.
    var calls: [String] {
        requests.map { ($0.httpMethod ?? "") + " " + ($0.url?.path ?? "") }
    }
}

/// Who the user is for the server, as Keychain tells it.
@MainActor
final class HostedAccessTests: XCTestCase {
    private let client = HostedClient(protocolClasses: [ScriptedURLProtocol.self])
    private var store = MemorySessionStore()
    private var defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard

    private var host: String { client.baseURL.host ?? "" }
    private var sessionItem: String { "misn.session." + host }
    private var guestItem: String { "misn.guest." + host }
    private var markerItem: String { "misn.trial-ended." + host }

    private func forgetEverything() {
        store = MemorySessionStore()
        defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
    }

    private func launch() -> HostedSession {
        let service = HostedSession(client: client, store: store, defaults: defaults)
        service.configureMode(.misn)
        return service
    }

    private func restored() async throws -> HostedSession {
        let service = launch()
        try await service.restore()
        return service
    }

    private func credentials() -> HostedCredentials {
        HostedCredentials(host: host, store: store, defaults: defaults)
    }

    private func status(of service: HostedSession) -> String? {
        service.snapshot()["status"] as? String
    }

    private func check(
        _ expected: HostedError, line: UInt = #line,
        _ action: () async throws -> Void
    ) async {
        do {
            try await action()
            XCTFail("Expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? HostedError, expected, line: line)
        }
    }

    // MARK: - Reading

    func testAccessFromKeychain() async throws {
        let rows: [(items: [String: String], access: String, started: Bool)] = [
            ([:], "guest", false),
            ([guestItem: "g"], "guest", true),
            ([markerItem: "1"], "signedOut", false),
            ([markerItem: "1", guestItem: "g"], "signedOut", true),
            ([sessionItem: "s"], "signedIn", false),
            ([sessionItem: "s", markerItem: "1", guestItem: "g"], "signedIn", true)
        ]
        for row in rows {
            forgetEverything()
            store.values = row.items
            let service = try await restored()
            XCTAssertEqual(status(of: service), row.access, "\(row.items)")
            XCTAssertEqual(service.snapshot()["trialStarted"] as? Bool, row.started)
        }
    }

    func testAccessIsUnknownUntilReadAndAfterFailedRead() async throws {
        store.values = [guestItem: "g"]
        let service = launch()
        XCTAssertEqual(status(of: service), "unknown")
        store.locked = true
        await check(.keychain) { try await service.restore() }
        XCTAssertEqual(status(of: service), "unknown")

        store.locked = false
        try await service.restore()
        XCTAssertEqual(status(of: service), "guest")

        store.locked = true
        await check(.keychain) { try await service.restore() }
        XCTAssertEqual(status(of: service), "unknown")
        XCTAssertEqual(service.snapshot()["trialStarted"] as? Bool, false)

        store.locked = false
        try await service.restore()
        XCTAssertEqual(status(of: service), "guest")
    }

    func testReturnToHostedReadsAccessAgain() async throws {
        let service = try await restored()
        try await service.choose(.byok)
        XCTAssertEqual(service.mode, .byok)
        store.values = [markerItem: "1"]
        XCTAssertEqual(status(of: service), "guest")

        try await service.choose(.misn)

        XCTAssertEqual(service.mode, .misn)
        XCTAssertEqual(status(of: service), "signedOut")
    }

    func testBalanceIsForgottenWithAccess() async throws {
        let rows: [(change: () -> Void, access: String)] = [
            ({ self.store.locked = true }, "unknown"),
            ({ self.store.values = [self.markerItem: "1"] }, "signedOut")
        ]
        for row in rows {
            forgetEverything()
            store.values = [guestItem: "g"]
            let transport = ScriptedLLMTransport(responses: [
                (200, guestStatus(remaining: 7)), (200, guestStatus(remaining: 6))
            ])
            defer { transport.invalidate() }
            let service = try await restored()
            try await service.refresh()
            try await service.choose(.byok)
            XCTAssertNotNil(service.snapshot()["quota"])
            row.change()

            try? await service.choose(.misn)

            XCTAssertEqual(status(of: service), row.access)
            XCTAssertNil(service.snapshot()["quota"], row.access)

            store.locked = false
            try await service.refresh()
            let quota = service.snapshot()["quota"] as? [String: Any]
            XCTAssertEqual(quota?["remaining"] as? Int, row.access == "unknown" ? 6 : nil)
        }
    }

    func testOvertakenRestoreChangesNothing() async throws {
        for fails in [false, true] {
            forgetEverything()
            let items = credentials()
            try await items.restore { true }
            var saving: Task<Void, Error>?
            store.onRead = { [store] _ in
                store.onRead = nil
                DispatchQueue.main.sync {
                    saving = Task { @MainActor in try await items.save(guest: "g") }
                }
                if fails { throw HostedError.keychain }
            }

            try await items.restore { true }
            try await saving?.value

            XCTAssertEqual(items.guest, "g")
            XCTAssertEqual(items.access, .guest)
            XCTAssertEqual(store.values[guestItem], "g")
        }
    }

    func testFirstRestoreOvertakenReadsAgain() async throws {
        store.values = [sessionItem: "s"]
        let items = credentials()
        var ending: Task<Void, Error>?
        store.onRead = { [store] _ in
            store.onRead = nil
            DispatchQueue.main.sync {
                ending = Task { @MainActor in
                    try await items.endTrial()
                    XCTAssertNotEqual(items.access, .signedOut)
                }
            }
        }

        try await items.restore { true }
        try await ending?.value

        XCTAssertEqual(items.access, .signedIn)
        XCTAssertEqual(items.session, "s")
    }

    func testRestoreMarksOldSession() async throws {
        store.values = [sessionItem: "s"]
        store.failing = [markerItem]
        let unmarked = try await restored()
        XCTAssertEqual(status(of: unmarked), "signedIn")
        XCTAssertNil(store.values[markerItem])

        store.failing = []
        let service = try await restored()
        XCTAssertEqual(status(of: service), "signedIn")
        XCTAssertEqual(store.values[markerItem], "1")

        let transport = ScriptedLLMTransport(responses: [(200, "{}")])
        defer { transport.invalidate() }
        try await service.logout()
        XCTAssertEqual(status(of: service), "signedOut")
    }

    // MARK: - Signing in

    func testMarkerIsStoredBeforeSession() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)])
        defer { transport.invalidate() }
        let service = try await restored()

        try await service.exchange(ott: "code")

        XCTAssertEqual(store.changes, ["+" + markerItem, "+" + sessionItem])
        XCTAssertEqual(status(of: service), "signedIn")
    }

    func testRejectedOrLostExchangeWritesNothing() async throws {
        for (code, error) in [(401, HostedError.unauthorized), (503, .unavailable)] {
            let transport = ScriptedLLMTransport(responses: [(code, "{}")])
            defer { transport.invalidate() }
            let service = try await restored()

            await check(error) { try await service.exchange(ott: "code") }

            XCTAssertEqual(status(of: service), "guest")
            XCTAssertTrue(store.changes.isEmpty)
            XCTAssertEqual(transport.requests.count, 1)
        }
    }

    func testLostExchangeChecksGuest() async throws {
        store.values = [guestItem: "g"]
        let answers = [(200, guestStatus(remaining: 2), "guest"), (401, "{}", "signedOut")]
        for (code, body, access) in answers {
            let transport = ScriptedLLMTransport(responses: [(503, "{}"), (code, body)])
            defer { transport.invalidate() }
            let service = try await restored()

            await check(.unavailable) { try await service.exchange(ott: "code") }

            XCTAssertEqual(transport.calls, ["POST /v1/auth/desktop/exchange", "GET /v1/guest"])
            XCTAssertEqual(status(of: service), access)
            let quota = service.snapshot()["quota"] as? [String: Any]
            XCTAssertEqual(quota?["remaining"] as? Int, code == 200 ? 2 : nil)
        }
    }

    func testTokenOfAnEndedTrialIsNotSent() async throws {
        store.values = [markerItem: "1", guestItem: "g"]
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)])
        defer { transport.invalidate() }
        let service = try await restored()

        try await service.exchange(ott: "code")

        XCTAssertNil(transport.requests.first?.value(forHTTPHeaderField: "Authorization"))
    }

    func testUnreadableExchangeEndsTrial() async throws {
        for items in [[:], [guestItem: "g"]] {
            forgetEverything()
            store.values = items
            let transport = ScriptedLLMTransport(responses: [(200, "{}")])
            defer { transport.invalidate() }
            let service = try await restored()

            await check(.unavailable) { try await service.exchange(ott: "code") }

            XCTAssertEqual(store.values[markerItem], "1")
            XCTAssertEqual(status(of: service), "signedOut")
            XCTAssertEqual(transport.calls, ["POST /v1/auth/desktop/exchange"])
        }
    }

    func testCancelledExchangeStillEndsTrial() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, "{}")])
        defer { transport.invalidate() }
        let service = try await restored()
        let late = Task { @MainActor in try await service.exchange(ott: "code") }
        // The exchange waits for the network by now.
        await Task { @MainActor in service.cancelSignIn() }.value

        await check(.cancelled) { try await late.value }

        XCTAssertEqual(store.values, [markerItem: "1"])
        XCTAssertEqual(status(of: service), "signedOut")
        XCTAssertEqual(transport.calls.last, "POST /v1/auth/logout")
    }

    func testFailedSessionWriteEndsTrial() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, "{}")])
        defer { transport.invalidate() }
        store.failing = [sessionItem]
        let service = try await restored()

        await check(.keychain) { try await service.exchange(ott: "code") }

        XCTAssertEqual(store.values, [markerItem: "1"])
        XCTAssertEqual(status(of: service), "signedOut")
        XCTAssertEqual(transport.calls.last, "POST /v1/auth/logout")
    }

    func testFailedMarkerBlocksGuestAcrossRestart() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, "{}")])
        defer { transport.invalidate() }
        store.failing = [markerItem]
        let service = try await restored()

        await check(.keychain) { try await service.exchange(ott: "code") }
        XCTAssertEqual(status(of: service), "unknown")
        XCTAssertEqual(transport.calls.last, "POST /v1/auth/logout")
        let restarted = launch()
        await check(.keychain) { try await restarted.restore() }
        XCTAssertEqual(status(of: restarted), "unknown")

        store.failing = []
        try await restarted.restore()
        XCTAssertEqual(status(of: restarted), "signedOut")
        XCTAssertEqual(store.values, [markerItem: "1"])
    }

    // MARK: - Signing out

    func testSignOutDeletesSessionOnlyAfterMarker() async throws {
        let ways: [(HostedSession) async throws -> HostedSession] = [
            { try await $0.logout(); return $0 },
            { try await $0.refresh(); return $0 },
            { [unowned self] _ in
                let next = launch()
                try await next.restore()
                return next
            }
        ]
        for retry in ways {
            forgetEverything()
            store.values = [sessionItem: "s"]
            store.failing = [markerItem]
            let transport = ScriptedLLMTransport(responses: [(200, "{}")])
            defer { transport.invalidate() }
            let service = try await restored()

            await check(.deletion) { try await service.logout() }
            await check(.deletion) { _ = try await retry(service) }

            XCTAssertEqual(status(of: service), "deletion")
            XCTAssertEqual(store.values, [sessionItem: "s"])
            let refused = await withCheckedContinuation { continuation in
                service.rewrite(text: "text", task: RewriteTask()) {
                    continuation.resume(returning: $0)
                }
            }
            XCTAssertThrowsError(try refused.get())

            store.failing = []
            let ended = try await retry(service)
            XCTAssertEqual(status(of: ended), "signedOut")
            XCTAssertEqual(store.changes, ["+" + markerItem, "-" + sessionItem])
            XCTAssertEqual(transport.calls, ["POST /v1/auth/logout"])
        }
    }

    func testOldPendingDeletionGetsMarker() async throws {
        store.values = [sessionItem: "s"]
        defaults.set(true, forKey: sessionItem + ".delete")

        let service = try await restored()

        XCTAssertEqual(store.values, [markerItem: "1"])
        XCTAssertEqual(status(of: service), "signedOut")
        XCTAssertFalse(service.deletionPending)
    }

    // MARK: - The notice

    func testNoticeIsAcceptedOnce() async throws {
        let service = try await restored()
        XCTAssertEqual(service.snapshot()["notice"] as? String, AppDefaults.hostedNotice)
        XCTAssertEqual(service.snapshot()["noticeAccepted"] as? Bool, false)

        service.acceptNotice()

        XCTAssertEqual(service.snapshot()["noticeAccepted"] as? Bool, true)
        let restarted = try await restored()
        XCTAssertEqual(restarted.snapshot()["noticeAccepted"] as? Bool, true)
        defaults.set("another", forKey: "misn.notice")
        XCTAssertEqual(restarted.snapshot()["noticeAccepted"] as? Bool, false)
    }
}
