import Foundation

/// Errors from the provider or the system can repeat a key or the host of the
/// endpoint.
extension LLMService.Configuration {
    /// A shorter key is a placeholder for a local provider, not a secret;
    /// replacing it would garble ordinary words and digits in the error text.
    private static let shortestRedactedKeyLength = 8

    /// A message for the user, without any of the configured keys.
    func withoutKeys(_ message: String) -> String {
        [apiKey, openRouterApiKey, anthropicApiKey, customProviderApiKey]
            .filter { $0.count >= Self.shortestRedactedKeyLength }
            // One key can be the beginning of another one.
            .sorted { $0.count > $1.count }
            .reduce(message) {
                $0.replacingOccurrences(of: $1, with: "[redacted]", options: .literal)
            }
    }

    /// A message for a file. The user knows the address of the endpoint, but a
    /// file can go to somebody else.
    func withoutKeysAndHost(_ message: String) -> String {
        let message = withoutKeys(message)
        guard let baseURL = customProviderBaseUrl,
              let host = URL(string: baseURL)?.host, !host.isEmpty else {
            return message
        }
        // A host means the same in any letter case, and an error can repeat it
        // in a case the user did not type.
        return message.replacingOccurrences(
            of: host, with: "[redacted]", options: .caseInsensitive
        )
    }
}
