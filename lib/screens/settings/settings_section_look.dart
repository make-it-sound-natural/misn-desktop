import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// How a section of Settings looks, in the list of sections and on its page.
extension SettingsSectionLook on SettingsSectionId {
  /// Its name.
  String titleIn(AppLocalizations l10n) => switch (this) {
    SettingsSectionId.account => l10n.misnManage,
    SettingsSectionId.aiProvider => l10n.apiProvider,
    SettingsSectionId.appearance => l10n.appearance,
    SettingsSectionId.writing => l10n.settingsNavWriting,
    SettingsSectionId.language => l10n.settingsNavLanguage,
    SettingsSectionId.shortcuts => l10n.settingsNavShortcuts,
    SettingsSectionId.permissions => l10n.permissions,
    SettingsSectionId.updates => l10n.updates,
    SettingsSectionId.advanced => l10n.advancedSettings,
    SettingsSectionId.about => l10n.settingsNavAbout,
  };

  /// What it is about. The [version] of the app stands on its updates page.
  String noteIn(AppLocalizations l10n, {String? version}) => switch (this) {
    SettingsSectionId.account => l10n.misnPrivacyNote,
    SettingsSectionId.aiProvider => l10n.aiProviderSectionDescription,
    SettingsSectionId.appearance => l10n.appearanceSectionDescription,
    SettingsSectionId.writing => l10n.writingSectionDescription,
    SettingsSectionId.language => l10n.languageSectionDescription,
    SettingsSectionId.shortcuts => l10n.shortcutsSectionDescription,
    SettingsSectionId.permissions => l10n.permissionsSectionDescription,
    // An empty line keeps the room until the version is known.
    SettingsSectionId.updates => switch (version) {
      null || AppVersion.unknown => '',
      _ => l10n.versionLabel(version),
    },
    SettingsSectionId.advanced => l10n.advancedSectionDescription,
    SettingsSectionId.about => l10n.aboutSectionDescription,
  };

  /// The colour of its controls and of its dialogs.
  AppHue hueIn(AppPalette palette) => switch (this) {
    SettingsSectionId.account ||
    SettingsSectionId.aiProvider ||
    SettingsSectionId.permissions => palette.blue,
    SettingsSectionId.appearance ||
    SettingsSectionId.advanced => palette.orange,
    SettingsSectionId.language || SettingsSectionId.updates => palette.green,
    SettingsSectionId.shortcuts || SettingsSectionId.about => palette.purple,
    // Colours mean styles on this page, so its other controls have none.
    SettingsSectionId.writing => palette.neutral,
  };
}
