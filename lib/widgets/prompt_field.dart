import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/theme/app_cursor.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/text_field_margin.dart';

/// The box for a long text that scrolls inside of it.
///
/// While it scrolls, the text runs to the edge of the box.
class PromptField extends StatelessWidget {
  /// Creates a box for the text of [controller].
  const PromptField({
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.hint,
    super.key,
    this.direction,
  });

  /// The text.
  final TextEditingController controller;

  /// Focus node of the text.
  final FocusNode focusNode;

  /// Name of the text for screen readers.
  final String label;

  /// Stands in the empty box.
  final String hint;

  /// The direction of the text, by default that of the app.
  final TextDirection? direction;

  static const double _radius = 22;

  /// Space between the text and the edge of the box.
  static const _margin = EdgeInsets.fromLTRB(20, 16, 20 - AppCursor.room, 16);

  @override
  Widget build(BuildContext context) {
    final fontSize = AppearanceScope.maybePreferencesOf(context).editorFontSize;
    final style = AppTextStyles.bodyOf(
      context,
    ).copyWith(fontSize: fontSize, height: 1.5);
    return AppFieldFrame(
      radius: _radius,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: TextFieldMargin(
          margin: _margin,
          scrollbarInset: 6,
          child: Semantics(
            label: label,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              textDirection: direction,
              style: style,
              cursorWidth: AppCursor.width,
              cursorHeight: AppCursor.heightFor(fontSize),
              clipBehavior: Clip.none,
              decoration: InputDecoration(
                contentPadding: _margin,
                hintText: hint,
                hintStyle: style.copyWith(color: AppPalette.of(context).dim),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
