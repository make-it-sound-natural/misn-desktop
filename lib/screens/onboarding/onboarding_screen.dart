import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_access_controller.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_access_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_context_controller.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_context_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_done_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_intro_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_layout.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_nearby_text_option.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_picture.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_screenshot_context_choice.dart';
import 'package:make_it_sound_natural/utils/double_click_guard.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// First-run setup flow shown before the main window.
class OnboardingScreen extends StatefulWidget {
  /// Creates the onboarding shell.
  const OnboardingScreen({
    required this.initialState,
    required this.initialAccessibilityContextMode,
    required this.initialScreenshotContextMode,
    required this.onStateChanged,
    required this.onCompleted,
    required this.checkAccessibility,
    required this.requestAccessibility,
    required this.onScreenshotContextSelected,
    required this.recheckScreenshotContext,
    required this.openScreenRecordingSettings,
    required this.onAccessibilityContextSelected,
    this.initialScreenshotPermissionStatus,
    this.screenshotContextTurnedOn,
    this.onScreenshotContextOff,
    this.onAccessibilitySkipped,
    super.key,
  });

  /// Initial persisted state.
  final OnboardingSetupState initialState;

  /// Persisted App context mode; the nearby text switch starts from it.
  final AccessibilityContextMode initialAccessibilityContextMode;

  /// Saved Screenshot context mode, pending or active; a resumed step starts
  /// from it.
  final ScreenshotContextMode initialScreenshotContextMode;

  /// Current Screen Recording status for [initialScreenshotContextMode], or
  /// null when that mode is off.
  final ScreenRecordingPermissionStatus? initialScreenshotPermissionStatus;

  /// Called whenever progress changes.
  final ValueChanged<OnboardingSetupState> onStateChanged;

  /// Called when setup is finished.
  final VoidCallback onCompleted;

  /// Checks Accessibility permission without prompting.
  final Future<bool> Function() checkAccessibility;

  /// Requests Accessibility permission after a user action.
  final Future<bool> Function() requestAccessibility;

  /// Saves the Screenshot context mode on Continue and Skip. A non-Off mode
  /// asks for Screen Recording; Off takes back a mode saved earlier.
  final ScreenshotContextPermissionAction onScreenshotContextSelected;

  /// Checks Screen Recording again without prompting.
  final ScreenshotContextPermissionAction recheckScreenshotContext;

  /// Opens Screen Recording in System Settings, then checks it again.
  final ScreenshotContextPermissionAction openScreenRecordingSettings;

  /// Emits the Screenshot context mode that has turned on while it waited for
  /// Screen Recording.
  final Stream<ScreenshotContextMode>? screenshotContextTurnedOn;

  /// Called as soon as the user chooses Off, before Continue: a mode saved
  /// earlier must not turn on any more.
  final VoidCallback? onScreenshotContextOff;

  /// Called when the user skips Accessibility.
  final VoidCallback? onAccessibilitySkipped;

  /// Saves the App context mode when the nearby text switch changes what is
  /// stored: raised to field and nearby text on Continue, lowered back to
  /// field text on Continue with the switch off or on Skip.
  final Future<void> Function(AccessibilityContextMode mode)
  onAccessibilityContextSelected;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  /// How long the user sees that the permission is there before the next step
  /// comes by itself.
  static const Duration _successTime = Duration(milliseconds: 700);

  late OnboardingSetupState _state = widget.initialState;
  late final OnboardingAccessController _access = OnboardingAccessController(
    check: () => widget.checkAccessibility(),
    request: () => widget.requestAccessibility(),
  );
  late final OnboardingContextController _context = OnboardingContextController(
    savedContext: widget.initialAccessibilityContextMode,
    mode: widget.initialScreenshotContextMode,
    status: widget.initialScreenshotPermissionStatus,
    saveContext: (mode) => widget.onAccessibilityContextSelected(mode),
    select: (mode) => widget.onScreenshotContextSelected(mode),
    recheck: (mode) => widget.recheckScreenshotContext(mode),
    openSettings: (mode) => widget.openScreenRecordingSettings(mode),
    turnOff: () => widget.onScreenshotContextOff?.call(),
    onSaved: () => dismissAppToast(subject: OnboardingScreen),
    onSaveFailed: _tellFailure,
  );
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<ScreenshotContextMode>? _turnedOn;

  /// The focus of the main button of every step.
  final List<FocusNode> _mainFocus = [
    for (final step in OnboardingStep.values)
      FocusNode(debugLabel: 'Onboarding ${step.value}'),
  ];

  /// Whether the user has worked with the page. Then the focus goes along to
  /// the next step.
  bool _hasStarted = false;

  /// Leads to the next step once the permission is there.
  Timer? _success;

  bool get _isAccessStep => _state.lastStep == OnboardingStep.accessibility;

  @override
  void initState() {
    super.initState();
    _access.addListener(_onAccess);
    _context.addListener(_onContext);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_isAccessStep) unawaited(_access.welcomeBack());
      },
    );
    _turnedOn = widget.screenshotContextTurnedOn?.listen(_context.turnedOn);
    if (_isAccessStep) unawaited(_access.look());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_turnedOn?.cancel());
    _success?.cancel();
    _access.dispose();
    _context.dispose();
    for (final node in _mainFocus) {
      node.dispose();
    }
    super.dispose();
  }

  void _onAccess() {
    setState(() {});
    if (!_isAccessStep || _access.access != OnboardingAccess.granted) return;
    // What a message says about the missing permission is no longer true.
    dismissAppToast(subject: OnboardingScreen);
    _success = Timer(
      _successTime,
      () => _go(_state.continueFromCurrentStep()),
    );
  }

  /// The permission can come while the mouse is still down on the button. Then
  /// there is nothing left to skip, and the next step comes by itself.
  void _skipAccess() {
    if (_access.access == OnboardingAccess.granted) return;
    widget.onAccessibilitySkipped?.call();
    _go(_state.skipAccessibilityPermission());
  }

  void _onContext() => setState(() {});

  /// It does not stop the user, who can choose again in the settings.
  void _tellFailure() => showAppToast(
    context,
    AppLocalizations.of(context)!.onboardingContextSaveFailed,
    kind: AppToastKind.error,
    subject: OnboardingScreen,
  );

  void _go(OnboardingSetupState next) {
    setState(() => _state = next);
    widget.onStateChanged(next);
    if (_isAccessStep) unawaited(_access.look());
    DoubleClickGuard.screenChanges();
    if (!_hasStarted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mainFocus[next.lastStep.index].requestFocus();
    });
  }

  void _finish() {
    DoubleClickGuard.screenChanges();
    widget.onCompleted();
  }

  /// What a button does.
  VoidCallback _press(VoidCallback action) => () {
    _hasStarted = true;
    action();
  };

  Future<void> _leaveContext(Future<bool> saved) async {
    if (!await saved || !mounted) return;
    _go(
      _context.mode == ScreenshotContextMode.off
          ? _state.skipOptionalScreenshotContext()
          : _state.continueFromCurrentStep(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final step = _state.lastStep;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (hasFocus) => _hasStarted |= hasFocus,
      child: OnboardingLayout(
        step: step,
        picture: OnboardingPicture(
          step: step,
          isOpen: _access.access == OnboardingAccess.granted,
          // One ripple for the text near the field, and one more for every
          // larger kind of screenshot.
          reach: (_context.hasNearbyText ? 1 : 0) + _context.mode.index,
        ),
        page: _buildPage(step),
      ),
    );
  }

  Widget _buildPage(OnboardingStep step) {
    final mainFocus = _mainFocus[step.index];
    return switch (step) {
      OnboardingStep.provider => OnboardingIntroPage(
        mainFocus: mainFocus,
        onContinue: _press(() => _go(_state.continueFromCurrentStep())),
      ),
      OnboardingStep.accessibility => OnboardingAccessPage(
        access: _access.access,
        misses: _access.misses,
        mainFocus: mainFocus,
        onRequest: _press(() => unawaited(_access.request())),
        onCheckAgain: _press(() => unawaited(_access.checkAgain())),
        onSkip: _press(_skipAccess),
      ),
      OnboardingStep.screenshotContext => OnboardingContextPage(
        isAccessSkipped: _state.accessibilitySkipped,
        nearbyText: OnboardingNearbyTextOption(
          value: _context.hasNearbyText,
          onChanged: (isOn) => _context.chooseNearbyText(isOn: isOn),
        ),
        screenshot: OnboardingScreenshotContextChoice(
          selectedMode: _context.mode,
          status: _context.status,
          misses: _context.misses,
          onModeChanged: _context.chooseMode,
          onCheckAgain: _press(() => unawaited(_context.checkAgain())),
          onOpenSettings: _press(() => unawaited(_context.openSettings())),
        ),
        mainFocus: mainFocus,
        onContinue: _press(() => unawaited(_leaveContext(_context.save()))),
        onSkip: _press(() => unawaited(_leaveContext(_context.skip()))),
      ),
      OnboardingStep.done => OnboardingDonePage(
        mainFocus: mainFocus,
        onFinish: _press(_finish),
      ),
    };
  }
}
