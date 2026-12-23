import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';

/// Space between the text and the edge of its box. Flutter adds two points on
/// the right, for the cursor behind the last letter of a line.
const _margin = EdgeInsets.fromLTRB(20, 16, 18, 16);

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
        child: ScrollbarTheme(
          // The scrollbar stands beside the text, close to the edge of the box.
          data: ScrollbarTheme.of(
            context,
          ).copyWith(crossAxisMargin: 6 - _margin.right),
          child: _MarginOfText(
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
                cursorWidth: 1,
                // As high as the letters. Flutter adds two points on macOS.
                cursorHeight: fontSize * 1.22 - 2,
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
      ),
    );
  }
}

/// Lets the margin of the text field [child] scroll and take clicks as well.
///
/// The field itself scrolls only where its lines are.
class _MarginOfText extends SingleChildRenderObjectWidget {
  const _MarginOfText({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMarginOfText();
}

class _RenderMarginOfText extends RenderProxyBox {
  /// Finds what lies at [position], or in the margin what lies next to it.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final lines = _margin.deflateRect(Offset.zero & size);
    return super.hitTestChildren(
      result,
      position: Offset(
        position.dx.clamp(lines.left, math.max(lines.left, lines.right - 1)),
        position.dy.clamp(lines.top, math.max(lines.top, lines.bottom - 1)),
      ),
    );
  }
}
