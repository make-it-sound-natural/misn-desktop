import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';

/// Rows that belong together, below their title.
class AppSettingsSection extends StatelessWidget {
  /// Creates a settings section.
  const AppSettingsSection({
    required this.title,
    required this.children,
    super.key,
    this.subtitle,
  });

  /// Section title.
  final String title;

  /// Optional section helper text.
  final String? subtitle;

  /// Rows shown inside the section.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppParagraph(title, style: AppTextStyles.groupTitleOf(context)),
        if (subtitle case final subtitle?) ...[
          const SizedBox(height: 4),
          AppSettingsNote(child: AppParagraph(subtitle)),
        ],
        ...children,
      ],
    );
  }
}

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
/// too little room for both. A row with [onTap] is a link: all of it takes a
/// click.
class AppSettingsRow extends StatelessWidget {
  /// Creates a settings row.
  const AppSettingsRow({
    required this.title,
    super.key,
    this.leading,
    this.subtitle,
    this.titleWidget,
    this.subtitleWidget,
    this.trailing,
    this.trailingWidth,
    this.onTap,
    this.minHeight = 0,
    this.isWide = false,
    this.isLive = false,
  });

  /// A sign before the words.
  final Widget? leading;

  /// Row title.
  final String title;

  /// Optional row subtitle.
  final String? subtitle;

  /// Rich title, used when the row mixes fonts (for example a model slug).
  /// Wins over [title], which stays required for semantics.
  final Widget? titleWidget;

  /// Rich subtitle, used when parts of the line carry their own style.
  /// Wins over [subtitle].
  final Widget? subtitleWidget;

  /// Optional trailing control.
  final Widget? trailing;

  /// Width of the control beside the words. Below them it is as wide as the
  /// row. Null leaves it its own width in both places.
  final double? trailingWidth;

  /// Optional row tap action.
  final VoidCallback? onTap;

  /// Minimum row height.
  final double minHeight;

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
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleWidget ??
            AppParagraph(title, style: AppTextStyles.rowTitleOf(context)),
        if (below != null) ...[
          const SizedBox(height: 2),
          AppSettingsNote(child: below),
        ],
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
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
        ),
      ),
    );
  }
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
        child: AppTap(
          onTap: onTap,
          radius: 0,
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
    final title = row.titleWidget;
    final style = AppTextStyles.strongOf(context).copyWith(color: color);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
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
                    title ?? AppParagraph(row.title, style: style),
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

/// Single-tone glyph for a settings row.
class AppSettingsRowIcon extends StatelessWidget {
  /// Creates a settings row icon.
  const AppSettingsRowIcon({required this.icon, super.key, this.color});

  /// Glyph.
  final IconData icon;

  /// Overrides the muted default, used for truthful status glyphs.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Icon(
      icon,
      size: AppSizes.rowIconSize,
      color: color ?? AppPalette.of(context).dim,
    );
  }
}
