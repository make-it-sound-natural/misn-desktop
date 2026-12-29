import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:make_it_sound_natural/theme/app_cursor.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';

/// A text field of a dialog with its name inside the box.
///
/// The line below the box is always there, also when it is empty. It says what
/// belongs into the field or what is wrong with it, and nothing moves when
/// that changes.
///
/// With a [requiredText] that word stands at the end of the name line while the
/// field is empty. It turns pink once the user has skipped the field.
class AppFieldBox extends StatelessWidget {
  /// Creates a field for the text of [controller].
  const AppFieldBox({
    required this.label,
    required this.controller,
    super.key,
    this.focusNode,
    this.hint,
    this.note,
    this.error,
    this.errorKey,
    this.alert,
    this.requiredText,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.lines = 1,
    this.onChanged,
    this.onSubmitted,
  });

  /// Name of the field.
  final String label;

  /// The text.
  final TextEditingController controller;

  /// Focus node, for forms that send the focus to the first wrong field.
  final FocusNode? focusNode;

  /// An example that stands in the empty field.
  final String? hint;

  /// The line below the field.
  final String? note;

  /// What is wrong. It stands in the line below and turns the field red.
  final String? error;

  /// The key of the line below as long as it says what is wrong.
  final Key? errorKey;

  /// Why the field cannot be used now. It stands in the line below in pink.
  final String? alert;

  /// The word that says that the field must be filled. It is there while the
  /// field has no words and nothing is wrong with it.
  final String? requiredText;

  /// Whether dots stand for the letters.
  final bool obscureText;

  /// Whether the field can be used.
  final bool enabled;

  /// Whether the field takes the focus when the dialog opens.
  final bool autofocus;

  /// How many lines the field shows. A longer text scrolls.
  final int lines;

  /// Is told about every change of the text.
  final ValueChanged<String>? onChanged;

  /// Is told about Enter in a field with one line. The focus stays there.
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    final alert = this.alert;
    final palette = AppPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFieldFrame(
          isEnabled: enabled,
          isWrong: error != null,
          showsPointer: true,
          child: Semantics(
            // Screen readers go through the parts of one box in the order of
            // their sort keys.
            container: requiredText != null,
            explicitChildNodes: requiredText != null,
            child: Stack(
              children: [
                Semantics(
                  sortKey: requiredText == null
                      ? null
                      : const OrdinalSortKey(1),
                  label: label,
                  hint: error ?? alert ?? note,
                  child: _Input(this),
                ),
                PositionedDirectional(
                  start: _inset,
                  end: _inset,
                  top: _labelTop,
                  child: IgnorePointer(child: _NameLine(this)),
                ),
              ],
            ),
          ),
        ),
        AppFieldNote(
          key: error == null ? null : errorKey,
          text: error ?? alert ?? note,
          color: error != null
              ? palette.red.ink
              : alert != null
              ? palette.pink.ink
              : null,
          isNews: error != null,
        ),
      ],
    );
  }

  static const double _inset = 20;
  static const double _labelTop = 10;
  static const double _above = 1;
  static const double _below = 9;

  /// The room above and below a single line under the name. It stands in the
  /// middle of a certain height, and so does the value of a select.
  static ({double above, double below}) lineRoomOf(BuildContext context) {
    final style = AppTextStyles.sayOf(context);
    final height = 18 + 16 * AppTextStyles.scaleOf(context);
    final line = style.fontSize! * style.height!;
    final spare = math.max<double>(0, height - _above - _below - line) / 2;
    return (above: _above + spare, below: _below + spare);
  }

  static TextStyle _labelStyleOf(BuildContext context) => AppTextStyles.smallOf(
    context,
  ).copyWith(fontWeight: FontWeight.w500, height: 1.4);
}

/// The name of the field, and at its end the word that says it is required.
/// When there is no room for both, the name is cut off.
class _NameLine extends StatelessWidget {
  const _NameLine(this.box);

  final AppFieldBox box;

  @override
  Widget build(BuildContext context) {
    final requiredText = box.requiredText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Text(
              box.label,
              style: AppFieldBox._labelStyleOf(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (requiredText != null)
          _SkipWatch(
            controller: box.controller,
            builder: (context, {required isEmpty, required isSkipped}) =>
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.fade),
                  transitionBuilder: AppMotion.fadeOver,
                  // A word that fades out is gone for screen readers at once.
                  layoutBuilder: (shown, leaving) => Stack(
                    alignment: Alignment.center,
                    children: [
                      for (final word in leaving) ExcludeSemantics(child: word),
                      ?shown,
                    ],
                  ),
                  child: box.error == null && isEmpty
                      ? _RequiredWord(
                          requiredText,
                          name: box.label,
                          isSkipped: isSkipped,
                        )
                      : const SizedBox.shrink(),
                ),
          ),
      ],
    );
  }
}

/// Tells whether the field is empty, and whether the user has left it empty for
/// another control. It has to stand inside the [Focus] of the field's frame.
///
/// Only a control that Tab can reach counts. The focus also leaves the field
/// for a click on an empty spot, for another app, and when the dialog closes.
class _SkipWatch extends StatefulWidget {
  const _SkipWatch({required this.controller, required this.builder});

  final TextEditingController controller;

  final Widget Function(
    BuildContext context, {
    required bool isEmpty,
    required bool isSkipped,
  })
  builder;

  @override
  State<_SkipWatch> createState() => _SkipWatchState();
}

class _SkipWatchState extends State<_SkipWatch> {
  /// The node of the frame, which has the focus while the field has it.
  late final FocusNode _field;

  /// Whether the field had the focus since the user last went elsewhere.
  bool _isVisited = false;

  bool _isSkipped = false;

  bool get _isEmpty => widget.controller.text.trim().isEmpty;

  @override
  void initState() {
    super.initState();
    _field = Focus.of(context, createDependency: false);
    _isVisited = _field.hasFocus;
    FocusManager.instance.addListener(_onFocus);
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(_SkipWatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onText);
    widget.controller.addListener(_onText);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  void _onFocus() {
    if (_field.hasFocus) {
      _isVisited = true;
      return;
    }
    final other = FocusManager.instance.primaryFocus;
    if (!_isVisited || other == null || !_isControl(other)) return;
    _isVisited = false;
    if (_isEmpty) setState(() => _isSkipped = true);
  }

  /// Whether Tab can reach [node] in the dialog of this field.
  bool _isControl(FocusNode node) =>
      node is! FocusScopeNode &&
      !node.skipTraversal &&
      node.enclosingScope == _field.enclosingScope;

  /// A field with words starts over.
  void _onText() => setState(() => _isSkipped = _isSkipped && _isEmpty);

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, isEmpty: _isEmpty, isSkipped: _isSkipped);
}

class _RequiredWord extends StatelessWidget {
  const _RequiredWord(
    this.text, {
    required this.name,
    required this.isSkipped,
  });

  final String text;

  /// Name of the field, which screen readers hear with the word.
  final String name;

  final bool isSkipped;

  @override
  Widget build(BuildContext context) {
    final style = AppFieldBox._labelStyleOf(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12),
      // Flutter gives VoiceOver on macOS neither the label nor the hint of a
      // text field (flutter#120779, flutter#192782), so the required word also
      // announces the field name.
      child: Semantics(
        sortKey: const OrdinalSortKey(0),
        container: true,
        label: '$name, $text',
        excludeSemantics: true,
        child: AnimatedDefaultTextStyle(
          duration: AppMotion.of(context, AppMotion.fade),
          style: style.copyWith(
            fontWeight: isSkipped ? FontWeight.w500 : FontWeight.w400,
            color: isSkipped
                ? AppPalette.of(context).pink.ink
                : AppPalette.of(context).dim,
          ),
          maxLines: 1,
          child: Text(text),
        ),
      ),
    );
  }
}

/// The text field. It covers the whole box, so a click on the name works too.
class _Input extends StatelessWidget {
  const _Input(this.box);

  final AppFieldBox box;

  /// Space between the edge of the box and the line with the text.
  EdgeInsets _paddingOf(BuildContext context) {
    final label = AppFieldBox._labelStyleOf(context);
    final name = AppFieldBox._labelTop + label.fontSize! * label.height!;
    final room = box.lines == 1
        ? AppFieldBox.lineRoomOf(context)
        : (above: AppFieldBox._above, below: AppFieldBox._below);
    return EdgeInsets.fromLTRB(
      AppFieldBox._inset,
      name + room.above,
      AppFieldBox._inset - AppCursor.room,
      room.below,
    );
  }

  /// What somebody types runs the way its letters do.
  TextDirection? _directionOf(String text) {
    if (text.isEmpty) return null;
    return readingDirectionOf(text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final style = AppTextStyles.sayOf(context);
    final hint = box.hint;
    return ValueListenableBuilder(
      valueListenable: box.controller,
      builder: (context, value, _) => TextField(
        controller: box.controller,
        focusNode: box.focusNode,
        enabled: box.enabled,
        autofocus: box.autofocus,
        obscureText: box.obscureText,
        autocorrect: false,
        enableSuggestions: false,
        minLines: box.lines,
        maxLines: box.lines,
        style: style.copyWith(color: box.enabled ? palette.ink : palette.dim),
        textDirection: _directionOf(value.text),
        cursorWidth: AppCursor.width,
        cursorHeight: AppCursor.heightFor(style.fontSize!),
        decoration: InputDecoration(
          hint: hint == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: AppCursor.room),
                  child: Text(
                    hint,
                    style: style.copyWith(color: palette.dim),
                    maxLines: box.lines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          contentPadding: _paddingOf(context),
        ),
        // The name above and the line below come into view with the text.
        scrollPadding: EdgeInsets.all(40 * AppTextStyles.scaleOf(context)),
        onChanged: box.onChanged,
        onEditingComplete: box.controller.clearComposing,
        onSubmitted: box.onSubmitted,
      ),
    );
  }
}
