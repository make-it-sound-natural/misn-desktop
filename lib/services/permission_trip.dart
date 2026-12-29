import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a start that has come back from System Settings finds: the permission
/// that the user went for, and what macOS gives now.
typedef PermissionReturn = ({
  GuidedPermission permission,
  bool hasAccessibility,
  bool hasScreenRecording,
});

/// The way to System Settings for a permission. macOS may restart the app from
/// there, and the next start then opens where the user has come from.
///
/// One saved value tells such a start from any other: the permission, and when
/// the user went. It is there only while the user is away. It goes when they
/// come back to the app or close the helper, and the next start takes it. One
/// that is older than [limit] counts for nothing.
abstract final class PermissionTrip {
  /// Where it is saved.
  static const String key = 'permission_trip';

  /// Long enough to find the list, type a password and remove an old entry. An
  /// app that is quit later has not been restarted from System Settings.
  static const Duration limit = Duration(minutes: 10);

  /// Saves that the user goes to System Settings for [permission].
  static Future<void> begin(GuidedPermission permission) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, [
      permission.name,
      '${DateTime.now().millisecondsSinceEpoch}',
    ]);
  }

  /// Forgets the way: the user is not restarted from there any more.
  static Future<void> end() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  /// The permission that the user has just gone for, or null. Asks once: the
  /// way is forgotten with the answer.
  static Future<GuidedPermission?> take() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(key);
    if (saved == null) return null;
    await prefs.remove(key);
    final [name, started] = saved;
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(int.parse(started)),
    );
    return age < limit ? GuidedPermission.values.byName(name) : null;
  }
}
