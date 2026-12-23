import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

/// A model of a provider: its name, what there is to know about it, and its
/// buttons.
class ProviderModelRow extends StatelessWidget {
  /// Creates the row of [model].
  const ProviderModelRow({
    required this.model,
    required this.isSelected,
    required this.averageSeconds,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
    super.key,
  });

  /// The model.
  final LlmModelEntry model;

  /// Whether this model rewrites.
  final bool isSelected;

  /// How long it takes on average, or null when nobody knows.
  final double? averageSeconds;

  /// Changes the name. Only a model of the user has a button for it.
  final VoidCallback onEdit;

  /// Deletes it. Only a model of the user has a button for it.
  final VoidCallback onDelete;

  /// Hides it in the menu, or shows it there again.
  final VoidCallback onToggle;

  /// A refresh can change where a model comes from. That stands last, so that
  /// nothing else moves.
  String _factsIn(AppLocalizations l10n) => [
    if (isSelected) l10n.modelNoteSelected,
    if (averageSeconds case final seconds?) l10n.averageTimeText(seconds),
    if (model.isHidden) l10n.modelNoteHidden,
    if (model.origin == ModelOrigin.discovered) l10n.modelNoteFromProvider,
    if (model.isCustom) l10n.modelNoteCustom,
  ].join('\u00A0· ');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final facts = _factsIn(l10n);
    final dim = AppTextStyles.dimOf(context);
    final id = '${model.provider}-${model.slug}';
    final visibility = model.isHidden ? l10n.showModel : l10n.hideModel;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        spacing: 4,
        children: [
          SizedBox(
            width: 26,
            child: isSelected
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppIcon(
                      AppIcons.check,
                      size: 18,
                      stroke: 2.8,
                      color: AppHueScope.of(context).line,
                    ),
                  )
                : null,
          ),
          Expanded(
            child: Padding(
              // Two names of several lines must not look like one.
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: isolated(model.slug),
                      style: AppTextStyles.strongOf(
                        context,
                      ).copyWith(color: model.isHidden ? dim.color : null),
                    ),
                    if (facts.isNotEmpty) ...[
                      TextSpan(
                        text: ' ',
                        style: dim.copyWith(letterSpacing: 8),
                      ),
                      TextSpan(text: facts),
                    ],
                  ],
                ),
                style: dim,
              ),
            ),
          ),
          ProviderRowSigns(
            children: [
              if (model.isCustom) ...[
                IconButton(
                  key: Key('apiProvider-editModel-$id'),
                  tooltip: l10n.editModel,
                  onPressed: onEdit,
                  icon: AppIcon(
                    AppIcons.pen,
                    semanticLabel: '${l10n.editModel}, ${model.slug}',
                  ),
                ),
                IconButton(
                  key: Key('apiProvider-deleteModel-$id'),
                  style: AppHueScope.buttonsOf(context).riskyRound,
                  tooltip: l10n.deleteModel,
                  onPressed: onDelete,
                  icon: AppIcon(
                    AppIcons.trash,
                    semanticLabel: '${l10n.deleteModel}, ${model.slug}',
                  ),
                ),
              ],
              IconButton(
                key: Key('apiProvider-visibility-$id'),
                tooltip: visibility,
                onPressed: onToggle,
                icon: AppIcon(
                  model.isHidden ? AppIcons.eyeOff : AppIcons.eye,
                  semanticLabel: '$visibility, ${model.slug}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The round buttons at the end of a row about a provider or a model.
///
/// They stand a little over the edge of the page. The last icon is then in line
/// with the edge, not the empty room around it.
class ProviderRowSigns extends StatelessWidget {
  /// Creates the end of a row.
  const ProviderRowSigns({required this.children, super.key});

  /// The buttons, the last one at the edge.
  final List<Widget> children;

  /// How far they stand over the edge, or over whatever comes next.
  ///
  /// It is the room around the last icon, which has 1 px of its own free on
  /// each side of its box of 18.
  static double overhangOf(BuildContext context) =>
      (AppHueScope.buttonsOf(context).roundSize - 18) / 2 + 1;

  @override
  Widget build(BuildContext context) {
    final overhang = overhangOf(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Transform.translate(
      offset: Offset(isRtl ? -overhang : overhang, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: children,
      ),
    );
  }
}
