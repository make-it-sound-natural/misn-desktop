import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/theme/app_cursor.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/reading_underline.dart';
import 'package:make_it_sound_natural/widgets/text_field_margin.dart';

/// One of the two text fields of the main screen. It has the shape of a speech
/// bubble whose tail points away from the middle.
class RewriteField extends StatefulWidget {
  /// Creates a field.
  const RewriteField({
    required this.label,
    required this.placeholder,
    required this.controller,
    required this.onClear,
    super.key,
    this.labelWithText,
    this.onChanged,
    this.onRestoreDraft,
    this.isReading = false,
    this.isCovered = false,
    this.isTailAtEnd = false,
    this.note,
    this.heightAtRest,
  });

  /// Name of the field.
  final String label;

  /// Name of the field while there is a text in it, by default [label].
  final String? labelWithText;

  /// Shown while it is empty.
  final String placeholder;

  /// The text.
  final TextEditingController controller;

  /// Empties the field.
  final VoidCallback onClear;

  /// Hears what the user types.
  final ValueChanged<String>? onChanged;

  /// Brings back the text that a shortcut has replaced. Null when there is
  /// none.
  final VoidCallback? onRestoreDraft;

  /// Whether the model reads the text right now.
  final bool isReading;

  /// Whether the ring button covers a bit of the lower edge. The text keeps
  /// off it.
  final bool isCovered;

  /// Whether the tail hangs near the end of the field.
  final bool isTailAtEnd;

  /// Explains the field, below the text. A low field drops it.
  final Widget? note;

  /// How high the field will be when it has come to rest, by default as high
  /// as it is. The [note] fades on the way to a height without room for it.
  final double? heightAtRest;

  @override
  State<RewriteField> createState() => _RewriteFieldState();
}

class _RewriteFieldState extends State<RewriteField> {
  /// The room for the cursor is always on the right. In a right-to-left app
  /// the lines start there, so there is room for it at both ends.
  static const EdgeInsetsDirectional _textPadding =
      EdgeInsetsDirectional.fromSTEB(AppCursor.room, 4, 12, 6);

  final _focus = FocusNode();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() => setState(() {});

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _clear() {
    widget.onClear();
    _focus.requestFocus();
  }

  void _restoreDraft() {
    widget.onRestoreDraft?.call();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final padding = EdgeInsetsDirectional.fromSTEB(
      22 - AppCursor.room,
      16,
      10,
      widget.isCovered ? 28 : 14,
    );
    // Screen readers read the name of the field and its text together. Tab
    // goes to both before it goes on to what stands beside them.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: AppFocusGroup(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _focus.hasFocus ? 1 : 0),
          duration: AppMotion.of(context, AppMotion.fast),
          builder: (context, focus, child) => CustomPaint(
            painter: _SpeechBubblePainter(
              fill: palette.mute,
              ink: palette.ink,
              focus: focus,
              isTailOnRight:
                  widget.isTailAtEnd ==
                  (Directionality.of(context) == TextDirection.ltr),
            ),
            child: child,
          ),
          child: Padding(
            padding: padding,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Eleven lines of the menu font.
                final heightForNote = 148.5 * AppTextStyles.scaleOf(context);
                final hasRoomForNote = constraints.maxHeight > heightForNote;
                final heightAtRest = widget.heightAtRest;
                final keepsRoomForNote =
                    heightAtRest == null ||
                    heightAtRest - padding.vertical > heightForNote;
                const inset = EdgeInsetsDirectional.only(
                  start: AppCursor.room,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(padding: inset, child: _buildTop()),
                    Expanded(child: _buildText(context)),
                    if (widget.note != null)
                      Padding(
                        padding: inset,
                        // It is gone before its room is.
                        child: AnimatedOpacity(
                          opacity: hasRoomForNote && keepsRoomForNote ? 1 : 0,
                          duration: AppMotion.of(context, AppMotion.fast),
                          curve: AppMotion.curve,
                          child: hasRoomForNote ? widget.note : null,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTop() => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final hasText = widget.controller.text.isNotEmpty;
      final label = widget.label;
      return _FieldTop(
        label: hasText ? widget.labelWithText ?? label : label,
        onLabelTap: _focus.requestFocus,
        onClear: hasText ? _clear : null,
        onRestoreDraft: widget.onRestoreDraft == null ? null : _restoreDraft,
      );
    },
  );

  Widget _buildText(BuildContext context) {
    final fontSize = AppearanceScope.maybePreferencesOf(context).editorFontSize;
    final style = AppTextStyles.bodyOf(
      context,
    ).copyWith(fontSize: fontSize, height: 1.5);
    final margin = _textPadding.subtract(
      const EdgeInsets.only(right: AppCursor.room),
    );
    return ReadingUnderline(
      isRunning: widget.isReading,
      text: widget.controller,
      scroll: _scroll,
      style: style,
      padding: _textPadding,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final text = widget.controller.text;
          return Stack(
            fit: StackFit.expand,
            children: [
              // The first one in any case, so that it stays the same field.
              AppScrollEdges(
                // The line that somebody types stands above it.
                belowWhileTyping: _textPadding.bottom,
                child: ClipRect(
                  child: TextFieldMargin(
                    margin: margin,
                    scrollbarInset: 3,
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      scrollController: _scroll,
                      onChanged: widget.onChanged,
                      expands: true,
                      maxLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      textDirection: _directionOf(text),
                      style: style,
                      cursorWidth: AppCursor.width,
                      cursorHeight: AppCursor.heightFor(fontSize),
                      // The field would cut the lines off at its padding,
                      // where they have not faded yet.
                      clipBehavior: Clip.none,
                      decoration: InputDecoration(contentPadding: margin),
                    ),
                  ),
                ),
              ),
              if (text.isEmpty)
                IgnorePointer(
                  child: AppScrollEdges(
                    isBelowFaded: !_focus.hasFocus,
                    child: _Placeholder(widget.placeholder, style: style),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Without a text the placeholder follows the language of the app.
  static TextDirection? _directionOf(String text) =>
      text.trim().isEmpty ? null : readingDirectionOf(text);
}

/// Says what belongs into the empty field.
///
/// It is no hint of the text field. With more lines than there is room for,
/// that would push the text up to the name of the field.
class _Placeholder extends StatelessWidget {
  const _Placeholder(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    physics: const NeverScrollableScrollPhysics(),
    padding: _RewriteFieldState._textPadding,
    child: Text(
      text,
      style: style.copyWith(color: AppPalette.of(context).dim),
    ),
  );
}

/// The name of the field, and the ways to empty it and to get an older text
/// back.
class _FieldTop extends StatelessWidget {
  const _FieldTop({
    required this.label,
    required this.onLabelTap,
    required this.onClear,
    required this.onRestoreDraft,
  });

  static const double _height = 28;

  final String label;
  final VoidCallback onLabelTap;
  final VoidCallback? onClear;
  final VoidCallback? onRestoreDraft;

  static const _buttonStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, _height)),
    maximumSize: WidgetStatePropertyAll(Size(double.infinity, _height)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      height: _height,
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLabelTap,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.strongOf(
                  context,
                ).copyWith(color: AppPalette.of(context).dim),
              ),
            ),
          ),
          if (onRestoreDraft != null)
            TextButton(
              key: const Key('rewrite-previous-draft'),
              onPressed: onRestoreDraft,
              style: _buttonStyle,
              child: Text(l10n.misnPreviousDraft),
            ),
          if (onClear != null)
            TextButton(
              onPressed: onClear,
              style: _buttonStyle,
              child: Text(l10n.clear),
            ),
        ],
      ),
    );
  }
}

/// Fill, focus frame, and tail of a field, in one shape.
class _SpeechBubblePainter extends CustomPainter {
  const _SpeechBubblePainter({
    required this.fill,
    required this.ink,
    required this.focus,
    required this.isTailOnRight,
  });

  static const double _radius = 28;
  static const double _frame = 2.5;

  /// Distance of the tail from the outer side of the field.
  static const double _tailInset = 34;

  final Color fill;
  final Color ink;

  /// How visible the focus frame is.
  final double focus;
  final bool isTailOnRight;

  @override
  void paint(Canvas canvas, Size size) {
    if (isTailOnRight) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final outline = _outlineOf(size);
    canvas.drawPath(outline, Paint()..color = fill);
    if (focus == 0) return;
    // The outer half of the line is cut off, so the frame lies inside of the
    // shape all the way around, along the tail as well.
    canvas
      ..clipPath(outline)
      ..drawPath(
        outline,
        Paint()
          ..color = ink.withValues(alpha: ink.a * focus)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2 * _frame,
      );
  }

  /// The field and its tail, which hangs near the left side, as one shape.
  static Path _outlineOf(Size size) {
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(_radius),
    );
    final tail = Path()
      ..moveTo(3, -4)
      ..lineTo(3, 1)
      ..cubicTo(3, 9, 2, 15, 0.8, 19.5)
      ..cubicTo(0.2, 22, 2.4, 23.7, 4.7, 22.6)
      ..cubicTo(17, 17, 30, 8, 45, 0)
      ..lineTo(45, -4)
      ..close();
    return Path.combine(
      PathOperation.union,
      Path()..addRRect(body),
      tail.shift(Offset(_tailInset, size.height)),
    );
  }

  @override
  bool shouldRepaint(_SpeechBubblePainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.ink != ink ||
      oldDelegate.focus != focus ||
      oldDelegate.isTailOnRight != isTailOnRight;
}
