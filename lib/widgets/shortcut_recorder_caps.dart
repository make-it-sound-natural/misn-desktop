import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';

/// The keys of a new shortcut on large caps, side by side in the middle.
///
/// A new cap grows into the row, one whose key is gone shrinks away, and the
/// others glide. While the keys are held down the caps are pressed in, after
/// that they stand out. A row that is too long gets smaller.
class ShortcutRecorderCaps extends StatefulWidget {
  /// Creates the caps of [keys], each of them [size] high.
  const ShortcutRecorderCaps({
    required this.keys,
    required this.isHeld,
    required this.size,
    required this.hue,
    super.key,
  });

  /// What stands on the caps. No key is there twice.
  final List<String> keys;

  /// Whether the keys are held down.
  final bool isHeld;

  /// Height of a cap. It is wider only when its name is long.
  final double size;

  /// Colour of the caps and of the ground they stand on.
  final AppHue hue;

  @override
  State<ShortcutRecorderCaps> createState() => _ShortcutRecorderCapsState();
}

class _ShortcutRecorderCapsState extends State<ShortcutRecorderCaps>
    with TickerProviderStateMixin {
  late List<_Cap> _row = [
    for (final key in widget.keys) _capOf(key)..time.value = 1,
  ];

  _Cap _capOf(String key) {
    final cap = _Cap(
      key,
      AnimationController(
        vsync: this,
        duration: AppMotion.of(context, AppMotion.fold),
        reverseDuration: AppMotion.of(context, AppMotion.fade),
      ),
    );
    cap.time.addStatusListener((status) {
      if (!status.isDismissed) return;
      setState(() => _row.remove(cap));
      cap.dispose();
    });
    return cap;
  }

  @override
  void didUpdateWidget(ShortcutRecorderCaps oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.keys, oldWidget.keys)) _follow();
  }

  void _follow() {
    final before = _row;
    _row = [
      for (final key in widget.keys)
        before.where((cap) => cap.key == key).firstOrNull ?? _capOf(key),
    ];
    for (final cap in _row) {
      unawaited(cap.time.forward());
    }
    for (final (place, cap) in before.indexed) {
      if (_row.contains(cap)) continue;
      // It leaves from where it stands.
      _row.insert(math.min(place, _row.length), cap);
      unawaited(cap.time.reverse());
    }
  }

  @override
  void dispose() {
    for (final cap in _row) {
      cap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      // As shortcuts are written everywhere.
      textDirection: TextDirection.ltr,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            _WaveFade(
              side: Alignment.centerLeft,
              caps: _row,
              height: widget.size,
              ground: widget.hue.field,
            ),
            for (final cap in _row)
              _Cell(
                key: ObjectKey(cap),
                share: cap.share,
                ground: widget.hue.field,
                child: _CapFace(
                  label: cap.key,
                  isHeld: widget.isHeld,
                  size: widget.size,
                  hue: widget.hue,
                ),
              ),
            _WaveFade(
              side: Alignment.centerRight,
              caps: _row,
              height: widget.size,
              ground: widget.hue.field,
            ),
          ],
        ),
      ),
    );
  }
}

/// A key in the row, also one that is just leaving.
class _Cap {
  _Cap(this.key, this.time);

  final String key;

  final AnimationController time;

  /// How much of its place it has.
  late final CurvedAnimation share = CurvedAnimation(
    parent: time,
    curve: AppMotion.curve,
    reverseCurve: AppMotion.curve.flipped,
  );

  void dispose() {
    share.dispose();
    time.dispose();
  }
}

/// Lets the wave fade out before the first cap and in again behind the last
/// one. It takes no room in the row, and is as visible as the caps are.
class _WaveFade extends StatelessWidget {
  const _WaveFade({
    required this.side,
    required this.caps,
    required this.height,
    required this.ground,
  });

  /// The end of the row where it stands.
  final Alignment side;
  final List<_Cap> caps;
  final double height;
  final Color ground;

  static const double _width = 16;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([for (final cap in caps) cap.share]),
      builder: (context, child) => Opacity(
        opacity: caps.fold(0, (most, cap) => math.max(most, cap.share.value)),
        child: child,
      ),
      child: SizedBox(
        width: 0,
        height: height,
        child: OverflowBox(
          alignment: -side,
          minWidth: _width,
          maxWidth: _width,
          // The wave is a little higher than the caps.
          minHeight: height + 6,
          maxHeight: height + 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: side,
                end: -side,
                colors: [ground.withValues(alpha: 0), ground],
                stops: const [0, 0.75],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The place of one cap in the row. It hides the wave that runs behind it.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.share,
    required this.ground,
    required this.child,
    super.key,
  });

  final Animation<double> share;
  final Color ground;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: share,
      builder: (context, child) => Opacity(
        opacity: share.value,
        child: Transform.scale(
          scale: 0.6 + 0.4 * share.value,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ground,
              boxShadow: [BoxShadow(color: ground, spreadRadius: 3)],
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: share.value,
              child: child,
            ),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: child,
      ),
    );
  }
}

/// One cap with the edge that is seen below it while it stands out.
class _CapFace extends StatelessWidget {
  const _CapFace({
    required this.label,
    required this.isHeld,
    required this.size,
    required this.hue,
  });

  /// How long it goes down under a finger, and up again.
  static const Duration _press = Duration(milliseconds: 160);

  final String label;
  final bool isHeld;
  final double size;
  final AppHue hue;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.strongOf(
      context,
    ).copyWith(color: hue.onSolid, fontSize: 0.4 * size, height: 1);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isHeld ? 0 : 5),
      duration: AppMotion.of(context, _press),
      curve: AppMotion.curve,
      builder: (context, height, child) => Transform.translate(
        offset: Offset(0, -height),
        child: Container(
          height: size,
          constraints: BoxConstraints(minWidth: size),
          padding: EdgeInsets.symmetric(horizontal: 0.24 * size),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hue.solid,
            borderRadius: BorderRadius.circular(0.28 * size),
            boxShadow: [
              BoxShadow(
                color: Color.lerp(Colors.black, hue.solid, 0.72)!,
                offset: Offset(0, height),
              ),
            ],
          ),
          child: child,
        ),
      ),
      child: Transform.translate(
        offset: Offset(0, AppKeyCaps.sinkOf(label) * style.fontSize!),
        child: Text(
          label,
          style: style,
          // The symbols come from another font than the letters. All of them
          // stand on the same line.
          strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
        ),
      ),
    );
  }
}
