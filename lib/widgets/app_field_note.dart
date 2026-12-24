import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';

/// The line below a field of a dialog. `AppFieldBox` has one already, a select
/// needs its own.
///
/// It takes its room also when it is empty, so nothing moves when it gets a
/// text.
class AppFieldNote extends StatelessWidget {
  /// Creates the line with [text].
  const AppFieldNote({
    super.key,
    this.text,
    this.color,
    this.isNews = false,
  });

  /// A hint, or what is wrong.
  final String? text;

  /// Colour of a text that must not be missed.
  final Color? color;

  /// Whether screen readers read the text when it appears.
  final bool isNews;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    final style = AppTextStyles.smallOf(context);
    final line = style.fontSize! * style.height!;
    return ConstrainedBox(
      constraints: BoxConstraints(
        // Text is laid out in lines of whole points.
        minHeight: math.max(line, line.roundToDouble()) + 8,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 0, 4),
        child: AppLiveRegion.alert(
          message: isNews ? text : null,
          child: text == null
              ? const SizedBox.shrink()
              : AppParagraph(
                  text,
                  style: color == null
                      ? style
                      : style.copyWith(
                          color: color,
                          fontWeight: FontWeight.w500,
                        ),
                ),
        ),
      ),
    );
  }
}
