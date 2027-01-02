/// Method channel method names for Flutter-Swift communication.
///
/// These constants define the method names used in platform channel calls
/// between Flutter and native Swift code. Using constants ensures type safety
/// and enables IDE autocomplete.
abstract class MethodChannelMethods {
  MethodChannelMethods._();

  /// The name of the method channel for Flutter-Swift communication.
  static const String channelName = 'com.makeitsoundnatural/shortcut';

  /// The name of the method channel for the window around the page.
  static const String windowChannelName = 'com.makeitsoundnatural/window';

  // Methods of the window channel (Flutter → Swift)
  /// Shows the window, which stays invisible until the page is drawn.
  static const String showWindow = 'showWindow';

  /// Moves the window with the pointer until the mouse button is up.
  static const String startWindowDrag = 'startWindowDrag';

  /// Reports a click on a part of the page that serves as the title bar.
  static const String clickTitleBar = 'clickTitleBar';

  // The MISN account (Flutter → Swift). Every call answers with the account.
  /// Sets the route of this launch: the stored one, or the given one when none
  /// was stored yet. Reads the session and the trial from Keychain.
  static const configureMode = 'configureMode';

  /// Stores the route that the user has chosen and ends what runs on the old
  /// one.
  static const selectMode = 'selectMode';

  /// Reads the route, who the user is, and the balance. Changes nothing.
  static const getAccount = 'getAccount';

  /// Exchanges the one-time token of the browser for a session, which native
  /// keeps in Keychain.
  static const exchangeOtt = 'exchangeOtt';

  /// Gives up the sign-in. A session that still comes is revoked.
  static const cancelSignIn = 'cancelSignIn';

  /// Asks the server for the balance, and Keychain before if access is not
  /// known.
  static const refreshAccount = 'refreshAccount';

  /// Deletes the session from this Mac and revokes it on the server. Also
  /// repeats a deletion that has failed.
  static const logout = 'logout';

  /// Remembers that the user has accepted the notice for guests.
  static const acceptNotice = 'acceptNotice';

  /// Brings the route, who the user is, and the balance after every change
  /// (Swift → Flutter).
  static const accountChanged = 'accountChanged';

  // Outgoing methods (Flutter → Swift)
  /// Registers the global keyboard shortcut with the system.
  static const String registerShortcut = 'registerShortcut';

  /// Checks if accessibility permissions are granted.
  static const String checkAccessibilityPermissions =
      'checkAccessibilityPermissions';

  /// Shows the helper for a permission unless macOS has given it.
  static const String showPermissionGuide = 'showPermissionGuide';

  /// Closes the helper for a permission, if it is the open one.
  static const String closePermissionGuide = 'closePermissionGuide';

  /// Replaces text in the original application.
  static const String replaceTextInOriginalApp = 'replaceTextInOriginalApp';

  /// Generates text variants using the LLM service.
  static const String generateVariants = 'generateVariants';

  /// Stops the rewrite that goes on, whoever has started it.
  static const String cancelRewrite = 'cancelRewrite';

  /// Stores the OpenAI API key in macOS Keychain.
  static const String storeApiKey = 'storeApiKey';

  /// Reads the OpenAI API key from macOS Keychain.
  static const String getStoredApiKey = 'getStoredApiKey';

  /// Sets the provider by its id.
  static const String setProvider = 'setProvider';

  /// Stores the OpenRouter API key in macOS Keychain.
  static const String storeOpenRouterApiKey = 'storeOpenRouterApiKey';

  /// Reads the OpenRouter API key from macOS Keychain.
  static const String getStoredOpenRouterApiKey = 'getStoredOpenRouterApiKey';

  /// Stores the Anthropic API key in macOS Keychain.
  static const String storeAnthropicApiKey = 'storeAnthropicApiKey';

  /// Reads the Anthropic API key from macOS Keychain.
  static const String getStoredAnthropicApiKey = 'getStoredAnthropicApiKey';

  /// Tells native the address of a custom provider.
  static const String setCustomProviderConfig = 'setCustomProviderConfig';

  /// Stores a custom provider API key in macOS Keychain.
  static const String storeCustomProviderApiKey = 'storeCustomProviderApiKey';

  /// Reads a custom provider API key from macOS Keychain.
  static const String getStoredCustomProviderApiKey =
      'getStoredCustomProviderApiKey';

  /// Deletes a custom provider API key from macOS Keychain.
  static const String deleteStoredCustomProviderApiKey =
      'deleteStoredCustomProviderApiKey';

  /// Sets the user context for text generation.
  static const String setContext = 'setContext';

  /// Applies the selected reasoning budget.
  static const String setReasoningEffort = 'setReasoningEffort';

  /// Applies the effective processing tier.
  static const String setRequestSpeed = 'setRequestSpeed';

  /// Sets the LLM model to use.
  static const String setModel = 'setModel';

  /// Sets the default variant to apply automatically.
  static const String setDefaultVariant = 'setDefaultVariant';

  /// Sets a custom prompt template.
  static const String setCustomPrompt = 'setCustomPrompt';

  /// Sets the active target language/dialect profile.
  static const String setTargetProfile = 'setTargetProfile';

  /// Sets screenshot context capture mode for shortcut rewrites.
  static const String setScreenshotContextMode = 'setScreenshotContextMode';

  /// Sets the App context (Accessibility) capture mode for shortcut rewrites.
  static const String setAccessibilityContextMode =
      'setAccessibilityContextMode';

  /// Checks Screen Recording permission without showing a prompt.
  static const String checkScreenRecordingPermission =
      'checkScreenRecordingPermission';

  /// Gets the default prompt template from native.
  static const String getDefaultPrompt = 'getDefaultPrompt';

  /// Gets the persisted diagnostics switch value from native.
  static const String getDiagnosticsEnabled = 'getDiagnosticsEnabled';

  /// Sets the diagnostics switch value in native settings.
  static const String setDiagnosticsEnabled = 'setDiagnosticsEnabled';

  /// Opens the local diagnostics folder in Finder.
  static const String showDiagnosticsFolder = 'showDiagnosticsFolder';

  /// Asks whether there are diagnostic logs or rewrite request records.
  static const String hasDiagnostics = 'hasDiagnostics';

  /// Deletes the local diagnostic logs and rewrite request records.
  static const String deleteDiagnostics = 'deleteDiagnostics';

  /// Forwards a Dart log record to the native diagnostics log.
  static const String appendLog = 'appendLog';

  /// Temporarily disables global shortcuts.
  static const String disableShortcuts = 'disableShortcuts';

  /// Re-enables global shortcuts.
  static const String enableShortcuts = 'enableShortcuts';

  /// Updates the correction shortcut.
  static const String updateShortcut = 'updateShortcut';

  /// Updates the replace context shortcut.
  static const String updateReplaceShortcut = 'updateReplaceShortcut';

  /// Updates the append context shortcut.
  static const String updateAppendShortcut = 'updateAppendShortcut';

  /// Validates a shortcut for conflicts.
  static const String validateShortcut = 'validateShortcut';

  /// Asks for the names that the keys of this keyboard have in a shortcut.
  static const String getKeyNames = 'getKeyNames';

  /// Brings the app window to foreground.
  static const String bringToForeground = 'bringToForeground';

  /// Gives the parts that macOS draws the theme and text size of the app.
  static const String setAppearance = 'setAppearance';

  /// Gives the bubble beside the pointer its words.
  static const String setBubbleTexts = 'setBubbleTexts';

  /// Asks whether the user has turned on "Reduce motion" in macOS.
  static const String getReduceMotion = 'getReduceMotion';

  /// Tells native that Flutter received the key presses sent so far.
  static const String acknowledgeKeyEvents = 'acknowledgeKeyEvents';

  /// Reports key presses that left the focused text field unchanged.
  static const String reportTextInputStall = 'reportTextInputStall';

  /// Asks the updater whether there is a newer version.
  static const String checkForUpdates = 'checkForUpdates';

  /// Asks for the version of the running app.
  static const String getAppVersion = 'getAppVersion';

  /// Asks when the updater has looked for a newer version last.
  static const String getLastUpdateCheck = 'getLastUpdateCheck';

  /// Asks whether the updater looks for newer versions by itself.
  static const String getAutomaticUpdateChecks = 'getAutomaticUpdateChecks';

  /// Sets whether the updater looks for newer versions by itself.
  static const String setAutomaticUpdateChecks = 'setAutomaticUpdateChecks';

  // Incoming methods (Swift → Flutter)
  /// Stores context text (replace or append mode).
  static const String storeContext = 'storeContext';

  /// Notifies Flutter of shortcut status changes.
  static const String onStatusChanged = 'onStatusChanged';

  /// Identifies a shortcut before access, setup or selection can fail.
  static const String onShortcutStarted = 'onShortcutStarted';

  /// Notifies Flutter when text is captured.
  static const String onTextCaptured = 'onTextCaptured';

  /// Notifies Flutter when variants are generated.
  static const String onVariantsGenerated = 'onVariantsGenerated';

  /// Notifies Flutter that a run of the shortcut is over without a text.
  static const String onRewriteStopped = 'onRewriteStopped';

  /// Tells Flutter why a shortcut has failed.
  static const String onRewriteFailed = 'onRewriteFailed';

  /// Notifies Flutter that the user has taken another style outside of the
  /// window.
  static const String onStyleTaken = 'onStyleTaken';

  /// Tells Flutter why a rewrite went without a screenshot.
  static const String onScreenshotSkipped = 'onScreenshotSkipped';

  /// Notifies Flutter of a successful operation.
  static const String onSuccess = 'onSuccess';

  /// Notifies Flutter that text is not editable.
  static const String onNotEditable = 'onNotEditable';

  /// Tells Flutter that the helper has seen the Screen Recording permission.
  static const String onScreenRecordingGranted = 'onScreenRecordingGranted';

  /// Tells Flutter that the helper has seen the Accessibility permission.
  static const String onAccessibilityGranted = 'onAccessibilityGranted';

  /// Tells Flutter that the user has closed the permission helper.
  static const String onPermissionGuideDismissed = 'onPermissionGuideDismissed';

  /// Requests Flutter to open settings screen.
  static const String openSettings = 'openSettings';

  /// Sends timing data for API calls.
  static const String onTimingData = 'onTimingData';

  /// Notifies Flutter that "Reduce motion" was turned on or off in macOS.
  static const String onReduceMotionChanged = 'onReduceMotionChanged';

  // Error codes (Swift → Flutter)
  /// The code of a rewrite that was stopped or replaced by a newer one.
  static const String cancelledCode = 'CANCELLED';
}
