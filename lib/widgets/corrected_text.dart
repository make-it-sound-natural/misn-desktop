import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';

/// A rewritten text with its corrections marked, the way an editor does it.
///
/// Removed words are struck through and stand before the words that replaced
/// them. Selecting and copying takes only the rewritten text.
class CorrectedText extends StatefulWidget {
  /// Creates the marked text of [corrections].
  const CorrectedText({
    required this.corrections,
    required this.style,
    required this.removedStyle,
    required this.addedStyle,
    super.key,
  });

  /// What to show.
  final TextCorrections corrections;

  /// Of the words that stayed.
  final TextStyle style;

  /// Added to [style] for removed words.
  final TextStyle removedStyle;

  /// Added to [style] for new words.
  final TextStyle addedStyle;

  @override
  State<CorrectedText> createState() => _CorrectedTextState();
}

class _CorrectedTextState extends State<CorrectedText> {
  late final _delegate = _RewrittenOnly(() => widget.corrections);

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: SelectionContainer(
        delegate: _delegate,
        child: Text.rich(
          TextSpan(
            style: widget.style,
            children: [
              for (final span in widget.corrections.spans)
                ...switch (span) {
                  KeptSpan(:final text) => [TextSpan(text: text)],
                  ChangedSpan(:final removed, :final added) => [
                    TextSpan(text: removed, style: widget.removedStyle),
                    TextSpan(text: added, style: widget.addedStyle),
                  ],
                },
            ],
          ),
          semanticsLabel: _rewritten(widget.corrections),
        ),
      ),
    );
  }
}

/// Leaves the removed words out of what is copied.
class _RewrittenOnly extends StaticSelectionContainerDelegate {
  _RewrittenOnly(this._corrections);

  final ValueGetter<TextCorrections> _corrections;

  @override
  SelectedContent? getSelectedContent() {
    final range = getSelection();
    if (range == null) return null;
    final text = _rewritten(
      _corrections(),
      from: math.min(range.startOffset, range.endOffset),
      to: math.max(range.startOffset, range.endOffset),
    );
    return text.isEmpty ? null : SelectedContent(plainText: text);
  }
}

/// The rewritten text between two places of the text on screen, which has the
/// removed words in it.
String _rewritten(TextCorrections corrections, {int from = 0, int? to}) {
  final result = StringBuffer();
  var place = 0;
  void add(String text) {
    final start = math.max(from - place, 0);
    final end = math.min((to ?? place + text.length) - place, text.length);
    if (start < end) result.write(text.substring(start, end));
    place += text.length;
  }

  for (final span in corrections.spans) {
    switch (span) {
      case KeptSpan(:final text):
        add(text);
      case ChangedSpan(:final removed, :final added):
        place += removed.length;
        add(added);
    }
  }
  return result.toString();
}
