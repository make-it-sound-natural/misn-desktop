import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_animated_rows.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';
import 'package:make_it_sound_natural/widgets/target_profile_delete_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_editor_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_picker_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_row.dart';

/// Settings section for the target language or dialect.
class LanguageSettingsSection extends StatefulWidget {
  /// Creates the language settings section widget.
  const LanguageSettingsSection({super.key});

  @override
  State<LanguageSettingsSection> createState() =>
      _LanguageSettingsSectionState();
}

class _LanguageSettingsSectionState extends State<LanguageSettingsSection> {
  final _service = TargetProfileService();
  final _shortcutService = ShortcutService();

  /// All profiles, or null until they are loaded.
  List<TargetProfile>? _profiles;
  TargetProfile? _chosen;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_shortcutService.account?.hosted ?? false) return;
    final chosen = await _service.getSelectedProfile();
    final profiles = await _service.getAllProfiles();
    if (!mounted) return;
    setState(() {
      _chosen = chosen;
      // The own ones come first.
      _profiles = [
        ...profiles.where((profile) => profile.isCustom),
        ...profiles.where((profile) => profile.isBuiltIn),
      ];
    });
  }

  /// Rewrites aim at [profile] from now on, also when the page is gone before
  /// it is saved.
  Future<void> _use(TargetProfile profile, {bool isReset = false}) async {
    await _service.selectProfile(profile.id);
    await _load();
    await _shortcutService.setTargetProfile(profile, selectionRequired: false);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    showAppToast(
      context,
      isReset ? l10n.targetProfileDeletedAndReset : l10n.targetProfileSaved,
      kind: AppToastKind.success,
    );
  }

  Future<void> _find() async {
    final before = _chosen;
    final picked = await showAppDialog<TargetProfile>(
      context: context,
      builder: (context) => TargetProfilePickerDialog(
        service: _service,
        currentProfile: before,
        onChanged: () => unawaited(_load()),
      ),
    );
    if (picked == null) return;
    final wasDeleted =
        before != null && await _service.getProfileById(before.id) == null;
    await _use(picked, isReset: wasDeleted);
  }

  Future<void> _add() async {
    final created = await showTargetProfileEditor(
      context: context,
      service: _service,
    );
    if (created != null) await _use(created);
  }

  Future<void> _edit(TargetProfile profile) async {
    final saved = await showTargetProfileEditor(
      context: context,
      service: _service,
      profile: profile,
    );
    if (saved == null) return;
    if (saved.id == _chosen?.id) return _use(saved);
    await _load();
    if (!mounted) return;
    showAppToast(
      context,
      AppLocalizations.of(context)!.targetProfileSaved,
      kind: AppToastKind.success,
    );
  }

  Future<void> _delete(TargetProfile profile) async {
    final result = await askToDeleteTargetProfile(
      context: context,
      service: _service,
      profile: profile,
    );
    if (result == null) return;
    if (result.fallbackProfile case final fallback?) {
      return _use(fallback, isReset: true);
    }
    await _load();
    if (!mounted) return;
    showAppToast(
      context,
      AppLocalizations.of(context)!.targetProfileDeleted,
      kind: AppToastKind.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_shortcutService.account?.hosted ?? false) {
      return AppParagraph(AppLocalizations.of(context)!.misnOwnOnly);
    }
    final profiles = _profiles;
    if (profiles == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final chosen = _chosen;
    return AppSettingsRows(
      children: [
        AppSettingsRow(
          key: const Key('targetProfileSettingsRow'),
          title: l10n.targetLanguage,
          subtitle: l10n.targetLanguageHelper,
          trailing: chosen == null
              ? null
              : NameText(
                  chosen.name,
                  style: AppTextStyles.groupTitleOf(context),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _Actions(
                onFind: () => unawaited(_find()),
                onAdd: () => unawaited(_add()),
              ),
              AppOverhang(
                child: AppAnimatedRows(
                  items: profiles,
                  idOf: (profile) => profile.id,
                  itemBuilder: (context, profile) => TargetProfileRow(
                    profile: profile,
                    isChosen: profile.id == chosen?.id,
                    onChoose: (profile) => unawaited(_use(profile)),
                    onEdit: (profile) => unawaited(_edit(profile)),
                    onDelete: (profile) => unawaited(_delete(profile)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.onFind, required this.onAdd});

  final VoidCallback onFind;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton(
          key: const Key('targetProfilePickerButton'),
          onPressed: onFind,
          child: AppButtonLabel(icon: AppIcons.search, text: l10n.findTarget),
        ),
        OutlinedButton(
          key: const Key('newTargetProfileButton'),
          onPressed: onAdd,
          child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addCustom),
        ),
      ],
    );
  }
}
