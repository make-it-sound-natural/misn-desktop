import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';

/// User-entered custom target profile values.
class TargetProfileDraft {
  /// Creates a custom target profile draft.
  const TargetProfileDraft({
    required this.name,
    required this.instruction,
  });

  /// Visible profile name.
  final String name;

  /// Prompt instruction sent to the LLM.
  final String instruction;
}

/// Lets the user change an own [profile], or make a new one without it.
///
/// Returns the saved profile, or null when the user has cancelled.
Future<TargetProfile?> showTargetProfileEditor({
  required BuildContext context,
  required TargetProfileService service,
  TargetProfile? profile,
}) async {
  final others = await service.getAllProfiles();
  // Enter may come twice before the dialog has the keyboard.
  if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
    return null;
  }
  Future<TargetProfile>? saved;
  await showAppDialog<TargetProfileDraft>(
    context: context,
    builder: (context) => TargetProfileEditorDialog(
      initialProfile: profile,
      takenNames: [
        for (final other in others)
          if (other.id != profile?.id) other.name,
      ],
      onSave: (draft) => saved = profile == null
          ? service.createCustomProfile(
              name: draft.name,
              instruction: draft.instruction,
            )
          : service.updateCustomProfile(
              profile.id,
              name: draft.name,
              instruction: draft.instruction,
            ),
    ),
  );
  return saved;
}

/// Dialog for creating a custom target profile, or for changing one.
class TargetProfileEditorDialog extends StatefulWidget {
  /// Creates a target profile editor dialog.
  const TargetProfileEditorDialog({
    this.initialProfile,
    this.takenNames = const [],
    this.onSave,
    super.key,
  });

  /// Profile to edit. When null, the dialog creates a new profile.
  final TargetProfile? initialProfile;

  /// Names of the other profiles. The dialog accepts none of them.
  final List<String> takenNames;

  /// Saves the values. The dialog waits for it before it closes, so whoever
  /// has opened it from another dialog can close that one in the same moment.
  final Future<void> Function(TargetProfileDraft draft)? onSave;

  @override
  State<TargetProfileEditorDialog> createState() =>
      _TargetProfileEditorDialogState();
}

class _TargetProfileEditorDialogState extends State<TargetProfileEditorDialog> {
  late final _name = TextEditingController(text: widget.initialProfile?.name);
  late final _instruction = TextEditingController(
    text: widget.initialProfile?.instruction,
  );
  final _nameFocus = FocusNode();

  bool _isNameTaken = false;
  bool _isSaving = false;

  bool get _isComplete =>
      _name.text.trim().isNotEmpty && _instruction.text.trim().isNotEmpty;

  bool _hasChanges() =>
      _name.text != (widget.initialProfile?.name ?? '') ||
      _instruction.text != (widget.initialProfile?.instruction ?? '');

  @override
  void dispose() {
    _name.dispose();
    _instruction.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_isComplete || _isSaving) return;
    final draft = TargetProfileDraft(
      name: _name.text.trim(),
      instruction: _instruction.text.trim(),
    );
    if (widget.takenNames.any(
      (taken) => TargetProfileService.isSameName(taken, draft.name),
    )) {
      setState(() => _isNameTaken = true);
      _nameFocus.requestFocus();
      return;
    }
    _isSaving = true;
    try {
      await widget.onSave?.call(draft);
    } finally {
      _isSaving = false;
    }
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    String? noteFor(TextEditingController field) =>
        field.text.trim().isEmpty ? l10n.fieldRequired : null;
    return AppDialogShell(
      title: widget.initialProfile == null
          ? l10n.newTargetProfile
          : l10n.editTargetProfile,
      hasChanges: _hasChanges,
      content: Column(
        spacing: 4,
        children: [
          AppFieldBox(
            key: const Key('targetProfileNameField'),
            label: l10n.targetProfileName,
            controller: _name,
            focusNode: _nameFocus,
            autofocus: true,
            note: noteFor(_name),
            error: _isNameTaken ? l10n.targetProfileNameTaken : null,
            onChanged: (_) => setState(() => _isNameTaken = false),
            onSubmitted: (_) => unawaited(_save()),
          ),
          AppFieldBox(
            key: const Key('targetProfileInstructionField'),
            label: l10n.targetProfileInstruction,
            controller: _instruction,
            note: noteFor(_instruction),
            lines: 3,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _isComplete ? () => unawaited(_save()) : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
