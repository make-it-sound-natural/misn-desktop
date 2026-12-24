import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';

/// The quiet words below a title. Their lines never get so long that the eye
/// loses its way back to the next one.
class AppSettingsNote extends StatelessWidget {
  /// Creates a note that shows [child], a text.
  const AppSettingsNote({required this.child, super.key});

  /// The text. It takes its style from the note.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.dimOf(context);
    return Align(
      alignment: AlignmentDirectional.topStart,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 46 * style.fontSize!),
        child: DefaultTextStyle.merge(style: style, child: child),
      ),
    );
  }
}

/// One setting: what it is, and the control that changes it.
///
/// The control stands at the end of the row, or below the words when there is
/// too little room for both. A row with [onTap] is a link: it takes a click
/// anywhere between its two sides.
class AppSettingsRow extends StatelessWidget {
  /// Creates a settings row.
  const AppSettingsRow({
    required this.title,
    super.key,
    this.leading,
    this.subtitle,
    this.subtitleWidget,
    this.longestSubtitle,
    this.trailing,
    this.trailingWidth,
    this.onTap,
    this.isWide = false,
    this.isLive = false,
  });

  /// A sign before the words.
  final Widget? leading;

  /// Row title.
  final String title;

  /// Optional row subtitle.
  final String? subtitle;

  /// Rich subtitle, used when parts of the line carry their own style.
  /// Wins over [subtitle].
  final Widget? subtitleWidget;

  /// What the subtitle can turn into when it needs the most room. The row
  /// keeps this room free from the start, so nothing moves when it comes.
  /// It is never shown.
  final Widget? longestSubtitle;

  /// Optional trailing control.
  final Widget? trailing;

  /// Width of the control beside the words. Below them it is as wide as the
  /// row. Null leaves it its own width in both places.
  final double? trailingWidth;

  /// Optional row tap action.
  final VoidCallback? onTap;

  /// Whether the control always stands below the words, as wide as the row.
  final bool isWide;

  /// Whether screen readers say the words again when they change, for a row
  /// that shows how something goes on.
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    if (onTap case final onTap?) return _LinkRow(this, onTap: onTap);
    final subtitle = this.subtitle;
    final below =
        subtitleWidget ?? (subtitle == null ? null : AppParagraph(subtitle));
    final words = _RowWords(title: title, below: below);
    final longest = longestSubtitle;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: AppWrappingRow(
        leading: leading,
        leadingGap: 18,
        words: isLive
            ? AppLiveRegion.status(
                message: [title, ?subtitle].join('\n'),
                child: words,
              )
            : words,
        minWordsWidth: 230 * AppTextStyles.scaleOf(context),
        spacing: 32,
        runSpacing: 14,
        trailing: [?trailing],
        trailingWidth: trailingWidth,
        isWide: isWide,
        longestWords: longest == null
            ? null
            : IndexedStack(
                index: null,
                children: [_RowWords(title: title, below: longest)],
              ),
      ),
    );
  }
}

/// The title of a row and the note below it.
class _RowWords extends StatelessWidget {
  const _RowWords({required this.title, required this.below});

  final String title;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      AppParagraph(title, style: AppTextStyles.rowTitleOf(context)),
      if (below case final below?) ...[
        const SizedBox(height: 2),
        AppSettingsNote(child: below),
      ],
    ],
  );
}

/// A row that is a link. It takes the colour of the page under the pointer.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.row, {required this.onTap});

  final AppSettingsRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hue = AppHueScope.of(context);
    final ink = AppPalette.of(context).ink;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Padding(
          // The focus ring keeps clear of the hairlines.
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: AppOverhang(
            child: AppTap(
              onTap: onTap,
              radius: 16,
              builder: (context, state) => TweenAnimationBuilder(
                tween: ColorTween(
                  end: state.isPressed
                      ? hue.solid
                      : state.isHovered
                      ? hue.ink
                      : ink,
                ),
                duration: AppMotion.of(context, AppMotion.fast),
                builder: (context, color, _) => _LinkWords(row, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The words of a link and the signs beside them, in one [color].
class _LinkWords extends StatelessWidget {
  const _LinkWords(this.row, {required this.color});

  final AppSettingsRow row;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: AppOverhang.reach,
          // The sign itself ends at the edge, not the room around it.
          end: AppOverhang.reach - (row.trailing == null ? 0 : 2),
        ),
        child: IconTheme.merge(
          data: IconThemeData(color: color, size: 18),
          child: Row(
            spacing: 16,
            children: [
              ?row.leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppParagraph(
                      row.title,
                      style: AppTextStyles.strongOf(
                        context,
                      ).copyWith(color: color),
                    ),
                    if (row.subtitle case final subtitle?)
                      AppParagraph(
                        subtitle,
                        style: AppTextStyles.dimOf(context),
                      ),
                  ],
                ),
              ),
              ?row.trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// The hairline between two rows.
class AppSettingsDivider extends StatelessWidget {
  /// Creates a settings row divider.
  const AppSettingsDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: AppPalette.of(context).line);
}
