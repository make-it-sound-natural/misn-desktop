import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/shortcut_conflict_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_shake.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_caps.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recording.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// Shows the keys of a new shortcut while they are pressed, and says below
/// them how it goes on.
///
/// A wave runs behind the keys: low while the stage waits, moving while keys
/// are held down or checked, and flat when they cannot be used. Everything
/// has a fixed place, so nothing jumps between two states.
class ShortcutRecorderStage extends StatelessWidget {
  /// Creates the stage.
  const ShortcutRecorderStage({
    required this.state,
    required this.shortcut,
    super.key,
    this.takenBy,
  });

  /// How far the recording is.
  final ShortcutRecordingState state;

  /// The keys as they are saved, for example `cmd+shift+k`.
  final String shortcut;

  /// What already uses the shortcut.
  final ShortcutOwner? takenBy;

  String _wordsIn(AppLocalizations l10n) => switch (state) {
    ShortcutRecordingState.idle => l10n.pressKeyCombination,
    ShortcutRecordingState.recording => l10n.shortcutReleaseKeys,
    ShortcutRecordingState.valid => l10n.shortcutRecorded,
    ShortcutRecordingState.invalid => l10n.shortcutMustIncludeModifier,
    ShortcutRecordingState.validating => l10n.validatingShortcut,
    ShortcutRecordingState.refused => switch (takenBy) {
      null => l10n.shortcutInvalid,
      final owner => l10n.shortcutConflictsWith(l10n.shortcutOwnerName(owner)),
    },
  };

  bool get _isWrong =>
      state == ShortcutRecordingState.invalid ||
      state == ShortcutRecordingState.refused;

  bool get _isHeld => state == ShortcutRecordingState.recording;

  double get _amplitude => _isWrong
      ? 0
      : state == ShortcutRecordingState.idle
      ? 0.45
      : 1;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    final scale = AppTextStyles.scaleOf(context);
    final hue = _isWrong
        ? palette.onRaised(palette.red)
        : AppHueScope.of(context);
    final keys = ShortcutFormatter.formatShortcutDisplay(shortcut);
    final wave = ToneWave(
      tone: CorrectionVariantKind.balanced,
      color: hue.line,
      pen: (stroke: 5, period: 58),
      amplitude: _amplitude,
      isRunning: _isHeld || state == ShortcutRecordingState.validating,
    );
    final text = _wordsIn(l10n);
    final words = _Words(
      key: ValueKey(state),
      text: text,
      color: hue.ink,
      isDone: state == ShortcutRecordingState.valid,
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.newShortcut,
      value: keys,
      child: TweenAnimationBuilder<AppHue>(
        tween: _HueTween(end: hue),
        duration: AppMotion.of(context, AppMotion.move),
        curve: Curves.ease,
        builder: (context, hue, _) => Container(
          height: 130 + 56 * scale,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: hue.field,
            borderRadius: BorderRadius.circular(24),
          ),
          child: LayoutBuilder(
            builder: (context, room) {
              final middle = room.maxHeight / 2;
              // Five caps fit beside each other, even when one is longer.
              final cap = math
                  .min(36 + 24 * scale, 0.16 * room.maxWidth - 8)
                  .floorToDouble();
              return Stack(
                children: [
                  // It runs through the middle of the caps that stand out.
                  Positioned(
                    left: -12,
                    right: -12,
                    top: middle - 51,
                    height: 52,
                    child: wave,
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: middle - 20 - cap / 2,
                    height: cap,
                    child: AppShake(
                      misses: _isWrong ? 1 : 0,
                      child: ExcludeSemantics(
                        child: ShortcutRecorderCaps(
                          keys: AppKeyCaps.keysOf(keys),
                          isHeld: _isHeld,
                          size: cap,
                          hue: hue,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    top: middle + 20,
                    bottom: 0,
                    child: Center(
                      child: _isWrong
                          ? AppLiveRegion.alert(message: text, child: words)
                          : AppLiveRegion.status(message: text, child: words),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// New words fade in, the old ones are gone at once.
class _Words extends StatelessWidget {
  const _Words({
    required this.text,
    required this.color,
    required this.isDone,
    super.key,
  });

  final String text;
  final Color color;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, AppMotion.fade),
      curve: Curves.ease,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (isDone)
            AppIcon(AppIcons.check, size: 18, stroke: 2.8, color: color),
          Flexible(
            child: AppParagraph(
              text,
              style: AppTextStyles.strongOf(context).copyWith(color: color),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _HueTween extends Tween<AppHue> {
  _HueTween({super.end});

  @override
  AppHue lerp(double t) => AppHue.lerp(begin!, end!, t);
}
