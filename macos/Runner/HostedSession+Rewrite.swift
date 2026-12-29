import Foundation

// MARK: - A rewrite of the user through MISN
extension HostedSession {
    /// Sends a text of the window or of the shortcut, but only if the user is
    /// allowed to and a rewrite is left as far as this Mac knows. Each text is
    /// sent once.
    func rewrite(
        text: String, task: RewriteTask,
        completion: @escaping (Result<String, RewriteEnd>) -> Void
    ) {
        guard canStart, mode == "misn" else { return completion(.failure(Self.failed(.setup))) }
        if let reason = Self.refusal(of: text) ?? refusal {
            return completion(.failure(Self.failed(reason)))
        }
        if hasSession || hasTrial, !isBalanceInDoubt {
            return send(text, task: task, completion: completion)
        }
        let current = generation
        Task {
            if let end = await prepare(for: task, of: current) {
                completion(.failure(end))
            } else {
                send(text, task: task, completion: completion)
            }
        }
    }

    private static func failed(_ reason: RewriteFailureReason) -> RewriteEnd {
        .failed(RewriteFailure(reason: reason, message: ""))
    }

    private static func refusal(of text: String) -> RewriteFailureReason? {
        if text.utf16.count > 3000 { return .misnLength }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .misnInput : nil
    }

    /// Why nothing may be sent now, as far as this Mac knows.
    private var refusal: RewriteFailureReason? {
        switch credentials.access {
        case .signedOut: return .misnSignIn
        case .unknown, .deletion: return .misnKeychain
        case .guest where !noticeAccepted: return .misnTerms
        case .guest, .signedIn:
            guard let quota, quota.remaining <= 0, !quota.isOutdated else { return nil }
            return .misnQuota
        }
    }

    private var isBalanceInDoubt: Bool {
        (hasSession || hasTrial) && quota?.isOutdated != false
    }

    /// Reads the balance or opens the trial, and waits for that. The text
    /// stays here until then.
    ///
    /// - Parameter current: The generation in which the user asked for it.
    /// - Returns: Why the text must not be sent.
    private func prepare(for task: RewriteTask, of current: Int) async -> RewriteEnd? {
        guard generation == current, task.isRunning else { return .cancelled }
        if let refusal { return Self.failed(refusal) }
        if !hasSession, !hasTrial {
            let reason = await issueGuest()
            guard generation == current, task.isRunning else { return .cancelled }
            if let reason = reason ?? refusal { return Self.failed(reason) }
        }
        return isBalanceInDoubt ? await checkBalance(for: task, of: current) : nil
    }

    private func checkBalance(for task: RewriteTask, of current: Int) async -> RewriteEnd? {
        var failure: HostedError?
        do {
            try await refresh()
        } catch {
            failure = error as? HostedError
            reportFailure(error)
        }
        guard task.isRunning else { return .cancelled }
        // Asked before the generation: a refused session signs out, and that
        // is the reason.
        if let refusal { return Self.failed(refusal) }
        guard generation == current else { return .cancelled }
        if failure == .guest { return Self.failed(.misnGuest) }
        return isBalanceInDoubt ? Self.failed(.misnUnavailable) : nil
    }

    /// Opens a trial once for all who wait for it.
    ///
    /// - Returns: `nil` once Keychain keeps the token.
    private func issueGuest() async -> RewriteFailureReason? {
        if let issuing { return await issuing.value }
        let task = Task { () -> RewriteFailureReason? in
            defer { issuing = nil }
            let (code, reply) = await client.issueGuest()
            guard code == 201, let reply, let token = reply.token, !token.isEmpty else {
                if HostedReply.refusesGuests(code, reply) { return .misnGuest }
                return code == 429 ? .misnRate : .misnUnavailable
            }
            do {
                try await credentials.save(guest: token)
            } catch {
                if credentials.access == .unknown { reportFailure(error) }
                return .misnKeychain
            }
            if credentials.access == .guest {
                updateQuota(reply.quota)
                report(nil)
            }
            return nil
        }
        issuing = task
        return await task.value
    }

    private func send(
        _ text: String, task: RewriteTask,
        completion: @escaping (Result<String, RewriteEnd>) -> Void
    ) {
        let current = generation
        let access = credentials.access
        let token = access == .guest ? credentials.guest : credentials.session
        client.rewrite(text: text, token: token, task: task) { [weak self] code, reply in
            Task { @MainActor in
                guard let self, self.generation == current else {
                    completion(.failure(.cancelled))
                    return
                }
                guard task.isRunning else {
                    self.reconcile()
                    completion(.failure(.cancelled))
                    return
                }
                if self.credentials.access == access { await self.settle(code, reply) }
                if code == 200, let variants = reply?.variants, variants.blankNames.isEmpty {
                    completion(.success(variants.markerContent))
                } else {
                    completion(.failure(Self.failed(Self.reason(code, reply))))
                }
            }
        }
    }

    /// Takes over what an answer says of the balance and of the token.
    private func settle(_ code: Int, _ reply: HostedReply?) async {
        if code == 200 || code == 402 {
            updateQuota(reply?.meta?.quota)
            report(nil)
            if quota == nil { reconcile() }
        } else if code == 401 {
            do {
                try await dropToken()
                report(nil)
            } catch {
                reportFailure(error)
            }
        } else if code == 0 || code >= 500, !HostedReply.refusesGuests(code, reply) {
            reconcile()
        }
    }

    private static func reason(_ code: Int, _ reply: HostedReply?) -> RewriteFailureReason {
        if HostedReply.refusesGuests(code, reply) { return .misnGuest }
        switch code {
        case 400: return .misnInput
        case 401: return .misnSignIn
        case 402: return .misnQuota
        case 413: return .misnLength
        case 429: return .misnRate
        case 200, 502: return .misnModel
        default: return .misnUnavailable
        }
    }
}
