import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// Where a message stands on a screen.
enum AppToastPlacement {
  /// Beside the main button.
  beside,

  /// Over the lower edge of a page.
  below,
}

/// Marks where a message appears while the screen around it is shown.
///
/// The message itself stands above all screens, so it stays when one of them
/// goes away: it moves on to the target of the next screen.
class AppToastTarget extends StatefulWidget {
  /// Shows messages at [child]: the main button or a whole page, which depends
  /// on the [placement].
  const AppToastTarget({
    required this.placement,
    required this.child,
    super.key,
  });

  /// Where a message stands.
  final AppToastPlacement placement;

  /// The main button, or the page.
  final Widget child;

  @override
  State<AppToastTarget> createState() => _AppToastTargetState();
}

/// The targets of all screens, the newest one last.
final List<_AppToastTargetState> _targets = [];

class _AppToastTargetState extends State<AppToastTarget> {
  final LayerLink _link = LayerLink();
  ModalRoute<Object?>? _route;
  FocusScopeNode? _focusScope;

  /// Whether the target can be seen, and is not on its way out.
  bool get _isShown => _link.leader != null && (_route?.isActive ?? true);

  bool get _isInFront => _route?.isCurrent ?? true;

  Rect get _rect {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// The target of the screen in front. A dialog has none, so the one of the
  /// screen below it counts.
  static _AppToastTargetState? get _nearest {
    final shown = _targets.where((target) => target._isShown);
    return shown.where((target) => target._isInFront).lastOrNull ??
        shown.lastOrNull;
  }

  @override
  void initState() {
    super.initState();
    _targets.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _focusScope = FocusScope.of(context);
  }

  @override
  void dispose() {
    _targets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CompositedTransformTarget(link: _link, child: widget.child);
}

/// Shows one message at a time above everything else in the window.
///
/// Its value is the text of the message, or null when there is none.
class AppToastLayer extends ChangeNotifier implements ValueListenable<String?> {
  AppToastLayer._();

  /// The only one.
  static final AppToastLayer instance = AppToastLayer._();

  _Message? _message;

  @override
  String? get value => switch (_message) {
    final message? when message.isOnScreen => message.text,
    _ => null,
  };

  /// Shows a message with the [text] for a [duration], in place of the one
  /// that is there. The [builder] draws it.
  void show(
    OverlayState overlay, {
    required String text,
    required Duration duration,
    required Widget Function(AppToastPlacement? placement) builder,
  }) {
    _message?.remove();
    _message = _Message(overlay, text, duration, builder)..insert();
    notifyListeners();
  }

  /// Lets the message fade away.
  void dismiss() {
    final message = _message;
    if (message == null || message.isLeaving) return;
    message.isLeaving = true;
    // Behind a hidden window nothing is drawn, so nothing could fade there.
    final isSeen =
        message.entry.mounted &&
        SchedulerBinding.instance.framesEnabled &&
        !message.timeLeft.isNegative;
    if (!isSeen) _remove(message);
    notifyListeners();
  }

  void _remove(_Message message) {
    if (_message != message) return;
    message.remove();
    _message = null;
  }
}

class _Message {
  _Message(this._overlay, this.text, this._duration, this.builder);

  final OverlayState _overlay;
  final String text;
  final Duration _duration;
  final Widget Function(AppToastPlacement? placement) builder;
  bool isLeaving = false;

  late final OverlayEntry entry = OverlayEntry(
    builder: (context) => _MessageHost(this),
  );

  /// The time behind a hidden window, where the message is not built yet.
  final Stopwatch _hidden = Stopwatch();

  /// How long it stays from the moment in which it is built. This is negative
  /// when its time has run out behind a hidden window.
  late final Duration timeLeft = _duration - _hidden.elapsed;

  /// Whether it can be read. It goes with the window that it was shown in.
  bool get isOnScreen => !isLeaving && _overlay.mounted;

  void insert() {
    if (!SchedulerBinding.instance.framesEnabled) _hidden.start();
    _overlay.insert(entry);
  }

  void remove() => entry
    ..remove()
    ..dispose();
}

/// Where the message stands right now, and the room it has there.
typedef _Place = ({_AppToastTargetState? target, Size room});

/// Puts a message at the nearest target and takes it away when its time is
/// over.
class _MessageHost extends StatefulWidget {
  const _MessageHost(this.message);

  final _Message message;

  @override
  State<_MessageHost> createState() => _MessageHostState();
}

class _MessageHostState extends State<_MessageHost> {
  static const Duration _enter = Duration(milliseconds: 220);
  static const Duration _leave = Duration(milliseconds: 160);

  /// Space between the edge of the window and a message.
  static const double _margin = 20;

  /// Space between the lower edge of the page and a message.
  static const double _bottom = 24;

  /// From the middle of the main button to a message beside it.
  static const double _fromButton = 54;

  static const double _maxWidth = 620;

  static AppToastLayer get _layer => AppToastLayer.instance;

  late final Timer _end;
  late _Place _place;

  @override
  void initState() {
    super.initState();
    _layer.addListener(_update);
    _end = Timer(widget.message.timeLeft, _layer.dismiss);
    _follow();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _place = _findPlace();
  }

  @override
  void dispose() {
    _end.cancel();
    _layer.removeListener(_update);
    super.dispose();
  }

  void _update() => setState(() {});

  /// Looks after every frame whether the message has to stand elsewhere. This
  /// asks for no frame, so nothing happens while the window rests.
  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final place = _findPlace();
      if (place != _place && !widget.message.isLeaving) {
        setState(() => _place = place);
      }
      _follow();
    });
  }

  _Place _findPlace() {
    final window = MediaQuery.sizeOf(context);
    final target = _AppToastTargetState._nearest;
    final page = target?._rect ?? Offset.zero & window;
    final (width, height) = switch (target?.widget.placement) {
      AppToastPlacement.beside => (
        switch (Directionality.of(context)) {
              TextDirection.ltr => window.width - page.center.dx,
              TextDirection.rtl => page.center.dx,
            } -
            _fromButton -
            _margin,
        2 * math.min(page.center.dy, window.height - page.center.dy) -
            2 * _margin,
      ),
      _ => (
        math.min(_maxWidth, page.width - 2 * _margin),
        page.height - 2 * _bottom,
      ),
    };
    // A screen that slides in can still be outside of the window.
    final room = Size(math.max(0, width), math.max(0, height));
    return (target: target, room: room);
  }

  @override
  Widget build(BuildContext context) {
    final (:target, :room) = _place;
    final placement = target?.widget.placement;
    final isBeside = placement == AppToastPlacement.beside;
    final forward = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final isLeaving = widget.message.isLeaving;

    final message = AnimatedOpacity(
      opacity: isLeaving ? 0 : 1,
      duration: AppMotion.of(context, _leave),
      curve: Curves.ease,
      onEnd: () => _layer._remove(widget.message),
      child: TweenAnimationBuilder<double>(
        // At another place it comes in again.
        key: ObjectKey(target),
        tween: Tween(begin: 0, end: 1),
        duration: AppMotion.of(context, _enter),
        curve: AppMotion.curve,
        builder: (context, shown, child) => Opacity(
          opacity: shown,
          child: Transform.translate(
            offset: isBeside
                ? Offset(-20.0 * forward * (1 - shown), 0)
                : Offset(0, 16 * (1 - shown)),
            child: child,
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints.loose(room),
          child: widget.message.builder(placement),
        ),
      ),
    );

    // Its buttons work only as long as it does not leave. Tab reaches them
    // from the screen that it belongs to.
    final usable = IgnorePointer(
      ignoring: isLeaving,
      child: Focus(
        parentNode: target?._focusScope,
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        descendantsAreFocusable: !isLeaving,
        child: message,
      ),
    );

    if (target == null) {
      return Positioned(
        left: 0,
        right: 0,
        bottom: _bottom,
        child: Align(heightFactor: 1, child: usable),
      );
    }
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: target._link,
        showWhenUnlinked: false,
        targetAnchor: isBeside ? Alignment.center : Alignment.bottomCenter,
        followerAnchor: isBeside
            ? Alignment(-1.0 * forward, 0)
            : Alignment.bottomCenter,
        offset: isBeside
            ? Offset(_fromButton * forward, 0)
            : const Offset(0, -_bottom),
        child: usable,
      ),
    );
  }
}
