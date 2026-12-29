import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:url_launcher/url_launcher.dart';

/// What became of a click on Grant for Accessibility.
enum AccessibilityGrant {
  /// macOS had given the permission already.
  granted,

  /// System Settings has opened its Accessibility list.
  opened,

  /// System Settings did not open.
  notOpened,
}

final Uri _accessibilityList = Uri.parse(
  'x-apple.systempreferences:com.apple.preference.security'
  '?Privacy_Accessibility',
);

/// What Grant does for Accessibility, in Settings and in onboarding.
extension AccessibilityPermissionGuide on ShortcutService {
  /// Unless the permission is there, shows the native helper, from which the
  /// app is pulled into the list, and opens that list in System Settings.
  Future<AccessibilityGrant> grantAccessibility(AppLocalizations l10n) async {
    final isGranted = await requestAccessibilityPermission({
      'title': l10n.onboardingAccessibilityTitle,
      'instruction': l10n.accessibilityGuideInstruction,
      'oldEntry': l10n.accessibilityGuideOldEntry,
      'stillMissing': l10n.accessibilityGuideStillMissing,
      'checkAgain': l10n.checkAgain,
      'granted': l10n.onboardingAccessibilityGranted,
    });
    if (isGranted) return AccessibilityGrant.granted;
    try {
      return await launchUrl(_accessibilityList)
          ? AccessibilityGrant.opened
          : AccessibilityGrant.notOpened;
    } on PlatformException catch (error) {
      getLogger('Permissions').warning('System Settings did not open', error);
      return AccessibilityGrant.notOpened;
    }
  }
}
