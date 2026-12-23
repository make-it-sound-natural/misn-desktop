import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/prompt_field.dart';

/// Edits the instructions for the model.
///
/// Returns the new text, an empty one for the default instructions, or null
/// when nothing changes.
class PromptEditDialog extends StatefulWidget {
  /// Creates the editor for [currentPrompt], which is empty while the app uses
  /// [defaultPrompt].
  const PromptEditDialog({
    required this.currentPrompt,
    required this.defaultPrompt,
    super.key,
  });

  /// The instructions of the user, or an empty text.
  final String currentPrompt;

  /// The instructions that the app brings along.
  final String defaultPrompt;

  @override
  State<PromptEditDialog> createState() => _PromptEditDialogState();
}

class _PromptEditDialogState extends State<PromptEditDialog> {
  late final String _saved = widget.currentPrompt.isEmpty
      ? widget.defaultPrompt
      : widget.currentPrompt;

  /// Its cursor stands before the text at first, see [_onFirstFocus].
  late final _text = TextEditingController.fromValue(
    TextEditingValue(
      text: _saved,
      selection: const TextSelection.collapsed(offset: 0),
    ),
  );
  final _focus = FocusNode(debugLabel: 'Prompt');

  /// Runs while a press beside the dialog may still belong to the double click
  /// that has opened it.
  final _doubleClick = Timer(const Duration(milliseconds: 500), () {});

  late _Facts _facts = _read();

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
    _focus.addListener(_onFirstFocus);
  }

  @override
  void dispose() {
    _doubleClick.cancel();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  _Facts _read() {
    final text = _text.text;
    return (
      isChanged: text != _saved,
      isDefault: text == widget.defaultPrompt,
      direction: text.trim().isEmpty ? null : readingDirectionOf(text),
    );
  }

  /// The text may be long, so a key builds the dialog anew only when something
  /// around the text changes.
  void _onTextChanged() {
    final facts = _read();
    if (facts != _facts) setState(() => _facts = facts);
  }

  /// Puts the cursor behind the text. By then the field has scrolled to its
  /// cursor, so a long text goes on showing its beginning.
  void _onFirstFocus() {
    _focus.removeListener(_onFirstFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    });
  }

  void _reset() => _text.text = widget.defaultPrompt;

  void _save() {
    final text = _text.text.trim();
    final isDefault = text == widget.defaultPrompt.trim();
    Navigator.of(context).pop(isDefault ? '' : text);
  }

  /// A click beside the dialog closes it, but it never loses a changed text.
  void _onPop(bool isClosed, Object? _) {
    if (isClosed || _facts.isChanged || _doubleClick.isActive) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: AppDialogShell(
        title: l10n.promptEditorTitle,
        subtitle: l10n.promptHelperText,
        compact: false,
        scrollsContent: false,
        content: SizedBox(
          height: 280 * AppTextStyles.scaleOf(context),
          child: PromptField(
            controller: _text,
            focusNode: _focus,
            label: l10n.customPrompt,
            hint: l10n.enterPromptHint,
            direction: _facts.direction,
          ),
        ),
        leadingAction: _facts.isDefault
            ? Text(l10n.usingDefault, style: AppTextStyles.dimOf(context))
            : TextButton(
                onPressed: _reset,
                child: AppButtonLabel(
                  icon: AppIcons.undo,
                  text: l10n.resetToDefault,
                ),
              ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: _facts.isChanged ? _save : null,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}

/// What the dialog around the text depends on.
typedef _Facts = ({bool isChanged, bool isDefault, TextDirection? direction});
