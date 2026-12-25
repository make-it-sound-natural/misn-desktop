import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_toast_layer.dart';
import 'package:make_it_sound_natural/widgets/app_toast_layout.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

export 'package:make_it_sound_natural/widgets/app_toast_layer.dart'
    show AppToastTarget;
export 'package:make_it_sound_natural/widgets/app_toast_layout.dart'
    show AppToastPlacement;

/// What a message is about.
enum AppToastKind {
  /// Something is done, or it could not be done and nothing is wrong.
  neutral,

  /// Something was left out because it is missing, such as a permission.
  warning,

  /// A setting is saved, or something in the settings is added or deleted.
  success,

  /// Something failed. It stays for two minutes unless it is closed, because
  /// an error of a provider is worth reading.
  error,
}

/// A button in a message.
@immutable
class AppToastAction {
  /// Creates a button.
  const AppToastAction({required this.label, required this.onPressed});

  /// What it does, in one or two words.
  final String label;

  /// Called after the message has begun to leave.
  final VoidCallback onPressed;
}

/// Shows a [message] over the screen in front, in place of the one that is
/// there.
///
/// It stands at the [AppToastTarget] of the screen, where a menu or a dialog
/// that opens later covers it. Without a target it stands at the bottom of the
/// window, above everything else.
///
/// It takes the colour and the wave of a [tone]. The [duration] depends on the
/// [kind] unless it is given.
///
/// The [subject] is what [dismissAppToast] finds the message by when it is no
/// longer true: an enum value, the type of the widget that shows it, or the
/// name of a setting.
void showAppToast(
  BuildContext context,
  String message, {
  AppToastKind kind = AppToastKind.neutral,
  AppToastAction? action,
  CorrectionVariantKind? tone,
  Duration? duration,
  Object? subject,
}) {
  AppToastLayer.instance.show(
    context,
    text: message,
    subject: subject,
    duration:
        duration ??
        switch (kind) {
          AppToastKind.success => const Duration(seconds: 2),
          AppToastKind.error => const Duration(seconds: 120),
          _ => const Duration(seconds: 4),
        },
    builder: (placement) => AppToast(
      message: message,
      kind: kind,
      action: action,
      tone: tone,
      placement: placement,
    ),
  );
  announce(context, message, isUrgent: kind == AppToastKind.error);
}

/// Lets the message on screen fade away, if there is one.
///
/// With a [subject] only a message about it goes: what it says is no longer
/// true.
void dismissAppToast({Object? subject}) {
  if (subject != null && subject != AppToastLayer.instance.subject) return;
  AppToastLayer.instance.dismiss();
}

/// The text of the message on screen, or null.
///
/// A screen can hide what the message would cover.
ValueListenable<String?> get appToastMessage => AppToastLayer.instance;

/// The look of a message: a filled pill.
///
/// [showAppToast] puts it on screen.
class AppToast extends StatelessWidget {
  /// Creates a message.
  const AppToast({
    required this.message,
    super.key,
    this.kind = AppToastKind.neutral,
    this.action,
    this.tone,
    this.placement,
  });

  /// What it says.
  final String message;

  /// What it is about.
  final AppToastKind kind;

  /// A button that helps.
  final AppToastAction? action;

  /// The style that it is about.
  final CorrectionVariantKind? tone;

  /// Where it stands. Beside the main button it is lower and has no shadow.
  final AppToastPlacement? placement;

  /// A message with more characters than this has smaller letters. It needs
  /// several lines, so it can cover what stands near its place.
  static const int longText = 90;

  /// In a narrower window there is little room beside the main button.
  static const double _wideWindow = 1060;

  bool get _isLong => message.length > longText;

  bool get _isBeside => placement == AppToastPlacement.beside;

  AppHue _hueOf(AppPalette palette) => switch (kind) {
    AppToastKind.error => palette.red,
    AppToastKind.warning => palette.pink,
    _ => switch (tone) {
      final tone? => palette.ofTone(tone),
      null => palette.night,
    },
  };

  TextStyle _styleOf(BuildContext context) {
    final k = AppTextStyles.scaleOf(context);
    final style = AppTextStyles.strongOf(context);
    if (!_isLong) return style.copyWith(fontSize: math.min(13.5 * k, 17));
    final isNarrow =
        _isBeside && MediaQuery.sizeOf(context).width < _wideWindow;
    return style.copyWith(
      fontSize: isNarrow ? math.min(12 * k, 14) : math.min(12.5 * k, 15),
      height: 1.4,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hue = _hueOf(palette);
    final words = _styleOf(context).copyWith(color: hue.onSolid);
    final gap = _isLong ? 8.0 : 12.0;
    final side = _isLong ? 18.0 : 20.0;
    final isError = kind == AppToastKind.error;

    return Semantics(
      container: true,
      liveRegion: true,
      label: message,
      child: Container(
        constraints: BoxConstraints(minHeight: _isBeside ? 36 : 42),
        padding:
            EdgeInsetsDirectional.only(
              start: side,
              // The cross in its button stands as far from the end as words do.
              end: isError ? side - 12 : side,
            ).add(
              EdgeInsets.symmetric(
                vertical: _isBeside
                    ? 4
                    : _isLong
                    ? 9
                    : 7,
              ),
            ),
        decoration: BoxDecoration(
          color: hue.solid,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: palette.page,
            width: AppToastLayout.rim,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
          boxShadow: [
            if (!_isBeside) palette.messageShadow,
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tone case final tone?) ...[
              SizedBox(
                width: 40,
                height: 14,
                child: ToneWave(tone: tone, color: hue.onSolid),
              ),
              SizedBox(width: gap),
            ],
            if (kind == AppToastKind.success) ...[
              AppIcon(
                AppIcons.check,
                size: 18,
                stroke: 2.6,
                color: hue.onSolid,
              ),
              SizedBox(width: gap),
            ],
            // An error of a provider can be longer than the window is high.
            Flexible(
              child: ExcludeSemantics(
                child: AppScrollView(
                  primary: false,
                  child: AppParagraph(message, style: words),
                ),
              ),
            ),
            if (action case final action?) ...[
              SizedBox(width: gap + 4),
              _ToastButton(action: action, hue: hue, style: words),
            ],
            if (isError) ...[
              SizedBox(width: gap - 2),
              _ToastClose(hue: hue),
            ],
          ],
        ),
      ),
    );
  }
}

/// A button on the fill of a message. It gets lighter under the pointer.
ButtonStyle _buttonStyle(BuildContext context, AppHue hue, {Color? fill}) {
  final styles = AppButtonStyles(
    palette: AppPalette.of(context),
    hue: hue,
    scale: AppTextStyles.scaleOf(context),
    ring: hue.onSolid,
  );
  final ink = WidgetStatePropertyAll(hue.onSolid);
  final clear = hue.onSolid.withValues(alpha: 0);
  return styles.bare.copyWith(
    foregroundColor: ink,
    iconColor: ink,
    minimumSize: const WidgetStatePropertyAll(Size.square(28)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 13, vertical: 3),
    ),
    backgroundBuilder: (context, states, child) => AppPressScale(
      isPressed: states.contains(WidgetState.pressed),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        decoration: ShapeDecoration(
          color: states.contains(WidgetState.hovered)
              ? hue.onSolid.withValues(alpha: 0.2)
              : fill ?? clear,
          shape: const StadiumBorder(),
        ),
        child: child,
      ),
    ),
  );
}

class _ToastButton extends StatelessWidget {
  const _ToastButton({
    required this.action,
    required this.hue,
    required this.style,
  });

  final AppToastAction action;
  final AppHue hue;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () {
        dismissAppToast();
        action.onPressed();
      },
      style:
          _buttonStyle(
            context,
            hue,
            fill: AppPalette.of(context).shade,
          ).copyWith(
            textStyle: WidgetStatePropertyAll(style.copyWith(height: 1.35)),
          ),
      child: Text(action.label, softWrap: false),
    );
  }
}

class _ToastClose extends StatelessWidget {
  const _ToastClose({required this.hue});

  static const double _size = 28;

  final AppHue hue;

  @override
  Widget build(BuildContext context) {
    final label = MaterialLocalizations.of(context).closeButtonTooltip;
    return TooltipTheme(
      // The same 6 px from the button as everywhere.
      data: TooltipTheme.of(
        context,
      ).copyWith(preferBelow: false, verticalOffset: _size / 2 + 10),
      child: IconButton(
        onPressed: dismissAppToast,
        style: _buttonStyle(context, hue).copyWith(
          fixedSize: const WidgetStatePropertyAll(Size.square(_size)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        tooltip: label,
        icon: AppIcon(AppIcons.x, semanticLabel: label),
      ),
    );
  }
}
