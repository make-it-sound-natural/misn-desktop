import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var methodChannelHandler: MethodChannelHandler?
  private var shortcutHandler: ShortcutHandler?
  private var ground: WindowGround?
  private var dragger: WindowDragger?
  private var windowChannel: WindowChannel?
  private lazy var fader = WindowFader(window: self)

  /// The key that the page has just handed back, because nobody wants it.
  private var refusedKey: NSEvent?

  /// Asks the Flutter side to show Settings.
  ///
  /// Used by the Preferences menu item, which owns the standard Cmd+, key
  /// equivalent every Mac user reaches for first.
  func requestSettings() {
    methodChannelHandler?.sendOpenSettings()
  }

  /// The page keeps the room for the buttons on the left, also where macOS
  /// writes from right to left.
  override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
    .leftToRight
  }

  override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
    fader.order(place) { super.order(place, relativeTo: otherWin) }
  }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { dragger?.remember(event) }
    super.sendEvent(event)
  }

  override func keyDown(with event: NSEvent) {
    refusedKey = event
    defer { refusedKey = nil }
    super.keyDown(with: event)
  }

  /// After an Escape that nobody wants macOS makes a second one, and asks here
  /// whether it is a shortcut. Flutter would take it for a new press, hand it
  /// back as well, and so on: the app would hang.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if let refusedKey, refusedKey !== event { return false }
    return super.performKeyEquivalent(with: event)
  }

  override func awakeFromNib() {
    isReleasedWhenClosed = false
    // Before the frame of the last run comes back: a toolbar changes the size.
    WindowTitleBar.clear(self)
    (NSApp.delegate as? AppDelegate)?.configureWindowLifecycle(window: self)

    // The XCTest host never starts the Flutter engine; see
    // AppDelegate.isTestHost.
    guard !AppDelegate.isTestHost else {
      super.awakeFromNib()
      return
    }

    let flutterViewController = makePage()

    let diagnosticsSettings = DiagnosticsSettings()
    let logFileSink = LogFileSink(settings: diagnosticsSettings)
    AppLog.sharedSink = logFileSink
    let requestRecorder = RequestRecorder(settings: diagnosticsSettings)

    // Set up method channel handler BEFORE registering plugins and before
    // the Dart isolate starts calling methods. With Flutter's merged
    // UI/platform thread mode, Dart code can execute earlier than
    // applicationDidFinishLaunching, so the handler must be ready here.
    let messenger = flutterViewController.engine.binaryMessenger
    let methodHandler = MethodChannelHandler(
      binaryMessenger: messenger,
      diagnosticsSettings: diagnosticsSettings,
      requestRecorder: requestRecorder,
      logFileSink: logFileSink
    )
    self.methodChannelHandler = methodHandler
    methodHandler.keyboardDiagnostics = KeyboardInputDiagnostics(
      flutterWindow: self
    )

    let shortcut = ShortcutHandler(
      methodChannelHandler: methodHandler,
      requestRecorder: requestRecorder
    )
    self.shortcutHandler = shortcut

    methodHandler.onRegisterShortcut = { [weak shortcut] in
      shortcut?.registerShortcut()
    }

    methodHandler.onBringToForeground = {
      (NSApp.delegate as? AppDelegate)?.showMainWindow()
    }

    methodHandler.onReplaceText = { [weak shortcut] text, completion in
      // The completion is wired to a FlutterResult, so every path must reply
      // or the awaiting Dart future never settles.
      guard let shortcut = shortcut else {
        completion(false)
        return
      }
      shortcut.replaceTextInOriginalApp(text, completion: completion)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  /// Fills the window with Flutter, and connects both.
  private func makePage() -> FlutterViewController {
    NSApp.appearance = LastTheme.appearance()

    let page = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = page
    self.setFrame(windowFrame, display: true)
    WindowDragShield.cover(page.view)
    ground = WindowGround(of: self) { [weak page] in page?.backgroundColor = $0 }
    // Flutter says when the first frame is there. A slow start shows the empty
    // page rather than no window.
    fader.hold(atMost: 1)

    let dragger = WindowDragger(window: self) { [weak page] in page?.mouseUp(with: $0) }
    self.dragger = dragger
    windowChannel = WindowChannel(
      messenger: page.engine.binaryMessenger,
      dragger: dragger,
      fader: fader
    )
    return page
  }
}
