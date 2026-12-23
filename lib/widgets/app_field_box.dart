import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';

/// A text field of a dialog with its name inside the box.
///
/// The line below the box is always there, also when it is empty. It says what
/// belongs into the field or what is wrong with it, and nothing moves when
/// that changes.
class AppFieldBox extends StatelessWidget {
  /// Creates a field for the text of [controller].
  const AppFieldBox({
    required this.label,
    required this.controller,
    super.key,
    this.focusNode,
    this.hint,
    this.note,
    this.error,
    this.errorKey,
    this.alert,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.lines = 1,
    this.onChanged,
    this.onSubmitted,
  });

  /// Name of the field.
  final String label;

  /// The text.
  final TextEditingController controller;

  /// Focus node, for forms that send the focus to the first wrong field.
  final FocusNode? focusNode;

  /// An example that stands in the empty field.
  final String? hint;

  /// The line below the field.
  final String? note;

  /// What is wrong. It stands in the line below and turns the field red.
  final String? error;

  /// The key of the line below as long as it says what is wrong.
  final Key? errorKey;

  /// Why the field cannot be used now. It stands in the line below in pink.
  final String? alert;

  /// Whether dots stand for the letters.
  final bool obscureText;

  /// Whether the field can be used.
  final bool enabled;

  /// Whether the field takes the focus when the dialog opens.
  final bool autofocus;

  /// How many lines the field shows. A longer text scrolls.
  final int lines;

  /// Is told about every change of the text.
  final ValueChanged<String>? onChanged;

  /// Is told about Enter in a field with one line. The focus stays there.
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    final alert = this.alert;
    final palette = AppPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFieldFrame(
          isEnabled: enabled,
          isWrong: error != null,
          showsPointer: true,
          child: Stack(
            children: [
              Semantics(
                label: label,
                hint: error ?? alert ?? note,
                child: _Input(this),
              ),
              PositionedDirectional(
                start: _inset,
                end: _inset,
                top: _labelTop,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Text(
                      label,
                      style: _labelStyleOf(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        AppFieldNote(
          key: error == null ? null : errorKey,
          text: error ?? alert ?? note,
          color: error != null
              ? palette.red.ink
              : alert != null
              ? palette.pink.ink
              : null,
          isNews: error != null,
        ),
      ],
    );
  }

  static const double _inset = 20;
  static const double _labelTop = 10;

  static TextStyle _labelStyleOf(BuildContext context) => AppTextStyles.smallOf(
    context,
  ).copyWith(fontWeight: FontWeight.w500, height: 1.4);
}

/// The text field. It covers the whole box, so a click on the name works too.
class _Input extends StatelessWidget {
  const _Input(this.box);

  final AppFieldBox box;

  static const double _cursorWidth = 1;

  /// Flutter keeps the end of a line free for the cursor, on the right also
  /// when the text runs from right to left. That is a part of the space there.
  static const double _cursorRoom = _cursorWidth + 1;

  /// Space between the edge of the box and the line with the text.
  EdgeInsets _paddingOf(BuildContext context, TextStyle style) {
    const above = 1.0;
    const below = 9.0;
    final label = AppFieldBox._labelStyleOf(context);
    final top = AppFieldBox._labelTop + label.fontSize! * label.height! + above;
    // A single line stands in the middle of a certain height.
    final height = 18 + 16 * AppTextStyles.scaleOf(context);
    final line = style.fontSize! * style.height!;
    final spare = box.lines == 1
        ? math.max<double>(0, height - above - below - line) / 2
        : 0;
    return EdgeInsets.fromLTRB(
      AppFieldBox._inset,
      top + spare,
      AppFieldBox._inset - _cursorRoom,
      below + spare,
    );
  }

  /// What somebody types runs the way its letters do.
  TextDirection? _directionOf(String text) {
    if (text.isEmpty) return null;
    return readingDirectionOf(text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final style = AppTextStyles.sayOf(context);
    final hint = box.hint;
    return ValueListenableBuilder(
      valueListenable: box.controller,
      builder: (context, value, _) => TextField(
        controller: box.controller,
        focusNode: box.focusNode,
        enabled: box.enabled,
        autofocus: box.autofocus,
        obscureText: box.obscureText,
        autocorrect: false,
        enableSuggestions: false,
        minLines: box.lines,
        maxLines: box.lines,
        style: style.copyWith(color: box.enabled ? palette.ink : palette.dim),
        textDirection: _directionOf(value.text),
        cursorWidth: _cursorWidth,
        // As high as the letters. macOS adds two points.
        cursorHeight: style.fontSize! * 1.22 - 2,
        decoration: InputDecoration(
          hint: hint == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: _cursorRoom),
                  child: Text(
                    hint,
                    style: style.copyWith(color: palette.dim),
                    maxLines: box.lines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          contentPadding: _paddingOf(context, style),
        ),
        // The name above and the line below come into view with the text.
        scrollPadding: EdgeInsets.all(40 * AppTextStyles.scaleOf(context)),
        onChanged: box.onChanged,
        onEditingComplete: box.controller.clearComposing,
        onSubmitted: box.onSubmitted,
      ),
    );
  }
}
