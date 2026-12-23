import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

/// An icon and the words beside it, for a button.
///
/// Buttons get it as their child instead of an `icon` constructor, because
/// that one hides the button behind a private type.
class AppButtonLabel extends StatefulWidget {
  /// Creates the inside of a button.
  const AppButtonLabel({
    required this.icon,
    required this.text,
    super.key,
    this.isBusy = false,
  });

  /// Stands before the words.
  final AppIcons icon;

  /// What the button does.
  final String text;

  /// Whether the action runs: the icon turns.
  final bool isBusy;

  @override
  State<AppButtonLabel> createState() => _AppButtonLabelState();
}

class _AppButtonLabelState extends State<AppButtonLabel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(AppButtonLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isBusy != widget.isBusy) _update();
  }

  void _update() {
    if (AppMotion.isReduced(context)) {
      _turn.value = 0;
    } else if (widget.isBusy) {
      unawaited(_turn.repeat());
    } else if (_turn.isAnimating) {
      // The icon ends its turn before it stops.
      unawaited(_turn.forward());
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // An icon has room of its own around it, letters have none. This puts
      // both together into the middle of the button.
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          RotationTransition(turns: _turn, child: AppIcon(widget.icon)),
          Flexible(child: Text(widget.text)),
        ],
      ),
    );
  }
}
