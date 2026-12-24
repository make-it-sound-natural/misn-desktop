import FlutterMacOS

// The Anthropic key gets its own Keychain account so it never collides with
// a custom provider named "Anthropic", whose account is derived from its id.
extension MethodChannelHandler {
    static let anthropicKeychainAccount = "anthropic_api_key"

    func handleStoreAnthropicApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        storeKeychainValue(
            call,
            result: result,
            account: Self.anthropicKeychainAccount,
            invalidMessage: "Anthropic API Key must be a string"
        ) { [weak self] value in
            self?.anthropicApiKey = value
        }
    }

    func handleGetStoredAnthropicApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        readKeychainValue(
            result: result,
            account: Self.anthropicKeychainAccount
        ) { [weak self] value in
            self?.anthropicApiKey = value
        }
    }

    func getAnthropicApiKey() -> String { anthropicApiKey }
}
