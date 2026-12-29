import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// What is known about the Accessibility permission.
enum OnboardingAccess {
  /// macOS has not given it.
  missing,

  /// The user has tried to give it, but it is still missing.
  stillMissing,

  /// macOS has given it.
  granted,
}

/// Finds out whether macOS has given the Accessibility permission.
class OnboardingAccessController extends ChangeNotifier {
  /// Creates the controller. It looks only when it is told to.
  OnboardingAccessController({
    required Future<bool> Function() check,
    required Future<bool> Function() request,
  }) : _check = check,
       _request = request;

  final Future<bool> Function() _check;
  final Future<bool> Function() _request;
  final Logger _log = getLogger('OnboardingScreen');

  OnboardingAccess _access = OnboardingAccess.missing;
  int _misses = 0;
  bool _isRequesting = false;
  bool _isDisposed = false;

  /// What is known.
  OnboardingAccess get access => _access;

  /// How often the user has looked for the permission in vain.
  int get misses => _misses;

  /// Looks for the permission by itself. When it is missing, nothing changes.
  Future<void> look() async {
    if (await _ask(_check)) _show(OnboardingAccess.granted);
  }

  /// Looks for the permission because the user believes that it is there.
  Future<void> checkAgain() async {
    final isGranted = await _ask(_check);
    if (!isGranted) _misses++;
    _show(isGranted ? OnboardingAccess.granted : OnboardingAccess.stillMissing);
  }

  /// Asks for the permission: the helper comes up and System Settings opens.
  /// macOS shows no alert, and the answer comes before the user can give the
  /// permission.
  Future<void> request() async {
    if (_isRequesting) return;
    _isRequesting = true;
    try {
      _show(
        await _ask(_request)
            ? OnboardingAccess.granted
            : OnboardingAccess.stillMissing,
      );
    } finally {
      _isRequesting = false;
    }
  }

  /// The user comes back to the app, perhaps from System Settings.
  Future<void> welcomeBack() =>
      _access == OnboardingAccess.stillMissing ? checkAgain() : look();

  Future<bool> _ask(Future<bool> Function() question) async {
    try {
      return await question();
    } on Exception catch (error) {
      _log.warning('Accessibility permission is unknown', error);
      return false;
    }
  }

  void _show(OnboardingAccess access) {
    // An answer from before the permission came may be late.
    if (_isDisposed || _access == OnboardingAccess.granted) return;
    _access = access;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
