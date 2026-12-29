import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_look.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_focus_ring.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_mark_theme.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// The list of the sections of Settings, with the way back to the main screen
/// above it.
class SettingsSidebar extends StatefulWidget {
  /// Creates the list.
  const SettingsSidebar({
    required this.selected,
    required this.onSelected,
    required this.onClose,
    super.key,
  });

  /// It does not grow with the menu font. The slider of that font stands on
  /// one of the pages and must not move under the pointer.
  static const double width = 248;

  /// The open section.
  final SettingsSectionId selected;

  /// Opens a section.
  final ValueChanged<SettingsSectionId> onSelected;

  /// Goes back to the main screen.
  final VoidCallback onClose;

  @override
  State<SettingsSidebar> createState() => _SettingsSidebarState();
}

class _SettingsSidebarState extends State<SettingsSidebar> {
  static const double _gap = 2;

  // The button that led here is gone, so the keyboard goes on from the open
  // section. Command is still held when ⌘, has opened the settings.
  final bool _takesFocus =
      InputModality.isKeyboard || HardwareKeyboard.instance.isMetaPressed;

  /// The section whose entry has the focus.
  SettingsSectionId? _focused;

  void _moveFocus(SettingsSectionId section, {required bool isHere}) {
    if (!isHere && _focused != section) return;
    setState(() => _focused = isHere ? section : null);
  }

  @override
  Widget build(BuildContext context) {
    final height = 14 + 24 * AppTextStyles.scaleOf(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: AppLocalizations.of(context)!.settings,
      child: WindowDragArea(
        child: Container(
          width: SettingsSidebar.width,
          padding: const EdgeInsets.only(top: WindowDragArea.buttonsHeight),
          color: AppPalette.of(context).mute,
          child: AppScrollEdges(
            child: AppScrollView(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EntryButton(
                    key: const Key('settingsNav-rewrite'),
                    section: null,
                    height: height,
                    onTap: widget.onClose,
                  ),
                  const SizedBox(height: 8),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Listener(
                        // The ring goes with a press, also on the open section.
                        onPointerDown: (_) => setState(() {}),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: _gap,
                          children: [
                            for (final section in SettingsSectionId.values)
                              _EntryButton(
                                key: Key('settingsNav-${section.name}'),
                                section: section,
                                height: height,
                                isSelected: section == widget.selected,
                                autofocus:
                                    _takesFocus && section == widget.selected,
                                onTap: () => widget.onSelected(section),
                                onFocusChange: (isHere) =>
                                    _moveFocus(section, isHere: isHere),
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: -_gap / 2,
                        left: 0,
                        right: 0,
                        child: _SelectionPill(
                          selected: widget.selected,
                          height: height,
                          gap: _gap,
                        ),
                      ),
                      // The entries stand so close to each other that the pill
                      // would cover a side of the ring next to it.
                      if (_focused case final section?)
                        Positioned(
                          top: section.index * (height + _gap),
                          left: 0,
                          right: 0,
                          height: height,
                          child: IgnorePointer(
                            child: AppFocusRing(
                              isShown: InputModality.isKeyboard,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryButton extends StatelessWidget {
  const _EntryButton({
    required this.section,
    required this.height,
    required this.onTap,
    super.key,
    this.isSelected = false,
    this.autofocus = false,
    this.onFocusChange,
  });

  final SettingsSectionId? section;
  final double height;
  final VoidCallback onTap;
  final bool isSelected;
  final bool autofocus;

  /// Whoever asks for this draws the ring.
  final ValueChanged<bool>? onFocusChange;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isWayBack = section == null;
    return MergeSemantics(
      child: Semantics(
        // Of a button macOS would not hear that it is the open section.
        button: isWayBack,
        inMutuallyExclusiveGroup: !isWayBack,
        checked: isWayBack ? null : isSelected,
        child: AppTap(
          onTap: onTap,
          autofocus: autofocus,
          showsRing: onFocusChange == null,
          onFocusChange: onFocusChange,
          builder: (context, state) => AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            height: height,
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: switch (state) {
                (isPressed: true, isHovered: _, isFocused: _) => Color.lerp(
                  palette.muteStrong,
                  palette.grey,
                  0.4,
                ),
                (isPressed: _, isHovered: true, isFocused: _) =>
                  palette.muteStrong,
                _ => palette.muteStrong.withValues(alpha: 0),
              },
            ),
            child: _Entry(section: section),
          ),
        ),
      ),
    );
  }
}

/// The same list once more, every entry in the full colour of its section, cut
/// to one of them. While the cut slides, a word changes its colour exactly at
/// the edge of the pill.
class _SelectionPill extends StatelessWidget {
  const _SelectionPill({
    required this.selected,
    required this.height,
    required this.gap,
  });

  final SettingsSectionId selected;
  final double height;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: selected.index.toDouble()),
          duration: AppMotion.of(context, AppMotion.move),
          curve: AppMotion.curve,
          builder: (context, index, child) => ClipRRect(
            clipper: _PillClipper(
              top: gap / 2 + index * (height + gap),
              height: height,
            ),
            child: child,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final section in SettingsSectionId.values)
                Container(
                  height: height + gap,
                  color: _hueOf(context, section, palette).solid,
                  child: _Entry(section: section, isOnPill: true),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillClipper extends CustomClipper<RRect> {
  const _PillClipper({required this.top, required this.height});

  final double top;
  final double height;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.fromLTWH(0, top, size.width, height),
    Radius.circular(height / 2),
  );

  @override
  bool shouldReclip(_PillClipper oldClipper) =>
      oldClipper.top != top || oldClipper.height != height;
}

/// The hue of an entry. The writing section has the one of the default style.
AppHue _hueOf(
  BuildContext context,
  SettingsSectionId section,
  AppPalette palette,
) => section == SettingsSectionId.writing
    ? palette.ofTone(_defaultVariantOf(context))
    : section.hueIn(palette);

CorrectionVariantKind _defaultVariantOf(BuildContext context) =>
    SettingsStatusScope.maybeOf(context)?.defaultVariant ??
    CorrectionVariantKind.balanced;

/// Sign, name, and problem of a section.
class _Entry extends StatelessWidget {
  const _Entry({required this.section, this.isOnPill = false});

  /// Null stands for the main screen.
  final SettingsSectionId? section;

  /// Whether this is the copy inside the pill of the open section.
  final bool isOnPill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    final section = this.section;
    final hue = section == null
        ? palette.neutral
        : _hueOf(context, section, palette);
    final name = section?.titleIn(l10n) ?? l10n.rewriteTab;
    final style = AppTextStyles.strongOf(
      context,
    ).copyWith(color: isOnPill ? hue.onSolid : null);
    final problem = section == null ? null : _problemOf(context, section);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 11, end: 10),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 20,
            child: OverflowBox(
              minWidth: 0,
              minHeight: 0,
              maxWidth: 22,
              maxHeight: 22,
              child: _EntrySign(
                section: section,
                color: isOnPill ? hue.onSolid : hue.line,
                isOneColour: isOnPill,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: FittedBox(
              alignment: AlignmentDirectional.centerStart,
              fit: BoxFit.scaleDown,
              // Whoever looks for a name should find one of them only.
              child: isOnPill
                  ? RichText(
                      text: TextSpan(text: name, style: style),
                      textScaler: MediaQuery.textScalerOf(context),
                    )
                  : Text(name, style: style),
            ),
          ),
          if (problem != null) ...[
            const SizedBox(width: 11),
            _ProblemMark(
              words: problem.words,
              hue: problem.hue,
              isInverted: isOnPill,
            ),
          ],
        ],
      ),
    );
  }

  static ({String words, AppHue hue})? _problemOf(
    BuildContext context,
    SettingsSectionId section,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    final status = SettingsStatusScope.maybeOf(context);
    if (status == null) return null;
    return switch (section) {
      SettingsSectionId.aiProvider => switch (status.aiProviderProblem) {
        null => null,
        AiProviderProblem.keyRejected => (
          words: l10n.apiKeyRejected,
          hue: palette.red,
        ),
        AiProviderProblem.modelMissing => (
          words: l10n.noModelSelected,
          hue: palette.pink,
        ),
        AiProviderProblem.keyMissing => (
          words: l10n.noApiKeyStatus,
          hue: palette.pink,
        ),
        AiProviderProblem.keychainLocked => (
          words: l10n.keychainUnavailable,
          hue: palette.pink,
        ),
      },
      SettingsSectionId.writing when status.isScreenshotWaiting => (
        words: l10n.screenshotWaitsForPermission,
        hue: palette.pink,
      ),
      SettingsSectionId.permissions when status.hasAccess == false => (
        words: l10n.accessibilityRequired,
        hue: palette.pink,
      ),
      _ => null,
    };
  }
}

class _EntrySign extends StatelessWidget {
  const _EntrySign({
    required this.section,
    required this.color,
    required this.isOneColour,
  });

  final SettingsSectionId? section;
  final Color color;

  /// Whether the logo gives up its own colours.
  final bool isOneColour;

  @override
  Widget build(BuildContext context) {
    final icon = switch (section) {
      null => AppIcons.arrowLeft,
      SettingsSectionId.account => AppIcons.person,
      SettingsSectionId.aiProvider => AppIcons.cloud,
      SettingsSectionId.appearance => AppIcons.sun,
      SettingsSectionId.language => AppIcons.globe,
      SettingsSectionId.shortcuts => AppIcons.command,
      SettingsSectionId.permissions => AppIcons.lock,
      SettingsSectionId.updates => AppIcons.refresh,
      SettingsSectionId.advanced => AppIcons.sliders,
      SettingsSectionId.writing || SettingsSectionId.about => null,
    };
    if (icon != null) return AppIcon(icon, size: 20, stroke: 2.2, color: color);
    if (section == SettingsSectionId.about) {
      return AppMark(
        pose: AppMarkPose.rest,
        size: 22,
        colors: isOneColour
            ? AppMarkColors(
                arcs: List.filled(6, color),
                wave: color,
                tint: color,
              )
            : AppMarkTheme.colorsOf(context),
      );
    }
    final variant = _defaultVariantOf(context);
    return SizedBox(
      width: 22,
      height: 16,
      child: ToneWave(
        key: ValueKey(variant),
        tone: variant,
        color: color,
        pen: (stroke: 2.2, period: 10),
      ),
    );
  }
}

/// An exclamation mark. The words come under the pointer and to screen
/// readers.
class _ProblemMark extends StatelessWidget {
  const _ProblemMark({
    required this.words,
    required this.hue,
    required this.isInverted,
  });

  static const double _size = 16;

  final String words;
  final AppHue hue;
  final bool isInverted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: words,
      child: Tooltip(
        message: words,
        excludeFromSemantics: true,
        // The same 6 px from the mark as from every button.
        verticalOffset: _size / 2 + 10,
        child: CustomPaint(
          size: const Size.square(_size),
          painter: _ProblemPainter(
            disc: isInverted ? hue.onSolid : hue.solid,
            sign: isInverted ? hue.solid : hue.onSolid,
          ),
        ),
      ),
    );
  }
}

class _ProblemPainter extends CustomPainter {
  const _ProblemPainter({required this.disc, required this.sign});

  final Color disc;
  final Color sign;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(const Offset(8, 8), 8, Paint()..color = disc)
      ..drawPath(
        Path()
          ..moveTo(8, 4)
          ..relativeLineTo(0, 4.5)
          ..moveTo(8, 11.7)
          ..relativeLineTo(0, 0.01),
        Paint()
          ..color = sign
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(_ProblemPainter oldDelegate) =>
      oldDelegate.disc != disc || oldDelegate.sign != sign;
}
