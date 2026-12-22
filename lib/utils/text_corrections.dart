import 'dart:math' as math;
import 'dart:typed_data';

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
    for (final edit in _foldSpaces(_diff(_words(source), _words(rewritten)))) {
      switch (edit.kind) {
        case _EditKind.keep:
          kept += _letters(edit.text);
          spans.add(KeptSpan(edit.text));
        case _EditKind.remove:
          _addRemoved(spans, edit.text);
        case _EditKind.add:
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

enum _EditKind { keep, remove, add }

typedef _Edit = ({_EditKind kind, String text});

/// Collects edits and joins neighbours of the same kind.
class _Edits {
  final List<_Edit> list = [];

  void push(_EditKind kind, String text) {
    if (text.isEmpty) return;
    if (list.isNotEmpty && list.last.kind == kind) {
      list.last = (kind: kind, text: list.last.text + text);
    } else {
      list.add((kind: kind, text: text));
    }
  }
}

/// The table below grows with the product of both lengths. Above this size,
/// about two thousand words, the changed part is shown as one replacement.
const int _maxCells = 16 * 1024 * 1024;

/// Longest common subsequence of the words [a] and [b].
List<_Edit> _diff(List<String> a, List<String> b) {
  var start = 0;
  final shorter = math.min(a.length, b.length);
  while (start < shorter && a[start] == b[start]) {
    start++;
  }
  var end = 0;
  while (end < shorter - start &&
      a[a.length - 1 - end] == b[b.length - 1 - end]) {
    end++;
  }

  final edits = _Edits()..push(_EditKind.keep, a.take(start).join());
  final n = a.length - start - end;
  final m = b.length - start - end;
  if ((n + 1) * (m + 1) > _maxCells) {
    edits
      ..push(_EditKind.remove, a.sublist(start, start + n).join())
      ..push(_EditKind.add, b.sublist(start, start + m).join());
  } else {
    _pushChanged(
      edits,
      a.sublist(start, start + n),
      b.sublist(start, start + m),
    );
  }
  return (edits..push(_EditKind.keep, a.skip(a.length - end).join())).list;
}

void _pushChanged(_Edits edits, List<String> a, List<String> b) {
  final width = b.length + 1;
  // common[i * width + j]: how many words a[i…] and b[j…] share at best.
  final common = Uint16List((a.length + 1) * width);
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      common[i * width + j] = a[i] == b[j]
          ? common[(i + 1) * width + j + 1] + 1
          : math.max(common[(i + 1) * width + j], common[i * width + j + 1]);
    }
  }
  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      edits.push(_EditKind.keep, a[i]);
      i++;
      j++;
    } else if (i < a.length &&
        (j >= b.length ||
            common[(i + 1) * width + j] >= common[i * width + j + 1])) {
      edits.push(_EditKind.remove, a[i++]);
    } else {
      edits.push(_EditKind.add, b[j++]);
    }
  }
}

/// Lone spaces between two changes only add noise: they join the changes. What
/// was removed always comes before what replaced it.
List<_Edit> _foldSpaces(List<_Edit> edits) {
  final folded = _Edits();
  var removed = '';
  var added = '';
  void flush() {
    folded
      ..push(_EditKind.remove, removed)
      ..push(_EditKind.add, added);
    removed = '';
    added = '';
  }

  for (final (index, edit) in edits.indexed) {
    switch (edit.kind) {
      case _EditKind.remove:
        removed += edit.text;
      case _EditKind.add:
        added += edit.text;
      case _EditKind.keep:
        final isSpace = edit.text.trim().isEmpty && !edit.text.contains('\n');
        final isBetween = index > 0 && index < edits.length - 1;
        if (isSpace && isBetween && (removed + added).isNotEmpty) {
          removed += edit.text;
          added += edit.text;
        } else {
          flush();
          folded.push(_EditKind.keep, edit.text);
        }
    }
  }
  flush();
  return folded.list;
}
