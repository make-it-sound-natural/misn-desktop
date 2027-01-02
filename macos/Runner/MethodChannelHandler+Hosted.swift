import FlutterMacOS

enum HostedCommand: String {
    case configureMode, selectMode, getAccount, exchangeOtt, cancelSignIn, refreshAccount, logout
    case acceptNotice
}

extension MethodChannelHandler {
    @MainActor
    func handleHosted(_ command: HostedCommand, arguments: Any?, result: @escaping FlutterResult) async {
        let session = hosted
        let value = arguments as? String ?? ""
        do {
            switch command {
            case .getAccount:
                break
            case .configureMode:
                session.configureMode(ProcessingMode(name: value))
                try await session.restore()
                session.report(nil)
            case .selectMode:
                try await session.choose(ProcessingMode(name: value))
                session.report(nil)
            case .exchangeOtt:
                try await session.exchange(ott: value)
            case .cancelSignIn:
                session.cancelSignIn()
            case .refreshAccount:
                try await session.refresh()
            case .acceptNotice:
                session.acceptNotice()
            case .logout:
                try await session.logout()
                session.report(nil)
            }
        } catch HostedError.cancelled {
            // A later action owns the snapshot.
        } catch {
            session.report(error as? HostedError ?? .unavailable)
        }
        result(session.snapshot())
    }
}
