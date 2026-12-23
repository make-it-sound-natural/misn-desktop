import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/target_profile_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

/// A target language in a list. A click chooses it.
///
/// A profile that the user has made can be changed and deleted here as well.
class TargetProfileRow extends StatelessWidget {
  /// Creates the row of [profile].
  const TargetProfileRow({
    required this.profile,
    required this.isChosen,
    required this.onChoose,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  /// The language, or the profile of the user.
  final TargetProfile profile;

  /// Whether it is in use. Then it has a check mark.
  final bool isChosen;

  /// Called with a click on the row.
  final ValueChanged<TargetProfile> onChoose;

  /// Called with a click on the pen.
  final ValueChanged<TargetProfile> onEdit;

  /// Called with a click on the bin.
  final ValueChanged<TargetProfile> onDelete;

  /// What the edges, the check mark, and the buttons take of a row.
  static const double _besideWords = 150;

  /// What two columns of words need at the usual size of the letters.
  static const double _twoColumns = 320;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // All rows of a list look the same, also those without buttons.
      final needed =
          _besideWords + _twoColumns * AppTextStyles.scaleOf(context);
      return Row(
        spacing: 4,
        children: [
          Expanded(
            child: _Choice(
              profile: profile,
              isChosen: isChosen,
              isNarrow: constraints.maxWidth < needed,
              onTap: () => onChoose(profile),
            ),
          ),
          if (profile.isCustom)
            _Buttons(
              profile: profile,
              isChosen: isChosen,
              onEdit: () => onEdit(profile),
              onDelete: () => onDelete(profile),
            ),
        ],
      );
    },
  );
}

/// The pen and the bin of an own profile.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.profile,
    required this.isChosen,
    required this.onEdit,
    required this.onDelete,
  });

  final TargetProfile profile;
  final bool isChosen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      spacing: 4,
      children: [
        IconButton(
          key: Key(
            isChosen
                ? 'editSelectedTargetProfileButton'
                : 'editTargetProfile-${profile.id}',
          ),
          onPressed: onEdit,
          tooltip: l10n.editPrompt,
          icon: AppIcon(
            AppIcons.pen,
            semanticLabel: '${l10n.editPrompt}, ${profile.name}',
          ),
        ),
        IconButton(
          key: Key('deleteTargetProfile-${profile.id}'),
          onPressed: onDelete,
          style: AppHueScope.buttonsOf(context).riskyRound,
          tooltip: l10n.deleteTargetProfile,
          icon: AppIcon(
            AppIcons.trash,
            semanticLabel: '${l10n.deleteTargetProfile}, ${profile.name}',
          ),
        ),
      ],
    );
  }
}

/// The part of the row that chooses: a check mark, the name, and some words
/// about it.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.profile,
    required this.isChosen,
    required this.isNarrow,
    required this.onTap,
  });

  final TargetProfile profile;
  final bool isChosen;

  /// Whether the words stand below the name, because there is no room for a
  /// column of their own.
  final bool isNarrow;

  final VoidCallback onTap;

  static const double _radius = 16;

  /// "Natural in original language" just fits into one line.
  static const double _nameWidth = 184;

  @override
  Widget build(BuildContext context) {
    final hue = AppHueScope.of(context);
    final strong = AppTextStyles.strongOf(context);
    final name = NameText(profile.name, style: strong);
    final details = _Details(profile: profile);
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: isChosen,
        child: AppTap(
          onTap: onTap,
          radius: _radius,
          builder: (context, state) => AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            curve: Curves.ease,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: state.isPressed
                  ? Color.lerp(hue.field, hue.solid, 0.16)
                  : hue.field.withValues(alpha: state.isHovered ? 1 : 0),
              borderRadius: BorderRadius.circular(_radius),
            ),
            // One line of words is lower than the row.
            child: Align(
              heightFactor: 1,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 10,
                children: [
                  SizedBox(
                    width: 26,
                    height: strong.fontSize! * strong.height!,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: isChosen
                          ? AppIcon(
                              AppIcons.check,
                              size: 18,
                              stroke: 2.8,
                              color: hue.line,
                            )
                          : null,
                    ),
                  ),
                  if (isNarrow)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [name, details],
                      ),
                    )
                  else ...[
                    SizedBox(
                      width: _nameWidth * AppTextStyles.scaleOf(context),
                      child: name,
                    ),
                    Expanded(child: details),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a language is called in the language of the app, or what the user asks
/// for in an own profile.
class _Details extends StatelessWidget {
  const _Details({required this.profile});

  final TargetProfile profile;

  /// An instruction can be long. Its start is enough to know it again.
  static const int _longest = 200;

  static String _startOf(String instruction) {
    final words = instruction.trim().replaceAll(RegExp(r'\s+'), ' ').characters;
    if (words.length <= _longest) return '$words';
    return '${words.take(_longest).toString().trimRight()}…';
  }

  @override
  Widget build(BuildContext context) {
    final text = profile.isCustom
        ? _startOf(profile.instruction)
        : profile.description ??
              AppLocalizations.of(context)!.targetProfileLocalName(profile);
    if (text == null) return const SizedBox.shrink();
    final isAppRtl = Directionality.of(context) == TextDirection.rtl;
    // It is written as it reads, and starts beside the name in any case.
    return Directionality(
      textDirection: readingDirectionOf(text),
      child: AppParagraph(
        text,
        style: AppTextStyles.dimOf(context),
        textAlign: isAppRtl ? TextAlign.right : TextAlign.left,
      ),
    );
  }
}
