import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';

/// What a dialog knows about one of its text fields.
class DialogField {
  /// Creates a field that begins with [text].
  DialogField([String? text]) : text = TextEditingController(text: text);

  /// The text.
  final TextEditingController text;

  /// The focus. It goes to the first field with a [problem].
  final FocusNode focus = FocusNode();

  /// Why the text could not be saved, until the user changes it.
  String? problem;

  /// The text without the spaces around it.
  String get value => text.text.trim();

  /// Lets go of the text and the focus.
  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

/// A dialog that saves what the user types into it, a value of the type [V].
///
/// It stays open until that has worked, so nothing typed is lost when it has
/// not. Meanwhile nothing closes it, and it does not save twice.
///
/// Whoever opens it gets the saved value, or null when the user has closed it.
class SavingDialog<V extends Object> extends StatefulWidget {
  /// Creates the dialog.
  const SavingDialog({
    required this.title,
    required this.fields,
    required this.contentBuilder,
    required this.saveLabel,
    required this.onSave,
    super.key,
    this.subtitle,
    this.subtitleWidget,
    this.saveKey,
    this.canSave = true,
  });

  /// Says what the dialog does.
  final String title;

  /// The line below the title.
  final String? subtitle;

  /// Stands there instead of a [subtitle], for example for a name.
  final Widget? subtitleWidget;

  /// The text fields, from top to bottom.
  final List<DialogField> fields;

  /// Builds everything between the title and the buttons. The fields call
  /// `submit` for Enter: it does the same as the main button.
  final List<Widget> Function(VoidCallback submit) contentBuilder;

  /// The words on the main button.
  final String saveLabel;

  /// Finds the main button.
  final Key? saveKey;

  /// Whether there is enough to save.
  final bool canSave;

  /// Saves what stands in the fields, and returns it. When that does not work,
  /// the result is null, and a field has a problem.
  final Future<V?> Function() onSave;

  @override
  State<SavingDialog<V>> createState() => _SavingDialogState<V>();
}

class _SavingDialogState<V extends Object> extends State<SavingDialog<V>> {
  bool _isSaving = false;

  Future<void> _submit() async {
    if (_isSaving || !widget.canSave) return;
    setState(() => _isSaving = true);
    V? saved;
    try {
      saved = await widget.onSave();
    } finally {
      if (mounted && saved == null) _askAgain();
    }
    if (mounted && saved != null) _close(saved);
  }

  /// Closes the dialog, and first the menu that can be open over it.
  void _close(V saved) {
    final dialog = ModalRoute.of(context);
    if (dialog == null || !dialog.isActive) return;
    Navigator.of(context)
      ..popUntil((route) => route == dialog)
      ..pop(saved);
  }

  void _askAgain() {
    setState(() => _isSaving = false);
    for (final field in widget.fields) {
      if (field.problem != null) return field.focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) => AppDialogShell(
    title: widget.title,
    subtitle: widget.subtitle,
    subtitleWidget: widget.subtitleWidget,
    dismissible: !_isSaving,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: widget.contentBuilder(() => unawaited(_submit())),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => unawaited(Navigator.of(context).maybePop()),
        child: Text(AppLocalizations.of(context)!.cancel),
      ),
      FilledButton(
        key: widget.saveKey,
        onPressed: widget.canSave ? () => unawaited(_submit()) : null,
        child: Text(widget.saveLabel),
      ),
    ],
  );
}
