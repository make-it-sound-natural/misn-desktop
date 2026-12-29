import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// Saves or checks Screen Recording for a Screenshot context mode.
typedef ScreenshotContextPermissionAction =
    Future<ScreenRecordingPermissionStatus> Function(
      ScreenshotContextMode mode,
    );

/// What the user chooses in the third step, and what macOS says about it.
///
/// It saves one thing after another. While it does, it takes no other choice,
/// so what is saved is what the user sees.
class OnboardingContextController extends ChangeNotifier {
  /// Creates the controller with the choices that are saved already.
  OnboardingContextController({
    required AccessibilityContextMode savedContext,
    required ScreenshotContextMode mode,
    required ScreenRecordingPermissionStatus? status,
    required Future<void> Function(AccessibilityContextMode mode) saveContext,
    required ScreenshotContextPermissionAction select,
    required ScreenshotContextPermissionAction recheck,
    required ScreenshotContextPermissionAction openSettings,
    required VoidCallback turnOff,
    required VoidCallback dropWaiting,
    required VoidCallback onSaved,
    required VoidCallback onSaveFailed,
  }) : _savedContext = savedContext,
       _hasNearbyText = savedContext == AccessibilityContextMode.fieldAndNearby,
       _mode = mode,
       _status = status,
       _saveContext = saveContext,
       _select = select,
       _recheck = recheck,
       _openSettings = openSettings,
       _turnOff = turnOff,
       _dropWaiting = dropWaiting,
       _onSaved = onSaved,
       _onSaveFailed = onSaveFailed;

  final Future<void> Function(AccessibilityContextMode mode) _saveContext;
  final ScreenshotContextPermissionAction _select;
  final ScreenshotContextPermissionAction _recheck;
  final ScreenshotContextPermissionAction _openSettings;
  final VoidCallback _turnOff;
  final VoidCallback _dropWaiting;
  final VoidCallback _onSaved;
  final VoidCallback _onSaveFailed;
  final Logger _log = getLogger('OnboardingScreen');

  AccessibilityContextMode _savedContext;
  bool _hasNearbyText;
  ScreenshotContextMode _mode;
  ScreenRecordingPermissionStatus? _status;
  int _misses = 0;
  bool _isBusy = false;
  bool _isDisposed = false;

  /// Whether the text near the field is sent along.
  bool get hasNearbyText => _hasNearbyText;

  /// Which screenshot is sent along.
  ScreenshotContextMode get mode => _mode;

  /// What macOS says about [mode], or null when it has not been asked.
  ScreenRecordingPermissionStatus? get status => _status;

  /// How often the user has looked for the permission in vain.
  int get misses => _misses;

  /// Chooses whether the text near the field is sent along.
  void chooseNearbyText({required bool isOn}) {
    if (_isBusy) return;
    _hasNearbyText = isOn;
    notifyListeners();
  }

  /// Chooses which screenshot is sent along. Off counts at once, the other
  /// modes once the choices are saved. A mode that waits for the permission
  /// stops waiting with either.
  void chooseMode(ScreenshotContextMode mode) {
    if (_isBusy) return;
    final isWaiting = _status?.isPending ?? false;
    _mode = mode;
    _status = null;
    notifyListeners();
    if (mode == ScreenshotContextMode.off) {
      _turnOff();
    } else if (isWaiting) {
      _dropWaiting();
    }
  }

  /// Shows that [turnedOn], which waited for the permission, is on now.
  void turnedOn(ScreenshotContextMode turnedOn) {
    if (turnedOn != _mode || !(_status?.isPending ?? false)) return;
    _show(ScreenRecordingPermissionStatus.granted);
  }

  /// Saves the choices. Returns whether the user may go on.
  ///
  /// At first a missing permission keeps the user here, who may not know about
  /// it. After that it is all right to go on: the choice waits for the
  /// permission.
  Future<bool> save() => _alone(() async {
    await _saveNearbyText();
    if (_isDisposed) return false;
    final isOff = _mode == ScreenshotContextMode.off;
    final knowsRefusal = switch (_status) {
      ScreenRecordingPermissionStatus.manualGrantRequired ||
      ScreenRecordingPermissionStatus.unsupported => true,
      _ => false,
    };
    final status = await _ask(knowsRefusal ? _recheck : _select);
    if (isOff || knowsRefusal) return true;
    _show(status);
    return status == ScreenRecordingPermissionStatus.granted;
  });

  /// Takes everything back, also what has been saved before. Returns whether
  /// the user may go on.
  Future<bool> skip() => _alone(() async {
    _hasNearbyText = false;
    _mode = ScreenshotContextMode.off;
    _status = null;
    notifyListeners();
    // Asked for before anything is awaited: a look that is running must not
    // turn the screenshot on meanwhile.
    final turningOff = _ask(_select);
    await _saveNearbyText();
    await turningOff;
    return true;
  });

  /// Looks for the permission again.
  Future<void> checkAgain() => _alone(() async {
    final status = await _ask(_recheck);
    if (status.isPending) _misses++;
    _show(status);
    return false;
  });

  /// Helps the user to give the permission in System Settings.
  Future<void> openSettings() => _alone(() async {
    _show(await _ask(_openSettings));
    return false;
  });

  Future<bool> _alone(Future<bool> Function() action) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      return await action();
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _saveNearbyText() async {
    final mode = _hasNearbyText
        ? AccessibilityContextMode.fieldAndNearby
        : _savedContext == AccessibilityContextMode.fieldAndNearby
        ? AccessibilityContextMode.field
        : _savedContext;
    try {
      if (mode != _savedContext) await _saveContext(mode);
      _savedContext = mode;
      if (!_isDisposed) _onSaved();
    } on Exception catch (error) {
      _log.warning('App context could not be saved', error);
      if (!_isDisposed) _onSaveFailed();
    }
  }

  Future<ScreenRecordingPermissionStatus> _ask(
    ScreenshotContextPermissionAction question,
  ) async {
    try {
      return await question(_mode);
    } on Exception catch (error) {
      _log.warning('Screen Recording permission is unknown', error);
      return ScreenRecordingPermissionStatus.manualGrantRequired;
    }
  }

  void _show(ScreenRecordingPermissionStatus status) {
    if (_isDisposed) return;
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
