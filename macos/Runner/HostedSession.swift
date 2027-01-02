import AppKit

/// Who rewrites, as the user has chosen. Dart reads the raw value.
enum ProcessingMode: String {
    case undecided, misn, byok

    /// A name that this version does not know is no choice.
    init(name: String?) {
        self = name.flatMap(Self.init(rawValue:)) ?? .undecided
    }
}

@MainActor
final class HostedSession {
    let client: HostedClient
    let credentials: HostedCredentials
    private let defaults: UserDefaults
    private static let noticeKey = "misn.notice"
    private static let modeKey = "processing_mode"
    private(set) var generation = 0
    private var attempt = 0
    private var writing = false
    private var deleting = false
    private var user: AccountUser?
    private(set) var quota: QuotaSnapshot?
    private var quotaVersion = 0
    private var refreshing: Task<Void, Error>?
    /// The trial that is being opened, for all rewrites that wait for it.
    var issuing: Task<RewriteFailureReason?, Never>?
    private var resetTimer: Timer?
    private var updated: Date?
    private var observers: [NSObjectProtocol] = []

    /// The stored choice, also before `configureMode`: Dart decides by it what
    /// else the route needs.
    private(set) var mode: ProcessingMode
    private(set) var revision = 0
    private(set) var configured = false
    private var lastError: HostedError?
    var onChange: (([String: Any]) -> Void)?
    var beforeChange: (() -> Void)?

    /// Whether a route is chosen. Who may use MISN is decided by `rewrite`.
    var canStart: Bool { configured && mode != .undecided }

    /// - Parameter initial: The route when none was stored yet.
    func configureMode(_ initial: ProcessingMode) {
        let stored = defaults.string(forKey: Self.modeKey)
        selectMode(stored.map { ProcessingMode(name: $0) } ?? initial)
    }

    func selectMode(_ value: ProcessingMode) {
        cancelSignIn()
        invalidate()
        mode = value
        defaults.set(mode.rawValue, forKey: Self.modeKey)
        configured = true
        observe()
        publish()
    }

    /// Selects a route as the user asks for it. MISN needs to know then who
    /// the user is.
    func choose(_ value: ProcessingMode) async throws {
        selectMode(value)
        if mode == .misn { try await restore() }
    }

    func acceptNotice() {
        defaults.set(AppDefaults.hostedNotice, forKey: Self.noticeKey)
        publish()
    }

    var noticeAccepted: Bool {
        defaults.string(forKey: Self.noticeKey) == AppDefaults.hostedNotice
    }

    private func invalidate() {
        beforeChange?()
        generation += 1
        refreshing?.cancel()
        refreshing = nil
        stopObserving()
    }

    private func stopObserving() {
        resetTimer?.invalidate()
        resetTimer = nil
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }

    func snapshot() -> [String: Any] {
        var result: [String: Any] = [
            "mode": mode.rawValue, "generation": generation, "revision": revision,
            "configured": configured,
            "stored": defaults.string(forKey: Self.modeKey) != nil,
            "baseURL": client.baseURL.absoluteString,
            "status": credentials.access.rawValue,
            "notice": AppDefaults.hostedNotice,
            "noticeAccepted": noticeAccepted,
            "trialStarted": !credentials.guest.isEmpty
        ]
        result["email"] = user?.email
        result["plan"] = user?.plan
        result["error"] = lastError?.rawValue
        result["quota"] = quota?.arguments
        return result
    }

    private func publish() {
        revision += 1
        onChange?(snapshot())
    }

    func report(_ error: HostedError?) {
        lastError = error
        publish()
    }

    var hasSession: Bool { credentials.access == .signedIn }
    var deletionPending: Bool { credentials.deletionPending }
    /// Whether the server keeps a balance for a guest on this Mac.
    var hasTrial: Bool { credentials.access == .guest && !credentials.guest.isEmpty }

    init(
        client: HostedClient = HostedClient(),
        store: SessionStore = HostedKeychain(),
        defaults: UserDefaults = .standard
    ) {
        self.client = client
        self.defaults = defaults
        mode = ProcessingMode(name: defaults.string(forKey: Self.modeKey))
        credentials = HostedCredentials(
            host: client.baseURL.host ?? "", store: store, defaults: defaults
        )
    }

    func restore() async throws {
        try await readAccess()
        publish()
    }

    private func readAccess() async throws {
        guard !writing, !deleting else { throw HostedError.cancelled }
        let start = generation
        defer {
            // The balance was that of a token that cannot be used any more.
            if !hasSession, !hasTrial {
                if quota != nil { updateQuota(nil) }
                stopObserving()
            }
        }
        try await credentials.restore { generation == start && !writing }
        observe()
        try tellUnconfirmed()
    }

    /// Once the session is gone from this Mac, the user hears that the server
    /// may still know it. This is told once.
    private func tellUnconfirmed() throws {
        if credentials.takeUnconfirmed() { throw HostedError.unconfirmed }
    }

    /// Signs in with the one-time token of the browser.
    ///
    /// Whoever rewrites with an own key goes on doing so.
    func exchange(ott: String) async throws {
        guard !ott.isEmpty else { throw HostedError.unauthorized }
        guard !deletionPending else { throw HostedError.deletion }
        guard !writing, !deleting, !hasSession else { throw HostedError.cancelled }
        attempt += 1
        let current = attempt
        let response: DesktopExchangeResponse
        do {
            response = try await client.exchange(
                ott: ott, guest: hasTrial ? credentials.guest : nil
            )
        } catch is UnreadableSession {
            // The user has signed in there, so the trial is over.
            try await endTrial()
            try checkAttempt(current)
            throw HostedError.unavailable
        } catch {
            // The server may have closed the trial before its answer was lost.
            if hasTrial, error as? HostedError != .unauthorized { try? await refresh() }
            try checkAttempt(current)
            throw error
        }
        do {
            try await endTrial()
            guard current == attempt else { throw HostedError.cancelled }
            writing = true
            defer { writing = false }
            try await credentials.save(session: response.token)
        } catch {
            // Told before the network is asked, which may take long.
            let reason = error as? HostedError
            report(reason == .cancelled ? lastError : reason)
            try? await client.logout(token: response.token)
            throw error
        }
        guard current == attempt else {
            defer { publish() }
            credentials.beginDeletion()
            try? await client.logout(token: response.token)
            try await credentials.finishDeletion()
            throw HostedError.cancelled
        }
        if mode != .byok { selectMode(.misn) }
        user = response.user
        updateQuota(response.quota)
        report(nil)
    }

    /// The user has given up this sign-in, so its failure is no news. Access may
    /// have changed all the same.
    private func checkAttempt(_ number: Int) throws {
        guard number != attempt else { return }
        publish()
        throw HostedError.cancelled
    }

    /// Nobody is a guest here any more, and the balance of the trial is gone.
    private func endTrial() async throws {
        defer {
            if !hasSession {
                updateQuota(nil)
                stopObserving()
            }
        }
        try await credentials.endTrial()
    }

    func cancelSignIn() {
        attempt += 1
    }

    func logout() async throws {
        cancelSignIn()
        guard !deleting else { throw HostedError.cancelled }
        deleting = true
        defer { deleting = false }
        let saved = credentials.session
        // Known before the request: the app can quit while it waits.
        if !saved.isEmpty { credentials.isUnconfirmed = true }
        forgetSession()
        invalidate()
        publish()
        defer { publish() }
        if !saved.isEmpty {
            do {
                try await client.logout(token: saved)
                credentials.isUnconfirmed = false
            } catch HostedError.unauthorized {
                // An expired session already has no access.
                credentials.isUnconfirmed = false
            } catch {
                // It stays unconfirmed, and that is told below.
            }
        }
        try await credentials.finishDeletion()
        try tellUnconfirmed()
    }

    /// The session and what the server has said of it are of no use any more.
    private func forgetSession() {
        credentials.beginDeletion()
        user = nil
        updateQuota(nil)
        stopObserving()
    }
}

// MARK: - Account status and quota

extension HostedSession {
    /// Reads the balance, and Keychain before if access is in doubt.
    func refresh() async throws {
        if let refreshing { return try await refreshing.value }
        let current = generation
        let version = quotaVersion
        let task = Task {
            defer {
                if generation == current && version == quotaVersion { refreshing = nil }
            }
            try await fetchBalance(current, version: version)
        }
        refreshing = task
        try await task.value
    }

    private func fetchBalance(_ current: Int, version: Int) async throws {
        guard current == generation, version == quotaVersion else { return }
        if [.unknown, .deletion].contains(credentials.access) {
            try await readAccess()
        }
        do {
            var result: (user: AccountUser?, quota: QuotaSnapshot)?
            if mode == .misn, hasSession {
                let status = try await client.me(token: credentials.session)
                result = (status.user, status.quota)
            } else if mode == .misn, hasTrial {
                result = (nil, try await client.guest(token: credentials.guest))
            }
            guard generation == current, version == quotaVersion else { return }
            if let result {
                user = result.user
                updateQuota(result.quota)
            } else if lastError == .unconfirmed {
                // Nobody was asked, so that is still all there is to tell.
                return
            }
            report(nil)
        } catch {
            guard generation == current, version == quotaVersion else { return }
            if error as? HostedError == .unauthorized { try await dropToken() }
            throw error
        }
    }

    /// The server does not know the token any more. It is not replaced.
    ///
    /// The route stays the same. A new one would end the refused rewrite, and
    /// the user would not hear that a sign-in is needed.
    func dropToken() async throws {
        guard hasSession else { return try await endTrial() }
        guard !deleting else { throw HostedError.cancelled }
        deleting = true
        defer { deleting = false }
        forgetSession()
        publish()
        defer { publish() }
        try await credentials.finishDeletion()
    }

    private func observe() {
        guard mode == .misn, hasSession || hasTrial, observers.isEmpty else { return }
        let wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reconcile() }
        }
        let foreground = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.updated?.timeIntervalSinceNow ?? -60 <= -60 else { return }
                self.reconcile()
            }
        }
        observers = [wake, foreground]
        scheduleReset()
    }

    private func scheduleReset() {
        resetTimer?.invalidate()
        resetTimer = nil
        guard mode == .misn, let date = quota?.resetDate, date > Date() else { return }
        let delay = date.timeIntervalSinceNow
        resetTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.reconcile() }
        }
    }

    func updateQuota(_ value: QuotaSnapshot?) {
        refreshing = nil
        quotaVersion += 1
        quota = value
        updated = value == nil ? nil : Date()
        observe()
        scheduleReset()
    }

    func reconcile() {
        let current = generation
        let version = quotaVersion
        Task {
            guard generation == current, quotaVersion == version else { return }
            do {
                try await refresh()
            } catch {
                if generation == current { reportFailure(error) }
            }
        }
    }

    /// A cancelled call has nothing to tell, a later one does it.
    func reportFailure(_ error: Error) {
        let reason = error as? HostedError ?? .unavailable
        if reason != .cancelled { report(reason) }
    }
}
