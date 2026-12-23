import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_mark_theme.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';
import 'package:make_it_sound_natural/widgets/patience.dart';

/// The ring of the logo as the main button: it starts a rewrite, turns while
/// the model works, and stops the work when it is pressed again.
class RunButton extends StatefulWidget {
  /// Creates the button.
  const RunButton({
    required this.isRunning,
    required this.onPressed,
    super.key,
  });

  /// Diameter of the ring.
  static const double ringSize = 76;

  /// The page around the ring, which keeps the fields and the cards off it.
  static const double _halo = 8;

  /// Whether a rewrite goes on.
  final bool isRunning;

  /// Starts or stops a rewrite. Null while there is no text.
  final VoidCallback? onPressed;

  @override
  State<RunButton> createState() => _RunButtonState();
}

class _RunButtonState extends State<RunButton> with Patience {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    final isEnabled = widget.onPressed != null;
    return _RunArea(
      child: MouseRegion(
        onEnter: (_) => wake(),
        onHover: (_) => wake(),
        child: FilledButton(
          key: const Key('rewrite-process'),
          statesController: _states,
          onPressed: widget.onPressed,
          style: _style(context),
          // The ring stands in the middle, however long the words are.
          child: IntrinsicWidth(
            child: Row(
              spacing: 20,
              children: [
                Expanded(
                  child: Text(
                    widget.isRunning ? l10n.processing : l10n.process,
                    textAlign: TextAlign.end,
                    style: AppTextStyles.rowTitleOf(
                      context,
                    ).copyWith(color: isEnabled ? palette.ink : palette.dim),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: _states,
                  builder: (context, states, _) => _Ring(
                    isRunning: widget.isRunning,
                    isEnabled: isEnabled,
                    states: states,
                    flowsUnderPointer: isAwake,
                  ),
                ),
                Expanded(
                  child: ExcludeSemantics(
                    child: _RunKeys(isRunning: widget.isRunning),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The ring draws everything itself, so the button around it is empty.
  static ButtonStyle _style(BuildContext context) => ButtonStyle(
    // The button also fades the theme of what lies in it.
    animationDuration: AppMotion.of(context, AppMotion.fast),
    backgroundBuilder: (context, states, child) => child!,
    foregroundColor: WidgetStatePropertyAll(AppPalette.of(context).ink),
    minimumSize: const WidgetStatePropertyAll(Size(0, RunButton.ringSize)),
    maximumSize: const WidgetStatePropertyAll(
      Size(double.infinity, RunButton.ringSize),
    ),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    side: const WidgetStatePropertyAll(BorderSide.none),
  );
}

class _Ring extends StatelessWidget {
  const _Ring({
    required this.isRunning,
    required this.isEnabled,
    required this.states,
    required this.flowsUnderPointer,
  });

  final bool isRunning;
  final bool isEnabled;
  final Set<WidgetState> states;
  final bool flowsUnderPointer;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isHovered = states.contains(WidgetState.hovered);
    final isFocused =
        states.contains(WidgetState.focused) && InputModality.isKeyboard;
    return AnimatedScale(
      scale: states.contains(WidgetState.pressed) ? 0.94 : 1,
      duration: AppMotion.of(context, AppMotion.fast),
      child: CustomPaint(
        painter: _RingGround(
          page: palette.page,
          fill: palette.raised,
          focus: isFocused ? palette.ink : null,
        ),
        child: _StopSign(
          isShown: isRunning && (isHovered || isFocused),
          builder: (context, waveOpacity) {
            final colors = AppMarkTheme.colorsOf(context);
            return AppMark(
              pose: switch ((
                isRunning,
                isEnabled,
                isHovered && flowsUnderPointer,
              )) {
                (true, _, _) => AppMarkPose.running,
                (_, false, _) => AppMarkPose.off,
                (_, _, true) => AppMarkPose.hover,
                _ => AppMarkPose.rest,
              },
              size: RunButton.ringSize,
              colors: AppMarkColors(
                arcs: colors.arcs,
                wave: colors.wave.withValues(alpha: waveOpacity),
                tint: colors.tint,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A square in the place of the wave: another press stops the work.
///
/// It comes a moment after the pointer. At the start of a rewrite the ring
/// only passes under a pointer that rests.
class _StopSign extends StatelessWidget {
  const _StopSign({required this.isShown, required this.builder});

  static const Duration _delay = Duration(milliseconds: 300);

  final bool isShown;
  final Widget Function(BuildContext context, double waveOpacity) builder;

  @override
  Widget build(BuildContext context) {
    return DelayedShare(
      isOn: isShown,
      delay: AppMotion.of(context, isShown ? _delay : Duration.zero),
      duration: AppMotion.of(context, AppMotion.fast),
      builder: (context, t, _) => Stack(
        alignment: Alignment.center,
        children: [
          builder(context, 1 - t),
          if (t > 0)
            Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.4 + 0.6 * t,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).ink,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What the keyboard does. A message beside the ring takes this place.
class _RunKeys extends StatelessWidget {
  const _RunKeys({required this.isRunning});

  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<String?>(
      valueListenable: appToastMessage,
      builder: (context, message, child) => AnimatedOpacity(
        opacity: message == null ? 1 : 0,
        duration: AppMotion.of(context, AppMotion.fast),
        child: child,
      ),
      child: Row(
        spacing: 7,
        children: [
          AppKeyCaps(
            keys: isRunning ? const ['Esc'] : const ['⌘', '↵'],
            size: AppKeyCapSize.action,
          ),
          if (isRunning)
            Text(l10n.escCancelHint, style: AppTextStyles.dimOf(context)),
        ],
      ),
    );
  }
}

/// The disc below the ring, with a wide edge in the colour of the page.
class _RingGround extends CustomPainter {
  const _RingGround({
    required this.page,
    required this.fill,
    required this.focus,
  });

  final Color page;
  final Color fill;
  final Color? focus;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas
      ..drawCircle(centre, radius + RunButton._halo, Paint()..color = page)
      ..drawCircle(centre, radius, Paint()..color = fill);
    if (focus case final focus?) {
      canvas.drawCircle(
        centre,
        radius + 3 + AppRingShape.width / 2,
        Paint()
          ..color = focus
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppRingShape.width,
      );
    }
  }

  @override
  bool shouldRepaint(_RingGround oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.fill != fill ||
      oldDelegate.focus != focus;
}

/// The part of the button that can be pressed: the ring, and the words beside
/// it, but not the corners, where the fields and the cards lie.
class _RunArea extends SingleChildRenderObjectWidget {
  const _RunArea({required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) => _RenderRunArea();
}

class _RenderRunArea extends RenderProxyBox {
  static const double _wordsHeight = 48;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final fromCentre = position - size.center(Offset.zero);
    final isInside =
        fromCentre.distance <= RunButton.ringSize / 2 ||
        fromCentre.dy.abs() <= _wordsHeight / 2;
    return isInside && super.hitTest(result, position: position);
  }
}
