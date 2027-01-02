import XCTest
@testable import Make_It_Sound_Natural

let accountBody = hostedUser.replacingOccurrences(of: "{\"user\"", with: "{\"token\":\"secret-tag\",\"user\"")
let variantsBody = #"""
{"meta":{"quota":{"limit":2,"used":2,"remaining":0,"windowDays":7,"resetAt":"2099-02-01T15:30:00.000Z"}},
"variants":{"balanced":"answer-tag","casual":"b","formal":"c","concise":"d"}}
"""#
let variantsLeftBody = variantsBody
    .replacingOccurrences(of: #""used":2"#, with: #""used":1"#)
    .replacingOccurrences(of: #""remaining":0"#, with: #""remaining":1"#)

@MainActor
final class HostedRewriteTests: XCTestCase {
    private let client = HostedClient(protocolClasses: [ScriptedURLProtocol.self])

    private func signedIn() async throws -> HostedSession {
        let session = HostedSession(
            client: client, store: MemorySessionStore(),
            defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard
        )
        try await session.exchange(ott: "code-tag")
        return session
    }

    private func run(_ service: HostedSession, text: String = "example") async -> Result<String, RewriteEnd> {
        await withCheckedContinuation { continuation in
            service.rewrite(text: text, task: RewriteTask()) { continuation.resume(returning: $0) }
        }
    }

    func testOnlyTextAndEnglishProfile() async throws {
        let log = TemporaryAppLog()
        try log.install()
        defer { log.remove() }
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, variantsLeftBody), (429, "private-error")
        ])
        defer { transport.invalidate() }
        let session = try await signedIn()
        let output = await run(session, text: "input-tag")
        XCTAssertTrue(try output.get().contains("answer-tag"))
        _ = await run(session, text: "input-tag")
        XCTAssertEqual(transport.requests.count, 3)
        for request in transport.requests.dropFirst() {
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.host, client.baseURL.host)
            XCTAssertEqual(request.url?.path, "/v1/rewrite")
            let body = try XCTUnwrap(request.httpBody)
            XCTAssertEqual(try JSONDecoder().decode([String: String].self, from: body), [
                "text": "input-tag", "targetProfile": "americanEnglish"
            ])
        }
        let lines = (try? log.read()) ?? ""
        for value in ["code-tag", "secret-tag", "input-tag", "answer-tag", "a@example.com", "private-error"] {
            XCTAssertFalse(lines.contains(value))
        }
    }

    func testUtf16Limit() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, variantsBody)])
        defer { transport.invalidate() }
        let session = try await signedIn()
        let limit = String(repeating: "🙂", count: 1500)
        let empty = await run(session, text: "   ")
        let long = await run(session, text: limit + "a")
        XCTAssertEqual(empty, .failure(.failed(RewriteFailure(reason: .misnInput, message: ""))))
        XCTAssertEqual(long, .failure(.failed(RewriteFailure(reason: .misnLength, message: ""))))
        let success = await run(session, text: limit)
        XCTAssertNoThrow(try success.get())
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testRequiresFourCleanVariants() async throws {
        let wrapped = variantsLeftBody.replacingOccurrences(of: "answer-tag", with: "---BALANCED---answer-tag")
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, wrapped),
            (200, variantsLeftBody.replacingOccurrences(of: "answer-tag", with: " ")),
            (200, variantsLeftBody.replacingOccurrences(of: "formal", with: "unknown")),
            (200, hostedUser), (200, "{bad"), (200, hostedUser)
        ])
        defer { transport.invalidate() }
        let service = try await signedIn()
        let result = await run(service)
        XCTAssertEqual(try result.get(), """
        ---BALANCED---
        answer-tag

        ---CASUAL---
        b

        ---FORMAL---
        c

        ---CONCISE---
        d
        """)
        for _ in 0..<3 {
            let invalid = await run(service)
            XCTAssertThrowsError(try invalid.get())
        }
    }

    func testQuotaFromServer() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, variantsBody)])
        defer { transport.invalidate() }
        let session = try await signedIn()
        let before = try XCTUnwrap(session.snapshot()["quota"] as? [String: Any])
        XCTAssertEqual(before["limit"] as? Int, 2)
        XCTAssertTrue(before["resetAt"] is NSNull)
        let result = await run(session)
        XCTAssertNoThrow(try result.get())
        let after = try XCTUnwrap(session.snapshot()["quota"] as? [String: Any])
        XCTAssertEqual(after["remaining"] as? Int, 0)
        XCTAssertNotNil(after["resetAt"] as? String)
    }

    func testRewriteErrorsNeverReplayText() async throws {
        let errors: [(Int, RewriteFailureReason)] = [
            (400, .misnInput), (401, .misnSignIn), (402, .misnQuota),
            (413, .misnLength), (429, .misnRate), (502, .misnModel), (503, .misnUnavailable)
        ]
        for (code, reason) in errors {
            let transport = ScriptedLLMTransport(responses: [
                (200, accountBody), (code, code == 402 ? variantsBody : "private"), (200, hostedUser)
            ])
            defer { transport.invalidate() }
            let service = try await signedIn()
            let refreshed: XCTestExpectation?
            if code >= 500 {
                let received = expectation(description: "Account read after server error")
                service.onChange = { _ in received.fulfill() }
                refreshed = received
            } else {
                refreshed = nil
            }
            let result = await run(service)
            XCTAssertEqual(result, .failure(.failed(RewriteFailure(reason: reason, message: ""))))
            if let refreshed { await fulfillment(of: [refreshed], timeout: 3) }
            XCTAssertEqual(transport.requests.filter { $0.url?.path == "/v1/rewrite" }.count, 1)
            XCTAssertEqual(transport.requests.filter { $0.httpMethod == "GET" }.count, code >= 500 ? 1 : 0)
            XCTAssertEqual(service.hasSession, code != 401)
        }
    }
}
