import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// A line of a menu: a choice or a title.
@immutable
sealed class AppMenuEntry<T> {
  const AppMenuEntry(this.label);

  /// The words of the line.
  final String label;
}

/// A line of a menu that can be chosen.
class AppMenuItem<T> extends AppMenuEntry<T> {
  /// Creates a choice.
  const AppMenuItem({
    required this.value,
    required String label,
    this.detail,
    this.tone,
  }) : super(label);

  /// What is reported when this one is chosen.
  final T value;

  /// Something to know about it, for example how long a model takes.
  final String? detail;

  /// The style it stands for. Then it has the wave and the colour of the style.
  final CorrectionVariantKind? tone;
}

/// A title above choices that belong together. It can not be chosen.
class AppMenuHeading<T> extends AppMenuEntry<T> {
  /// Creates a title.
  const AppMenuHeading(super.label);
}

/// An [AppMenuItem] in an open menu.
class AppMenuRow<T> extends StatelessWidget {
  /// Creates the row of [item].
  const AppMenuRow({
    required this.item,
    required this.isChosen,
    required this.isActive,
    required this.onPointer,
    required this.onPick,
    super.key,
  });

  /// What can be chosen here.
  final AppMenuItem<T> item;

  /// Whether this is the choice that the menu was opened with.
  final bool isChosen;

  /// Whether Enter would choose this one.
  final bool isActive;

  /// Called when the pointer moves over the row.
  final VoidCallback onPointer;

  /// Called with a click.
  final VoidCallback onPick;

  static const double _gap = 14;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final tone = item.tone;
    final hue = tone == null ? null : palette.ofTone(tone);
    final ink = isActive && hue != null ? hue.ink : palette.ink;
    final detail = item.detail;
    return Semantics(
      role: SemanticsRole.menuItemRadio,
      inMutuallyExclusiveGroup: true,
      checked: isChosen,
      child: MouseRegion(
        // Only a pointer that moves takes over from the arrow keys. A row that
        // scrolls below a resting pointer does not.
        onHover: (_) => onPointer(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPick,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isActive ? hue?.field ?? palette.menuActive : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 12, 8),
                child: Row(
                  children: [
                    if (tone != null) ...[
                      SizedBox(
                        width: 58,
                        height: 20,
                        child: _RowWave(
                          tone: tone,
                          color: hue!.line,
                          isActive: isActive,
                        ),
                      ),
                      const SizedBox(width: _gap),
                    ],
                    Expanded(
                      child: NameText(
                        item.label,
                        style: AppTextStyles.bodyOf(
                          context,
                        ).copyWith(color: ink),
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(width: _gap),
                      Text(detail, style: AppTextStyles.smallOf(context)),
                    ],
                    const SizedBox(width: _gap),
                    SizedBox(
                      width: 18,
                      child: isChosen
                          ? AppIcon(
                              AppIcons.check,
                              size: 18,
                              stroke: 2.6,
                              color: ink,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The wave of a style. It travels while its row is active.
class _RowWave extends StatefulWidget {
  const _RowWave({
    required this.tone,
    required this.color,
    required this.isActive,
  });

  final CorrectionVariantKind tone;
  final Color color;
  final bool isActive;

  @override
  State<_RowWave> createState() => _RowWaveState();
}

class _RowWaveState extends State<_RowWave> {
  /// A menu that is left open must not keep the computer busy.
  static const Duration _longest = Duration(seconds: 10);

  Timer? _rest;
  bool _isRunning = false;

  void _update() {
    _rest?.cancel();
    _isRunning = widget.isActive;
    if (!_isRunning) return;
    _rest = Timer(_longest, () => setState(() => _isRunning = false));
  }

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(_RowWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) _update();
  }

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ToneWave(tone: widget.tone, color: widget.color, isRunning: _isRunning);
}

/// An [AppMenuHeading] in an open menu.
class AppMenuTitle extends StatelessWidget {
  /// Creates a title with the words [label].
  const AppMenuTitle(this.label, {super.key});

  /// The words.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: NameText(
          label,
          style: AppTextStyles.smallOf(
            context,
          ).copyWith(fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
