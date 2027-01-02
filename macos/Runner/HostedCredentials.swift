import Foundation

protocol SessionStore {
    func read(account: String) throws -> String
    func write(_ value: String, account: String) throws
    func delete(account: String) throws
}

/// The login keychain. An item that cannot be read is an error here, because
/// a missing one opens a new trial.
struct HostedKeychain: SessionStore {
    func read(account: String) throws -> String {
        try KeychainService.shared.readStrictly(account: account)
    }

    func write(_ value: String, account: String) throws {
        try KeychainService.shared.write(value, account: account)
    }

    func delete(account: String) throws {
        try KeychainService.shared.delete(account: account)
    }
}

/// How rewrites reach MISN. Dart reads the raw value.
enum HostedAccess: String {
    case guest, signedIn, signedOut
    /// Keychain has not told yet, or its answer is not safe to act on.
    case unknown
    /// A session waits for its deletion.
    case deletion
}

/// The session, the token of the trial and the mark that the trial has ended.
///
/// Keychain keeps them for each server. The mark outlives the session, so that
/// nobody gets a second trial by signing out.
@MainActor
final class HostedCredentials {
    private struct Items {
        let session: String
        let guest: String
        let marker: String
    }

    private let store: SessionStore
    private let defaults: UserDefaults
    private let queue = DispatchQueue(label: "misn.session.keychain")
    private let sessionItem: String
    private let guestItem: String
    private let markerItem: String

    private(set) var session = ""
    private(set) var guest = ""
    /// Whether the mark is known to be stored.
    private var isMarked = false
    private var isKnown = false
    /// Counts what is written here. What was read before is older.
    private var changes = 0

    init(host: String, store: SessionStore, defaults: UserDefaults) {
        self.store = store
        self.defaults = defaults
        sessionItem = "misn.session." + host
        guestItem = "misn.guest." + host
        markerItem = "misn.trial-ended." + host
    }

    private var deletionKey: String { sessionItem + ".delete" }
    private var unconfirmedKey: String { sessionItem + ".unconfirmed" }
    /// Raised until the mark is stored, also across a restart.
    private var markerKey: String { markerItem + ".pending" }

    var deletionPending: Bool { defaults.bool(forKey: deletionKey) }

    /// Whether the server may still know the last session. Kept until the user
    /// has heard of it, also across a restart.
    var isUnconfirmed: Bool {
        get { defaults.bool(forKey: unconfirmedKey) }
        set {
            if newValue {
                defaults.set(true, forKey: unconfirmedKey)
            } else {
                defaults.removeObject(forKey: unconfirmedKey)
            }
        }
    }

    /// Whether there is something to tell of the last session. The next call
    /// says no.
    func takeUnconfirmed() -> Bool {
        defer { isUnconfirmed = false }
        return isUnconfirmed
    }

    var access: HostedAccess {
        if deletionPending { return .deletion }
        if !isKnown { return .unknown }
        if !session.isEmpty { return .signedIn }
        if defaults.bool(forKey: markerKey) { return .unknown }
        return isMarked ? .signedOut : .guest
    }

    private func storage<T>(_ operation: @escaping (SessionStore) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async(execute: DispatchWorkItem { [store] in
                do {
                    continuation.resume(returning: try operation(store))
                } catch {
                    continuation.resume(throwing: HostedError.keychain)
                }
            })
        }
    }

    private func read() async -> Items? {
        try? await storage { [sessionItem, guestItem, markerItem] in
            Items(
                session: try $0.read(account: sessionItem),
                guest: try $0.read(account: guestItem),
                marker: try $0.read(account: markerItem)
            )
        }
    }

    /// Finishes what an earlier run has left undone and reads all items.
    ///
    /// What is written here meanwhile is newer than the answer of Keychain,
    /// which is dropped then. While access is not known, it is read again.
    ///
    /// - Parameter isCurrent: Whether the caller still waits for the answer.
    func restore(while isCurrent: () -> Bool) async throws {
        if deletionPending { try await finishDeletion() }
        var start: Int
        var items: Items?
        repeat {
            start = changes
            items = await read()
            guard isCurrent() else { throw HostedError.cancelled }
        } while start != changes && !isKnown
        guard start == changes else { return }
        session = items?.session ?? ""
        guest = items?.guest ?? ""
        isMarked = items?.marker.isEmpty == false
        isKnown = items != nil
        guard isKnown else { throw HostedError.keychain }
        guard defaults.bool(forKey: markerKey) || !session.isEmpty && !isMarked else { return }
        do {
            try await endTrial()
        } catch where !session.isEmpty {
            // The session works without the mark. The next restore or the
            // sign-out writes it.
        }
    }

    /// Stores for good that this Mac gets no trial any more.
    func endTrial() async throws {
        changes += 1
        defaults.set(true, forKey: markerKey)
        if !isMarked {
            try await storage { [markerItem] in try $0.write("1", account: markerItem) }
            isMarked = true
        }
        defaults.removeObject(forKey: markerKey)
    }

    func save(session value: String) async throws {
        changes += 1
        try await storage { [sessionItem] in try $0.write(value, account: sessionItem) }
        session = value
        isKnown = true
    }

    /// Without the stored token the next launch would open another trial, so
    /// a failure stops guest access until Keychain answers again.
    func save(guest value: String) async throws {
        changes += 1
        do {
            try await storage { [guestItem] in try $0.write(value, account: guestItem) }
            guest = value
        } catch {
            guest = ""
            if session.isEmpty && !isMarked { isKnown = false }
            throw error
        }
    }

    /// The session is of no use from now on, also after a restart.
    func beginDeletion() {
        changes += 1
        defaults.set(true, forKey: deletionKey)
        session = ""
    }

    /// Without the mark the user would be a guest again, so it comes first.
    func finishDeletion() async throws {
        do {
            try await endTrial()
            try await storage { [sessionItem] in try $0.delete(account: sessionItem) }
        } catch {
            throw HostedError.deletion
        }
        isKnown = true
        defaults.removeObject(forKey: deletionKey)
    }
}
