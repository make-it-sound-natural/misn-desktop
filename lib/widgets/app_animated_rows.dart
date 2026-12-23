import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_fold_transition.dart';

/// How a new row comes into a list that is already on the screen.
enum AppRowEntrance {
  /// It fades in while the rows below slide down to make room for it.
  slide,

  /// It takes its room at once and fades in slowly, and the page scrolls to
  /// it. For something large that is added at the end of a page.
  reveal,
}

/// Rows below each other. The list gets longer and shorter smoothly.
///
/// A row whose item is gone stays for a moment and folds away. New rows wait
/// for that, so that only one thing moves at a time.
class AppAnimatedRows<T> extends StatefulWidget {
  /// Creates a list of [items].
  const AppAnimatedRows({
    required this.items,
    required this.idOf,
    required this.itemBuilder,
    super.key,
    this.entrance = AppRowEntrance.slide,
  });

  /// What the rows show, in their order.
  final List<T> items;

  /// Tells one item from another. It stays the same when the item changes.
  final Object Function(T item) idOf;

  /// Builds the row of an item.
  ///
  /// `isFresh` is true for a row that was added after the list was first
  /// shown. It stays true.
  // ignore: avoid_positional_boolean_parameters
  final Widget Function(BuildContext context, T item, bool isFresh) itemBuilder;

  /// How a new row comes.
  final AppRowEntrance entrance;

  @override
  State<AppAnimatedRows<T>> createState() => _AppAnimatedRowsState<T>();
}

class _AppAnimatedRowsState<T> extends State<AppAnimatedRows<T>> {
  /// The rows on the screen, also those that fold away. It is a copy, because
  /// the owner of the items may change the list in its place.
  late List<T> _shown = [...widget.items];
  final Set<Object> _fresh = {};

  Set<Object> _idsOf(List<T> items) => {for (final x in items) widget.idOf(x)};

  @override
  void didUpdateWidget(AppAnimatedRows<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _show(_shown);
  }

  /// Shows [rows] as long as one of them still has to fold away, and after
  /// that the items.
  void _show(List<T> rows) {
    final items = {for (final item in widget.items) widget.idOf(item): item};
    final before = _idsOf(_shown);
    _shown = rows.every((row) => items.containsKey(widget.idOf(row)))
        ? [...widget.items]
        : [for (final row in rows) items[widget.idOf(row)] ?? row];
    final after = _idsOf(_shown);
    _fresh
      ..retainAll(after)
      ..addAll(after.difference(before));
  }

  void _remove(Object id) => setState(
    () => _show([
      for (final row in _shown)
        if (widget.idOf(row) != id) row,
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final items = _idsOf(widget.items);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in _shown)
          if (widget.idOf(row) case final id)
            _Row(
              key: ValueKey(id),
              isFresh: _fresh.contains(id),
              isLeaving: !items.contains(id),
              entrance: widget.entrance,
              onGone: () => _remove(id),
              child: widget.itemBuilder(context, row, _fresh.contains(id)),
            ),
      ],
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.isFresh,
    required this.isLeaving,
    required this.entrance,
    required this.onGone,
    required this.child,
    required super.key,
  });

  final bool isFresh;
  final bool isLeaving;
  final AppRowEntrance entrance;
  final VoidCallback onGone;
  final Widget child;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> with SingleTickerProviderStateMixin {
  late final AnimationController _time;
  late final CurvedAnimation _open;
  late bool _isWaiting;

  @override
  void initState() {
    super.initState();
    _isWaiting = widget.isFresh && widget.entrance == AppRowEntrance.slide;
    _time = AnimationController(vsync: this, value: _isWaiting ? 0 : 1);
    _open = CurvedAnimation(
      parent: _time,
      curve: AppMotion.curve,
      reverseCurve: AppMotion.curve.flipped,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isWaiting) return;
    _isWaiting = false;
    _move(const Duration(milliseconds: 220));
  }

  @override
  void didUpdateWidget(_Row oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLeaving != oldWidget.isLeaving) _move(AppMotion.fold);
  }

  void _move(Duration duration) {
    _time.duration = AppMotion.of(context, duration);
    unawaited(
      widget.isLeaving
          ? _time.reverse().then((_) => _leave())
          : _time.forward(),
    );
  }

  /// Without motion this comes after the frame in which the row has lost its
  /// height, so that it can still hand on the focus.
  void _leave() {
    if (mounted && widget.isLeaving && _time.isDismissed) widget.onGone();
  }

  @override
  void dispose() {
    _open.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isRevealed =
        widget.isFresh && widget.entrance == AppRowEntrance.reveal;
    return AppFoldTransition(
      open: _open,
      isLeaving: widget.isLeaving,
      isClipped: widget.isLeaving,
      child: isRevealed ? _Revealed(child: widget.child) : widget.child,
    );
  }
}

/// Fades in and brings itself into view.
class _Revealed extends StatefulWidget {
  const _Revealed({required this.child});

  final Widget child;

  @override
  State<_Revealed> createState() => _RevealedState();
}

class _RevealedState extends State<_Revealed>
    with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 400);

  /// What stays free below it, so that one sees where the page ends.
  static const double _room = 90;

  late final AnimationController _time = AnimationController(vsync: this);
  late final CurvedAnimation _fade = CurvedAnimation(
    parent: _time,
    curve: Curves.ease,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollHere());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_time.duration != null) return;
    _time.duration = AppMotion.of(context, _duration);
    unawaited(_time.forward());
  }

  void _scrollHere() {
    if (!mounted) return;
    final position = Scrollable.maybeOf(context)?.position;
    final box = context.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (position == null || box == null || viewport == null) return;
    final target = math.min(
      viewport.getOffsetToReveal(box, 1).offset + _room,
      position.maxScrollExtent,
    );
    if (target <= position.pixels) return;
    if (AppMotion.isReduced(context)) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(
          target,
          duration: _duration,
          curve: Curves.easeInOut,
        ),
      );
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _fade, child: widget.child);
}
