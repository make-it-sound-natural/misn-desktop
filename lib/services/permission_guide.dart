import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:url_launcher/url_launcher.dart';

/// What became of asking for a permission.
enum PermissionGrant {
  /// macOS had given the permission already.
  granted,

  /// System Settings has opened the list for the permission.
  opened,

  /// System Settings did not open.
  notOpened,

  /// The user has chosen again meanwhile, so it was not opened.
  dropped,
}

final Uri _accessibilityList = Uri.parse(
  'x-apple.systempreferences:com.apple.preference.security'
  '?Privacy_Accessibility',
);

final Uri _screenRecordingList = Uri.parse(
  'x-apple.systempreferences:com.apple.preference.security'
  '?Privacy_ScreenCapture',
);

/// How Settings and onboarding ask for a permission.
///
/// Unless the permission is there, they show the native helper, from which the
/// app is pulled into the list, and open that list in System Settings.
extension PermissionGuide on ShortcutService {
  /// Asks for Accessibility.
  Future<PermissionGrant> grantAccessibility(AppLocalizations l10n) => _grant(
    GuidedPermission.accessibility,
    _accessibilityList,
    {
      ..._commonTexts(l10n),
      'title': l10n.permissionGuideAccessibilityTitle,
      'drag': l10n.permissionGuideDrag,
      'granted': l10n.onboardingAccessibilityGranted,
    },
  );

  /// Asks for Screen Recording. A screenshot mode that waits for it turns on
  /// once it is there. Once [isDropped] answers true, System Settings does not
  /// open any more.
  Future<PermissionGrant> grantScreenRecording(
    AppLocalizations l10n, {
    bool Function()? isDropped,
  }) async {
    final grant = await _grant(
      GuidedPermission.screenRecording,
      _screenRecordingList,
      {
        ..._commonTexts(l10n),
        'title': l10n.permissionGuideScreenRecordingTitle,
        'drag': l10n.permissionGuideDragTop,
        'granted': l10n.screenRecordingGranted,
      },
      isDropped: isDropped,
    );
    // Without a helper, native does not tell of it.
    if (grant == PermissionGrant.granted) {
      await turnOnWaitingScreenshotContext();
    }
    return grant;
  }

  Map<String, String> _commonTexts(AppLocalizations l10n) => {
    'turnOn': l10n.permissionGuideTurnOn,
    'link': l10n.permissionGuideAlreadyOn,
    'oldEntryTitle': l10n.permissionGuideOldEntryTitle,
    'oldEntry': l10n.permissionGuideOldEntry,
  };

  Future<PermissionGrant> _grant(
    GuidedPermission permission,
    Uri list,
    Map<String, String> texts, {
    bool Function()? isDropped,
  }) async {
    bool isOver() => isDropped?.call() ?? false;
    if (await showPermissionGuide(permission, texts)) {
      return PermissionGrant.granted;
    }
    if (isOver()) return PermissionGrant.dropped;
    // Saved first: macOS may restart the app from there.
    await PermissionTrip.begin(permission);
    if (!isOver()) {
      try {
        if (await launchUrl(list)) return PermissionGrant.opened;
      } on PlatformException catch (error) {
        getLogger('Permissions').warning('System Settings did not open', error);
      }
    }
    await PermissionTrip.end();
    return isOver() ? PermissionGrant.dropped : PermissionGrant.notOpened;
  }
}
