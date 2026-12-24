import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/double_click_guard.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

/// How much of a panel can be seen, and how large.
typedef _Look = ({double opacity, double scale});

typedef _HueIn = AppHue Function(AppPalette palette);

/// The route of a dialog, see `showAppDialog`.
///
/// Of all dialogs of a navigator only one is drawn: the one on top. Whichever
/// gets there takes over from the one that was drawn before. That one
/// disappears at once, the veil stays and only changes its colour, and the
/// panel starts with the size of the other one and grows to its own.
///
/// This is the same whether a dialog opens over another one, right after
/// another one was closed, or comes back because the one above it was closed.
/// A dialog below another one keeps its state, it is only offstage.
class AppDialogRoute<T> extends PopupRoute<T> {
  /// Creates the route. Without a [hue] the dialog has the colour of the place
  /// where [context] is.
  AppDialogRoute({
    required BuildContext context,
    required this.builder,
    required this.barrierDismissible,
    AppHue? hue,
  }) : _hueIn = _inAnyPalette(
         hue ?? AppHueScope.of(context),
         AppPalette.of(context),
       ),
       barrierLabel = MaterialLocalizations.of(
         context,
       ).modalBarrierDismissLabel,
       super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  /// Builds the dialog.
  final WidgetBuilder builder;

  @override
  final bool barrierDismissible;

  @override
  final String barrierLabel;

  /// Sits on the panel, to know its size when another dialog replaces it.
  final GlobalKey panelKey = GlobalKey(debugLabel: 'panel of a dialog');

  /// Goes from 0 to 1 while this dialog takes the place of another one.
  Animation<double> get swap => _swap;
  late final AnimationController _swap;

  /// The size of the panel that this one has replaced.
  Size? get replacedSize => _replacedSize;
  Size? _replacedSize;

  final _HueIn _hueIn;

  // What was on the screen when this dialog began to come or to leave.
  _Look _lookBefore = (opacity: 0, scale: 0.96);
  Color? _veilBefore;

  Color? _veil;
  bool _isLeaving = false;

  /// The dialog that is drawn: it comes, stands there, or leaves.
  static final Expando<AppDialogRoute<dynamic>> _drawn = Expando();

  /// The route of the dialog around [context], if it was opened with
  /// `showAppDialog`.
  static AppDialogRoute<dynamic>? maybeOf(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is AppDialogRoute ? route : null;
  }

  /// Finds [hue] again in another palette, so that an open dialog follows when
  /// macOS turns dark.
  static _HueIn _inAnyPalette(AppHue hue, AppPalette palette) {
    for (final find in _hues) {
      final known = find(palette);
      // Inside of a dialog the same hue has another field colour.
      if (hue == known || hue == palette.onRaised(known)) return find;
    }
    return (_) => hue;
  }

  static final List<_HueIn> _hues = [
    (palette) => palette.neutral,
    (palette) => palette.blue,
    (palette) => palette.orange,
    (palette) => palette.purple,
    (palette) => palette.green,
    (palette) => palette.pink,
    (palette) => palette.red,
  ];

  @override
  Duration get transitionDuration => _inTime(const Duration(milliseconds: 180));

  @override
  Duration get reverseTransitionDuration =>
      _inTime(const Duration(milliseconds: 130));

  Duration _inTime(Duration duration) =>
      AppMotion.of(navigator!.context, duration);

  /// The veil has its own colours over time, see [buildModalBarrier].
  @override
  Color? get barrierColor => null;

  @override
  void install() {
    super.install();
    _swap = AnimationController(
      vsync: navigator!,
      duration: AppMotion.move,
      value: 1,
    );
  }

  @override
  TickerFuture didPush() {
    DoubleClickGuard.screenChanges();
    _lookBefore = _drawn[navigator!]?._look ?? _lookBefore;
    _takeOver();
    return super.didPush();
  }

  @override
  bool didPop(T? result) {
    DoubleClickGuard.screenChanges();
    _lookBefore = _look;
    _veilBefore = _veil;
    _isLeaving = true;
    // A dialog that was still coming has the whole time to leave, too.
    controller!.value = 1;
    return super.didPop(result);
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    super.didPopNext(nextRoute);
    // Whoever has closed the dialog above may close this one as well, or open
    // the next one. When the next frame begins this is known.
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (isCurrent && offstage) _takeOver();
    });
  }

  /// Becomes the dialog that is drawn, in the place of the last one.
  void _takeOver() {
    final last = _drawn[navigator!];
    _drawn[navigator!] = this;
    offstage = false;
    if (last == null) return;
    final panel = last.panelKey.currentContext?.findRenderObject();
    _replacedSize = panel is RenderBox && panel.hasSize ? panel.size : null;
    _veilBefore = last._veil;
    last.offstage = true;
    if (!AppMotion.isReduced(navigator!.context)) {
      unawaited(_swap.forward(from: 0));
    }
  }

  @override
  void dispose() {
    if (_drawn[navigator!] == this) _drawn[navigator!] = null;
    _swap.dispose();
    super.dispose();
  }

  _Look get _look {
    final (:opacity, :scale) = _lookBefore;
    final time = controller!.value;
    if (_isLeaving) {
      final gone = 1 - time;
      // The panel is gone a little earlier than the veil.
      final faded = Curves.ease.transform(math.min(1, gone * 1.3));
      return (
        opacity: lerpDouble(opacity, 0, faded)!,
        scale: lerpDouble(scale, 0.98, Curves.ease.transform(gone))!,
      );
    }
    final come = AppMotion.curve.transform(time);
    return (
      opacity: lerpDouble(opacity, 1, come)!,
      scale: lerpDouble(scale, 1, come)!,
    );
  }

  Color _veilIn(AppPalette palette) {
    final full = AppTheme.veilOf(palette, _hueIn(palette));
    final clear = full.withValues(alpha: 0);
    final before = _veilBefore ?? clear;
    final time = controller!.value;
    if (_isLeaving) {
      return Color.lerp(before, clear, Curves.ease.transform(1 - time))!;
    }
    // In the place of another dialog it takes the time of the swap.
    final share = _veilBefore == null ? time : _swap.value;
    return Color.lerp(before, full, Curves.ease.transform(share))!;
  }

  void _dismiss() {
    if (isCurrent) unawaited(navigator!.maybePop());
  }

  /// The press closes the dialog. It does not wait for the release.
  void _pressVeil(PointerDownEvent event) {
    if (!DoubleClickGuard.isSecondPress(event)) _dismiss();
  }

  @override
  Widget buildModalBarrier() {
    if (offstage) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([controller, _swap]),
      builder: (context, _) => Listener(
        onPointerDown: barrierDismissible ? _pressVeil : null,
        child: ModalBarrier(
          color: _veil = _veilIn(AppPalette.of(context)),
          dismissible: barrierDismissible,
          onDismiss: _dismiss,
          semanticsLabel: barrierLabel,
          barrierSemanticsDismissible: semanticsDismissible,
        ),
      ),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: AppDialogHue(
      hue: _hueIn(AppPalette.of(context)),
      child: Builder(builder: builder),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final (:opacity, :scale) = _look;
    return Opacity(
      opacity: opacity,
      child: Transform.scale(scale: scale, child: child),
    );
  }
}

/// Gives a dialog the colour [hue], as it looks on a panel above the page.
class AppDialogHue extends StatelessWidget {
  /// Creates the scope of a dialog.
  const AppDialogHue({required this.hue, required this.child, super.key});

  /// The colour as it is on the page.
  final AppHue hue;

  /// The dialog.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AppHueScope(
      hue: palette.onRaised(hue),
      // When something gets deleted only the button that does it is red.
      ground: hue == palette.red ? AppGround.raised : AppGround.section,
      child: child,
    );
  }
}
