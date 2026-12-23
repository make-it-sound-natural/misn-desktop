import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';

/// Something is missing (pink) or was refused (red), with the buttons that
/// help.
class AppNote extends StatelessWidget {
  /// Creates a note in the colours of [hue].
  const AppNote({
    required this.message,
    required this.hue,
    super.key,
    this.title,
    this.actions = const [],
    this.sign,
  });

  /// What it is about, in a few words.
  final String? title;

  /// What has happened and what helps.
  final String message;

  /// Its colour. Screen readers read a red note out as soon as it appears.
  final AppHue hue;

  /// The buttons that help. They stand below the words when there is too
  /// little room beside them.
  final List<Widget> actions;

  /// What the mark before the words shows. Null leaves it out.
  final AppMarkPose? sign;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.bodyOf(context).copyWith(color: hue.ink);
    return AppLiveRegion.alert(
      message: hue == AppPalette.of(context).red
          ? [?title, message].join('\n')
          : null,
      child: AppHueScope(
        hue: hue,
        ground: AppGround.tint,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 16, 14),
          decoration: BoxDecoration(
            color: hue.field,
            borderRadius: BorderRadius.circular(20),
          ),
          child: AppWrappingRow(
            leading: switch (sign) {
              final pose? => _NoteSign(pose: pose, hue: hue),
              null => null,
            },
            leadingGap: 18,
            words: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title case final title?)
                  AppParagraph(
                    title,
                    style: style.copyWith(fontWeight: FontWeight.w500),
                  ),
                AppParagraph(message, style: style),
              ],
            ),
            minWordsWidth: 250 * AppTextStyles.scaleOf(context),
            spacing: 18,
            runSpacing: 12,
            trailing: actions,
          ),
        ),
      ),
    );
  }
}

/// The mark stands a little further out than the words of a note without one,
/// because a round shape seems to stand further in than it does.
class _NoteSign extends StatelessWidget {
  const _NoteSign({required this.pose, required this.hue});

  final AppMarkPose pose;
  final AppHue hue;

  static const double _size = 40;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size - 4,
      height: _size,
      child: OverflowBox(
        alignment: AlignmentDirectional.centerEnd,
        minWidth: _size,
        maxWidth: _size,
        child: AppStateSign(pose: pose, hue: hue, size: _size),
      ),
    );
  }
}
