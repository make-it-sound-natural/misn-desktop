import Cocoa
import FlutterMacOS

extension MethodChannelHandler {
    func handleGetDiagnosticsEnabled(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(diagnosticsSettings.isEnabled)
    }

    /// Reports folder creation failures without changing the saved switch.
    func handleSetDiagnosticsEnabled(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let enabled = call.arguments as? Bool else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Expected a diagnostics Boolean, received: " +
                    String(describing: call.arguments),
                details: nil
            ))
            return
        }
        do {
            try diagnosticsSettings.setEnabled(enabled)
            result(nil)
        } catch {
            result(FlutterError(
                code: "DIAGNOSTICS_FOLDER_ERROR",
                message: "Couldn't create the diagnostics folder",
                details: error.localizedDescription
            ))
        }
    }

    /// Ensures Finder has a folder to open even before the first rewrite.
    func handleShowDiagnosticsFolder(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        do {
            try diagnosticsSettings.createRootDirectory()
            NSWorkspace.shared.open(diagnosticsSettings.rootDirectory)
            result(nil)
        } catch {
            result(FlutterError(
                code: "DIAGNOSTICS_FOLDER_ERROR",
                message: "Couldn't create the diagnostics folder",
                details: error.localizedDescription
            ))
        }
    }

    /// Without any file there is nothing to delete.
    func handleHasDiagnostics(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(diagnosticsSettings.hasFiles)
    }

    /// Attempts both deletions before replying with the first error, if any.
    func handleDeleteDiagnostics(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        let requestError: Error?
        do {
            try requestRecorder.deleteAll()
            requestError = nil
        } catch {
            requestError = error
        }

        logFileSink.deleteAll { [appLog] logError in
            DispatchQueue.main.async {
                if let error = requestError ?? logError {
                    result(FlutterError(
                        code: "DIAGNOSTICS_DELETE_ERROR",
                        message: "Couldn't delete diagnostics",
                        details: error.localizedDescription
                    ))
                } else {
                    appLog.log("Logs deleted")
                    result(nil)
                }
            }
        }
    }

    /// Acknowledges the record without waiting for disk I/O.
    func handleAppendLog(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let arguments = call.arguments as? [String: String],
              let logger = arguments["logger"],
              let message = arguments["message"] else {
            appLog.log("appendLog: unexpected arguments")
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Expected a logger and message",
                details: nil
            ))
            return
        }
        logFileSink.append(category: logger, message: message)
        result(nil)
    }
}
