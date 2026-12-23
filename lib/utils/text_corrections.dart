import 'dart:math' as math;

import 'package:make_it_sound_natural/utils/word_diff.dart';

/// A stretch of a rewritten text: kept as it was, or changed.
sealed class CorrectedSpan {
  const CorrectedSpan();
}

/// Words that the source text and the rewrite share.
final class KeptSpan extends CorrectedSpan {
  /// Creates a stretch that nobody touched.
  const KeptSpan(this.text);

  /// The shared words.
  final String text;
}

/// Words that were removed, added, or replaced.
final class ChangedSpan extends CorrectedSpan {
  /// Creates a correction.
  const ChangedSpan({this.removed = '', this.added = ''});

  /// What stood here in the source text.
  final String removed;

  /// What stands here now.
  final String added;
}

/// The difference between a text and its rewrite, word by word.
class TextCorrections {
  const TextCorrections._({
    required this.spans,
    required this.count,
    required this.isNewText,
  });

  /// Compares [rewritten] with the [source] it was made from.
  factory TextCorrections.between(String source, String rewritten) {
    final spans = <CorrectedSpan>[];
    var kept = 0;
    final edits = compareWords(_words(source), _words(rewritten));
    for (final edit in _foldSpaces(edits)) {
      switch (edit.kind) {
        case WordEditKind.keep:
          kept += _letters(edit.text);
          spans.add(KeptSpan(edit.text));
        case WordEditKind.remove:
          _addRemoved(spans, edit.text);
        case WordEditKind.add:
          _addAdded(spans, edit.text);
      }
    }
    final longest = math.max(_letters(source), _letters(rewritten));
    return TextCorrections._(
      spans: List.unmodifiable(spans),
      count: spans
          .whereType<ChangedSpan>()
          .where((span) => (span.removed + span.added).trim().isNotEmpty)
          .length,
      isNewText: kept < _keptShareOfNewText * longest,
    );
  }

  /// The rewritten text in order, with the removed words at their old places.
  final List<CorrectedSpan> spans;

  /// How many places were corrected.
  final int count;

  /// Whether hardly a word was kept, so that marking single words is no help.
  final bool isNewText;

  static const _keptShareOfNewText = 0.25;
}

/// In "look when you will have" → "take a look when you have" a lone short word
/// between two replacements belongs to them. Shown as kept, it would only split
/// one correction into two.
void _addRemoved(List<CorrectedSpan> spans, String text) {
  if (spans.length >= 2) {
    final before = spans[spans.length - 2];
    final between = spans.last;
    if (before is ChangedSpan &&
        before.removed.isNotEmpty &&
        before.added.isNotEmpty &&
        between is KeptSpan &&
        _shortWord.hasMatch(between.text)) {
      spans
        ..removeLast()
        ..last = ChangedSpan(
          removed: before.removed + between.text + text,
          added: before.added + between.text,
        );
      return;
    }
  }
  spans.add(ChangedSpan(removed: text));
}

/// What was added stands beside what it replaces.
void _addAdded(List<CorrectedSpan> spans, String text) {
  final last = spans.lastOrNull;
  if (last is ChangedSpan && last.removed.isNotEmpty) {
    spans.last = ChangedSpan(removed: last.removed, added: last.added + text);
  } else {
    spans.add(ChangedSpan(added: text));
  }
}

final _shortWord = RegExp(r'^\s*\p{L}{1,2}\s*$', unicode: true);
final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

// Chinese and Japanese put no spaces between words, so there every character
// is compared on its own.
const String _noSpaces =
    r'\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}';
final _word = RegExp(
  '\\s+|[.,!?;:]+|[$_noSpaces]|[^\\s.,!?;:$_noSpaces]+',
  unicode: true,
);

int _letters(String text) => _letter.allMatches(text).length;

List<String> _words(String text) => [
  for (final match in _word.allMatches(text)) match[0]!,
];

/// Lone spaces between two changes only add noise: they join the changes. What
/// was removed always comes before what replaced it.
List<WordEdit> _foldSpaces(List<WordEdit> edits) {
  final folded = WordEdits();
  var removed = '';
  var added = '';
  void flush() {
    folded
      ..push(WordEditKind.remove, removed)
      ..push(WordEditKind.add, added);
    removed = '';
    added = '';
  }

  for (final (index, edit) in edits.indexed) {
    switch (edit.kind) {
      case WordEditKind.remove:
        removed += edit.text;
      case WordEditKind.add:
        added += edit.text;
      case WordEditKind.keep:
        final isSpace = edit.text.trim().isEmpty && !edit.text.contains('\n');
        final isBetween = index > 0 && index < edits.length - 1;
        if (isSpace && isBetween && (removed + added).isNotEmpty) {
          removed += edit.text;
          added += edit.text;
        } else {
          flush();
          folded.push(WordEditKind.keep, edit.text);
        }
    }
  }
  flush();
  return folded.list;
}
