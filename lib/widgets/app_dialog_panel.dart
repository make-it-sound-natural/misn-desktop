import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_growth.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_route.dart';

/// The surface of a dialog.
///
/// It grows out of the dialog that it replaces, and it keeps the keyboard focus
/// inside, so that Escape and Tab always lead somewhere.
class AppDialogPanel extends StatefulWidget {
  /// Creates a surface of [width], or narrower when the window is.
  const AppDialogPanel({required this.width, required this.child, super.key});

  /// The full width.
  final double width;

  /// The parts of the dialog.
  final Widget child;

  @override
  State<AppDialogPanel> createState() => _AppDialogPanelState();
}

class _AppDialogPanelState extends State<AppDialogPanel> {
  static const double _radius = 30;

  final FocusNode _focus = FocusNode(
    debugLabel: 'AppDialogPanel',
    skipTraversal: true,
  );

  /// The scope of the dialog. It has the focus itself when nothing inside has
  /// it, and then no key reaches the dialog.
  late final FocusScopeNode _scope;

  /// Whether the dialog was not drawn until now. That is so before it opens,
  /// and as long as another dialog is in its place.
  bool _wasCovered = true;

  @override
  void initState() {
    super.initState();
    _scope = FocusScope.of(context, createDependency: false)
      ..addListener(_keepFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCovered = AppDialogRoute.maybeOf(context)?.offstage ?? false;
    if (_wasCovered && !isCovered) {
      WidgetsBinding.instance.addPostFrameCallback(
        // Later than the fields and buttons that ask for the focus themselves.
        (_) => scheduleMicrotask(_offerFocus),
      );
    }
    _wasCovered = isCovered;
  }

  @override
  void dispose() {
    _scope.removeListener(_keepFocus);
    _focus.dispose();
    super.dispose();
  }

  /// Takes the focus after a click beside a field, or when the control that
  /// had it is gone.
  void _keepFocus() {
    if (_scope.hasPrimaryFocus) _focus.requestFocus();
  }

  /// Without another wish the first field that can be used gets the focus.
  void _offerFocus() {
    if (!mounted) return;
    final field = _focus.traversalDescendants.where(_isField).firstOrNull;
    if (_scope.focusedChild == _focus) {
      field?.requestFocus();
    } else {
      _scope.autofocus(field ?? _focus);
    }
  }

  static bool _isField(FocusNode node) =>
      node.context?.findAncestorWidgetOfExactType<EditableText>() != null;

  /// The key that has opened the dialog may still be held down. It would press
  /// a button again and again, and so answer a question that nobody has read.
  static KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final focus = FocusManager.instance.primaryFocus;
    return event is KeyRepeatEvent &&
            _pressing.contains(event.logicalKey) &&
            focus != null &&
            !_isField(focus)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  static final Set<LogicalKeyboardKey> _pressing = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final route = AppDialogRoute.maybeOf(context);
    final content = SizedBox(
      // Whole points keep the edges sharp.
      width: widget.width.roundToDouble(),
      child: widget.child,
    );
    return Focus(
      focusNode: _focus,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: DecoratedBox(
        key: route?.panelKey,
        decoration: BoxDecoration(
          color: palette.raised,
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: palette.shadows,
        ),
        child: route == null
            ? content
            : AnimatedBuilder(
                animation: route.swap,
                builder: (context, child) => AppDialogGrowth(
                  from: route.replacedSize,
                  share: _grown.transform(route.swap.value),
                  radius: _radius,
                  child: Opacity(
                    opacity: _faded.transform(route.swap.value),
                    child: child,
                  ),
                ),
                child: content,
              ),
      ),
    );
  }

  // The panel grows in 200 of the 240 ms, and the words come 60 ms later.
  static const Curve _grown = Interval(0, 200 / 240, curve: AppMotion.curve);
  static const Curve _faded = Interval(60 / 240, 1, curve: Curves.ease);
}
