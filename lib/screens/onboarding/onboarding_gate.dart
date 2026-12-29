import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_screen.dart';
import 'package:make_it_sound_natural/screens/permission_confirmation.dart';
import 'package:make_it_sound_natural/screens/screen_recording_guide.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/services/permission_guide.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Decides whether to show first-run onboarding or the main app.
class OnboardingGate extends StatefulWidget {
  /// Creates an onboarding gate.
  const OnboardingGate({super.key, OnboardingService? service})
    : _service = service;

  final OnboardingService? _service;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  late final OnboardingService _service =
      widget._service ?? OnboardingService();
  final _shortcutService = ShortcutService();
  final _settingsService = SettingsService();
  final Logger _log = getLogger('OnboardingGate');
  OnboardingSetupState _state = const OnboardingSetupState.initial();
  AccessibilityContextMode _accessibilityContextMode =
      AccessibilityContextMode.field;
  ScreenshotContextMode _screenshotContextMode = ScreenshotContextMode.off;
  ScreenRecordingPermissionStatus? _screenshotPermissionStatus;
  bool _showOnboarding = false;
  bool _loaded = false;

  /// What this start has found after the way to System Settings, until the
  /// first page is left.
  PermissionReturn? _back;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Screen Recording may have come while the user was away. This widget is
    // there for as long as the app is, whatever page lies over it.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // Whoever is back here is not restarted from System Settings. Before
        // the start has asked, this is the way that has led to it.
        if (_loaded) unawaited(PermissionTrip.end());
        unawaited(_shortcutService.turnOnWaitingScreenshotContext());
      },
    );
    // The window comes up with the first real page, not with an empty one.
    WidgetsBinding.instance.deferFirstFrame();
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// What cannot be read keeps its first value.
  Future<void> _load() async {
    try {
      final permission = await PermissionTrip.take();
      _showOnboarding = await _service.shouldShowOnboarding();
      if (_showOnboarding) await _loadProgress();
      if (permission != null) _back = await _lookAfter(permission);
    } on Exception catch (error) {
      _log.warning('Setup progress could not be read', error);
    } finally {
      if (mounted) setState(() => _loaded = true);
      WidgetsBinding.instance.allowFirstFrame();
    }
  }

  Future<void> _loadProgress() async {
    _state = await _service.loadState();
    _accessibilityContextMode = await _settingsService
        .getAccessibilityContextMode();
    // A resumed step shows the saved choice with its current permission.
    final screenshotContext = await _shortcutService
        .restoreScreenshotContextMode(_settingsService);
    if (screenshotContext == null) return;
    _screenshotContextMode = screenshotContext.mode;
    _screenshotPermissionStatus = screenshotContext.status;
  }

  Future<PermissionReturn> _lookAfter(GuidedPermission permission) async => (
    permission: permission,
    hasAccessibility: await _shortcutService.checkAccessibilityPermissions(),
    // Every mode but Off asks macOS the same.
    hasScreenRecording:
        await _shortcutService.checkScreenRecordingPermission(
          ScreenshotContextMode.activeApplication,
        ) ==
        ScreenRecordingPermissionStatus.granted,
  );

  /// Progress that cannot be stored does not stop the user. The next launch
  /// goes on from an earlier step then.
  Future<void> _store(Future<void> progress) async {
    try {
      await progress;
    } on Exception catch (error) {
      _log.warning('Setup progress could not be stored', error);
    }
  }

  /// Whoever has not chosen a route yet goes on with MISN.
  Future<void> _complete() async {
    final account = _shortcutService.account;
    if (account?.mode == ProcessingMode.undecided) await account?.useHosted();
    await _store(_service.markCompleted());
    if (!mounted) return;
    setState(() {
      _showOnboarding = false;
      _back = null;
    });
  }

  Future<ScreenRecordingPermissionStatus> _chooseScreenshotContextMode(
    ScreenshotContextMode mode,
  ) async {
    if (mode == ScreenshotContextMode.off) {
      await _saveScreenshotContextMode(
        mode,
        ScreenRecordingPermissionStatus.granted,
      );
      return ScreenRecordingPermissionStatus.granted;
    }

    // Saved first: macOS may ask to relaunch the app, and the next launch
    // turns the pending mode on once permission is granted.
    await _shortcutService.setWaitingScreenshotContextMode(
      _settingsService,
      mode,
    );
    final status = await _shortcutService.checkScreenRecordingPermission(mode);
    await _saveScreenshotContextMode(mode, status);
    // The permission can come while System Settings opens, before the page
    // knows that the mode waits. So it looks once more afterwards.
    return status.isPending ? _openScreenRecordingSettings(mode) : status;
  }

  /// Checks Screen Recording without prompting and turns the pending mode on
  /// once it is granted.
  Future<ScreenRecordingPermissionStatus> _recheckScreenshotContextMode(
    ScreenshotContextMode mode,
  ) async {
    final status = await _shortcutService.checkScreenRecordingPermission(mode);
    await _saveScreenshotContextMode(mode, status);
    return status;
  }

  /// Opens Screen Recording in System Settings with the helper Settings
  /// shows, then checks again.
  Future<ScreenRecordingPermissionStatus> _openScreenRecordingSettings(
    ScreenshotContextMode mode,
  ) async {
    if (mounted) {
      await openScreenRecordingGuide(
        context,
        subject: GuidedPermission.screenRecording,
      );
    }
    return _recheckScreenshotContextMode(mode);
  }

  Future<void> _saveScreenshotContextMode(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) => _shortcutService.keepScreenshotContextMode(
    _settingsService,
    mode,
    status,
  );

  /// True only when macOS has given the permission already. Otherwise the
  /// user gets it in System Settings, and the step looks for it on return.
  Future<bool> _grantAccessibility() async {
    final l10n = AppLocalizations.of(context)!;
    final grant = await _shortcutService.grantAccessibility(l10n);
    if (grant == PermissionGrant.notOpened && mounted) {
      showAppToast(
        context,
        l10n.openAccessibilitySettings,
        kind: AppToastKind.error,
        subject: OnboardingScreen,
      );
    }
    return grant == PermissionGrant.granted;
  }

  Future<void> _chooseAccessibilityContextMode(
    AccessibilityContextMode mode,
  ) async {
    // It throws when native does not take the mode. Then nothing is saved.
    await _shortcutService.setAccessibilityContextMode(mode);
    await _settingsService.setAccessibilityContextMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Scaffold();
    if (!_showOnboarding) return HomeScreen(back: _back);

    return PermissionConfirmation(
      back: _back,
      child: _buildOnboarding(),
    );
  }

  Widget _buildOnboarding() {
    return OnboardingScreen(
      initialState: _state,
      initialAccessibilityContextMode: _accessibilityContextMode,
      initialScreenshotContextMode: _screenshotContextMode,
      initialScreenshotPermissionStatus: _screenshotPermissionStatus,
      onStateChanged: (state) => unawaited(_store(_service.saveState(state))),
      onCompleted: () => unawaited(_complete()),
      checkAccessibility: _shortcutService.checkAccessibilityPermissions,
      requestAccessibility: _grantAccessibility,
      onScreenshotContextSelected: _chooseScreenshotContextMode,
      recheckScreenshotContext: _recheckScreenshotContextMode,
      openScreenRecordingSettings: _openScreenRecordingSettings,
      screenshotContextTurnedOn:
          _shortcutService.screenshotContextTurnedOnStream,
      accessibilityGranted: _shortcutService.accessibilityGrantedStream,
      onScreenshotWaitingDropped: () => unawaited(
        _store(
          _shortcutService.setWaitingScreenshotContextMode(
            _settingsService,
            null,
          ),
        ),
      ),
      onScreenshotContextOff: () => unawaited(
        _store(
          _saveScreenshotContextMode(
            ScreenshotContextMode.off,
            ScreenRecordingPermissionStatus.granted,
          ),
        ),
      ),
      onAccessibilitySkipped: () => unawaited(
        _shortcutService.closePermissionGuide(GuidedPermission.accessibility),
      ),
      onAccessibilityContextSelected: _chooseAccessibilityContextMode,
      account: _shortcutService.account,
    );
  }
}
