import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_toast_layout.dart';

/// Marks where a message appears while the screen around it is shown.
///
/// The message lies on this screen, so a menu or a dialog that opens later
/// covers it. When another screen opens, it moves on to the target there.
class AppToastTarget extends StatefulWidget {
  /// Shows messages at [child]: the main button or a whole page, which depends
  /// on the [placement].
  const AppToastTarget({
    required this.placement,
    required this.child,
    super.key,
    this.room,
  });

  /// Where a message stands.
  final AppToastPlacement placement;

  /// How far from the middle of a button there is nothing that a message beside
  /// it would cover.
  final ({double above, double below})? room;

  /// The main button, or the page.
  final Widget child;

  @override
  State<AppToastTarget> createState() => _AppToastTargetState();
}

/// The targets of all screens, the newest one last.
final List<_AppToastTargetState> _targets = [];

class _AppToastTargetState extends State<AppToastTarget> {
  /// Puts the message right above this screen.
  final OverlayPortalController _portal = OverlayPortalController();
  _Message? _message;

  ModalRoute<Object?>? _route;
  FocusScopeNode? _focusScope;
  bool _isOnstage = false;

  /// Whether a message here can be seen. A screen that is covered completely
  /// is not drawn at all.
  bool get _isDrawn => mounted && _isOnstage;

  bool get _isInFront => _route?.isCurrent ?? true;

  /// The target of the screen in front. A dialog has none, so the one of the
  /// screen below it counts. A screen on its way out does not count.
  static _AppToastTargetState? get _nearest {
    final shown = _targets.where(
      (target) => target._isDrawn && (target._route?.isActive ?? true),
    );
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
    _isOnstage = TickerMode.of(context);
  }

  @override
  void dispose() {
    _targets.remove(this);
    super.dispose();
  }

  void _show(_Message message) {
    _message = message;
    _portal.show();
  }

  void _hide() {
    if (mounted) _portal.hide();
    _message = null;
  }

  /// Where the child is in the [overlay].
  Rect _rectIn(OverlayState overlay) {
    final box = context.findRenderObject()! as RenderBox;
    return MatrixUtils.transformRect(
      box.getTransformTo(overlay.context.findRenderObject()),
      Offset.zero & box.size,
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
    controller: _portal,
    overlayLocation: OverlayChildLocation.rootOverlay,
    overlayChildBuilder: (context, info) => switch (_message) {
      final message? => _MessageView(
        message,
        key: ObjectKey(message),
        placement: widget.placement,
        room: widget.room,
        place: MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        ),
      ),
      null => const SizedBox.shrink(),
    },
    child: widget.child,
  );
}

/// Shows one message at a time.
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

  /// What the last message was about, if it has said so.
  Object? get subject => _message?.subject;

  /// Shows a message with the [text] for a [duration], in place of the one
  /// that is there. The [builder] draws it.
  void show(
    BuildContext context, {
    required String text,
    required Duration duration,
    required Widget Function(AppToastPlacement? placement) builder,
    Object? subject,
  }) {
    _message?.remove();
    _message = _Message(
      overlay: Overlay.of(context, rootOverlay: true),
      route: ModalRoute.of(context),
      text: text,
      duration: duration,
      builder: builder,
      subject: subject,
    )..insert();
    notifyListeners();
  }

  /// Lets the message fade away.
  void dismiss() {
    final message = _message;
    if (message == null || message.isLeaving) return;
    message.isLeaving = true;
    if (!message.canFade) _remove(message);
    notifyListeners();
  }

  void _remove(_Message message) {
    if (_message != message) return;
    message.remove();
    _message = null;
  }
}

class _Message {
  _Message({
    required this.overlay,
    required this.route,
    required this.text,
    required this.duration,
    required this.builder,
    required this.subject,
  });

  final OverlayState overlay;

  /// The screen or the dialog that shows the message.
  final ModalRoute<Object?>? route;

  final String text;
  final Duration duration;
  final Widget Function(AppToastPlacement? placement) builder;
  final Object? subject;
  bool isLeaving = false;

  late final OverlayEntry entry = OverlayEntry(
    builder: (context) => _MessageHost(this),
  );

  /// Where it stands, or null at the bottom of the window.
  _AppToastTargetState? target;

  /// Whether it lies above everything, and not on the screen of its [target].
  bool isOnTop = true;

  /// The place of the [target] while the message lies above everything.
  Rect? place;

  /// The time behind a hidden window, where the message is not built yet.
  final Stopwatch _hidden = Stopwatch();

  /// How long it stays from the moment in which it is built. This is negative
  /// when its time has run out behind a hidden window.
  late final Duration timeLeft = duration - _hidden.elapsed;

  /// Whether it can be read. It goes with the window that it was shown in.
  bool get isOnScreen => !isLeaving && overlay.mounted;

  /// Whether it takes time to leave. Behind a hidden window nothing is drawn,
  /// so nothing could fade there.
  bool get canFade =>
      entry.mounted &&
      !timeLeft.isNegative &&
      SchedulerBinding.instance.framesEnabled &&
      !AppMotion.isReduced(overlay.context);

  void insert() {
    if (!SchedulerBinding.instance.framesEnabled) _hidden.start();
    _standAt(_AppToastTargetState._nearest);
    overlay.insert(entry);
  }

  void remove() {
    if (!isOnTop) target?._hide();
    entry
      ..remove()
      ..dispose();
  }

  /// Goes where the target of the screen in front is now.
  void follow() {
    if (isLeaving) {
      // Without its screen it cannot fade to the end.
      if (!isOnTop && !target!._isDrawn) AppToastLayer.instance._remove(this);
      return;
    }
    final nearest = _AppToastTargetState._nearest;
    final before = (target, place);
    if (nearest != target) {
      _standAt(nearest);
    } else if (isOnTop) {
      place = nearest?._rectIn(overlay);
    }
    if ((target, place) != before) entry.markNeedsBuild();
  }

  void _standAt(_AppToastTargetState? next) {
    if (!isOnTop) target?._hide();
    target = next;
    isOnTop = next == null || _liesAboveDialogOver(next);
    if (isOnTop) {
      place = next?._rectIn(overlay);
    } else {
      next!._show(this);
    }
  }

  /// Whether a dialog is open over the screen of [next], and the message lies
  /// above that dialog.
  ///
  /// Beside the main button it waits below the dialog, because both stand in
  /// the middle of the window. What the dialog itself says is always on top.
  bool _liesAboveDialogOver(_AppToastTargetState next) =>
      !next._isInFront &&
      (next.widget.placement == AppToastPlacement.below ||
          next._route != route);
}

/// Takes a message away when its time is over, and moves it on when another
/// screen opens. It draws the message where a target cannot do that.
class _MessageHost extends StatefulWidget {
  const _MessageHost(this.message);

  final _Message message;

  @override
  State<_MessageHost> createState() => _MessageHostState();
}

class _MessageHostState extends State<_MessageHost> {
  late final Timer _end;

  @override
  void initState() {
    super.initState();
    _end = Timer(widget.message.timeLeft, AppToastLayer.instance.dismiss);
    _follow();
  }

  @override
  void dispose() {
    _end.cancel();
    super.dispose();
  }

  /// Looks after every frame whether the message has to stand elsewhere. This
  /// asks for no frame, so nothing happens while the window rests.
  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.message.follow();
      _follow();
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final target = message.target;
    if (!message.isOnTop) return const SizedBox.shrink();
    return _MessageView(
      message,
      key: ObjectKey(target),
      placement: target?.widget.placement,
      room: target?.widget.room,
      place: message.place,
      focusScope: target?._focusScope,
    );
  }
}

/// A message at its place, which it enters and leaves with a short movement.
class _MessageView extends StatelessWidget {
  const _MessageView(
    this.message, {
    required this.placement,
    required this.room,
    required this.place,
    this.focusScope,
    super.key,
  });

  static const Duration _enter = Duration(milliseconds: 220);

  final _Message message;
  final AppToastPlacement? placement;
  final ({double above, double below})? room;

  /// The main button or the page, or null for the whole window.
  final Rect? place;

  /// The screen from which Tab reaches the buttons, if it is not around here.
  final FocusScopeNode? focusScope;

  /// When macOS begins to ask for less motion, the message has left while the
  /// page is still being built. Nothing can go away in the middle of that.
  void _removeAfterFrame() => WidgetsBinding.instance.addPostFrameCallback(
    (_) => AppToastLayer.instance._remove(message),
  );

  @override
  Widget build(BuildContext context) {
    final isBeside = placement == AppToastPlacement.beside;
    final direction = Directionality.of(context);
    final start = switch (direction) {
      _ when !isBeside => const Offset(0, 16),
      TextDirection.ltr => const Offset(-20, 0),
      TextDirection.rtl => const Offset(20, 0),
    };

    return CustomSingleChildLayout(
      delegate: AppToastLayout(
        place: place,
        placement: placement,
        textDirection: direction,
        room: room,
      ),
      child: ListenableBuilder(
        listenable: AppToastLayer.instance,
        // Its buttons work only as long as it does not leave.
        builder: (context, child) => IgnorePointer(
          ignoring: message.isLeaving,
          child: Focus(
            parentNode: focusScope,
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            descendantsAreFocusable: !message.isLeaving,
            child: AnimatedOpacity(
              opacity: message.isLeaving ? 0 : 1,
              duration: AppMotion.of(context, AppMotion.fade),
              curve: Curves.ease,
              onEnd: _removeAfterFrame,
              child: child,
            ),
          ),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.of(context, _enter),
          curve: AppMotion.curve,
          builder: (context, shown, child) => Opacity(
            opacity: shown,
            child: Transform.translate(
              offset: start * (1 - shown),
              child: child,
            ),
          ),
          child: message.builder(placement),
        ),
      ),
    );
  }
}
