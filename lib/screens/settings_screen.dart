import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/about_section.dart';
import 'package:make_it_sound_natural/screens/settings/advanced_section.dart';
import 'package:make_it_sound_natural/screens/settings/api_provider_section.dart';
import 'package:make_it_sound_natural/screens/settings/appearance_section.dart';
import 'package:make_it_sound_natural/screens/settings/language_section.dart';
import 'package:make_it_sound_natural/screens/settings/permissions_section.dart';
import 'package:make_it_sound_natural/screens/settings/preferences_section.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_look.dart';
import 'package:make_it_sound_natural/screens/settings/settings_sidebar.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/screens/settings/shortcuts_section.dart';
import 'package:make_it_sound_natural/screens/settings/updates_section.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_section_page.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// The settings: the list of sections on the left, one scrolling page on the
/// right.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen widget.
  const SettingsScreen({super.key, this.section});

  /// The open section. Whoever owns it can open another one, and finds here
  /// which one the user has left open.
  final ValueNotifier<SettingsSectionId>? section;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _status = SettingsStatus();
  late final ValueNotifier<SettingsSectionId> _openSection =
      widget.section ?? ValueNotifier(SettingsSectionId.aiProvider);
  bool _hasTurned = false;
  String? _version = UpdateService().cachedSettingsSnapshot?.appVersion.version;

  @override
  void initState() {
    super.initState();
    _openSection.addListener(_turn);
    unawaited(_loadVersion());
    unawaited(_status.refresh());
  }

  @override
  void dispose() {
    _openSection.removeListener(_turn);
    if (widget.section == null) _openSection.dispose();
    _status.dispose();
    super.dispose();
  }

  /// The pages with the version and the update checks find it ready then.
  Future<void> _loadVersion() async {
    final snapshot = await UpdateService().loadSettingsSnapshot();
    if (mounted) setState(() => _version = snapshot.appVersion.version);
  }

  void _turn() => setState(() => _hasTurned = true);

  void _close() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final section = _openSection.value;
    return Scaffold(
      body: SettingsStatusScope(
        status: _status,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tab goes down the list before it enters the page. It would jump
            // from side to side otherwise.
            AppFocusGroup(
              child: SettingsSidebar(
                selected: section,
                onSelected: (section) => _openSection.value = section,
                onClose: _close,
              ),
            ),
            Expanded(
              child: AppToastTarget(
                placement: AppToastPlacement.below,
                child: AppHueScope(
                  hue: section.hueIn(AppPalette.of(context)),
                  ground: AppGround.section,
                  child: AppSettingsPage(
                    // A page starts at its top whenever the section changes.
                    key: ValueKey(section),
                    title: section.titleIn(l10n),
                    note: section.noteIn(l10n, version: _version),
                    isTurned: _hasTurned,
                    children: [_contentOf(section)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _contentOf(SettingsSectionId section) => switch (section) {
    SettingsSectionId.aiProvider => const ApiProviderSection(),
    SettingsSectionId.appearance => const AppearanceSettingsSection(),
    SettingsSectionId.writing => const PreferencesSettingsSection(),
    SettingsSectionId.language => const LanguageSettingsSection(),
    SettingsSectionId.shortcuts => const ShortcutsSettingsSection(),
    SettingsSectionId.permissions => const PermissionsSettingsSection(),
    SettingsSectionId.updates => const UpdatesSettingsSection(),
    SettingsSectionId.advanced => const AdvancedSettingsSection(),
    SettingsSectionId.about => const AboutSettingsSection(),
  };
}
