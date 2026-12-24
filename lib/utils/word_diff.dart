import 'dart:math' as math;
import 'dart:typed_data';

/// What became of a stretch of words.
enum WordEditKind {
  /// Both texts have it.
  keep,

  /// Only the old text has it.
  remove,

  /// Only the new text has it.
  add,
}

/// A stretch of words, and what became of it.
typedef WordEdit = ({WordEditKind kind, String text});

/// Collects edits and joins neighbours of the same kind.
class WordEdits {
  final List<WordEdit> _finished = [];
  final StringBuffer _text = StringBuffer();
  WordEditKind? _kind;

  /// Adds words to the end.
  void push(WordEditKind kind, String text) {
    if (text.isEmpty) return;
    if (kind != _kind) _finish();
    _kind = kind;
    _text.write(text);
  }

  void _finish() {
    if (_kind case final kind?) {
      _finished.add((kind: kind, text: _text.toString()));
    }
    _text.clear();
    _kind = null;
  }

  /// The edits in the order in which they were added.
  List<WordEdit> get list {
    _finish();
    return _finished;
  }
}

/// Compares two texts that are cut into words: what has to be removed from [a]
/// and what has to be added to it to get [b].
List<WordEdit> compareWords(List<String> a, List<String> b) {
  final edits = WordEdits();
  _compare(edits, a, b);
  return edits.list;
}

/// A table of this size, for two texts of about a thousand words and spaces,
/// is filled within a few milliseconds. A larger one, for each of the four
/// variants, would hold up the frame that shows them.
const int _largestTable = 1 << 20;

void _compare(WordEdits edits, List<String> a, List<String> b) {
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
  edits.push(WordEditKind.keep, a.take(start).join());
  _compareMiddle(
    edits,
    a.sublist(start, a.length - end),
    b.sublist(start, b.length - end),
  );
  edits.push(WordEditKind.keep, a.skip(a.length - end).join());
}

/// Long texts are compared part by part, between words that surely belong
/// together. A long part without such words, a translation for example, counts
/// as replaced.
void _compareMiddle(WordEdits edits, List<String> a, List<String> b) {
  if ((a.length + 1) * (b.length + 1) <= _largestTable) {
    return _compareWithTable(edits, a, b);
  }

  final landmarks = _landmarks(a, b);
  if (landmarks.isEmpty) {
    edits
      ..push(WordEditKind.remove, a.join())
      ..push(WordEditKind.add, b.join());
    return;
  }
  var (i, j) = (0, 0);
  for (final (nextI, nextJ) in landmarks) {
    _compare(edits, a.sublist(i, nextI), b.sublist(j, nextJ));
    edits.push(WordEditKind.keep, a[nextI]);
    (i, j) = (nextI + 1, nextJ + 1);
  }
  _compare(edits, a.sublist(i), b.sublist(j));
}

/// Longest common subsequence of the words [a] and [b].
void _compareWithTable(WordEdits edits, List<String> a, List<String> b) {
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
      edits.push(WordEditKind.keep, a[i]);
      i++;
      j++;
    } else if (i < a.length &&
        (j >= b.length ||
            common[(i + 1) * width + j] >= common[i * width + j + 1])) {
      edits.push(WordEditKind.remove, a[i++]);
    } else {
      edits.push(WordEditKind.add, b[j++]);
    }
  }
}

/// A word's place in both texts.
typedef _Pair = (int, int);

/// Places of words that stand once in [a] and once in [b], as many as follow
/// each other in the same order in both.
List<_Pair> _landmarks(List<String> a, List<String> b) {
  final inB = _placesOfSingles(b);
  final pairs = [
    for (final MapEntry(key: word, value: i) in _placesOfSingles(a).entries)
      if (inB[word] case final j?) (i, j),
  ];

  // chains[n]: of all chains with n + 1 pairs, the end of the one that leaves
  // the most room for others.
  final chains = <int>[];
  final before = List<int>.filled(pairs.length, -1);
  for (final (index, pair) in pairs.indexed) {
    var low = 0;
    var high = chains.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (pairs[chains[middle]].$2 < pair.$2) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low > 0) before[index] = chains[low - 1];
    if (low == chains.length) {
      chains.add(index);
    } else {
      chains[low] = index;
    }
  }
  final longest = <_Pair>[];
  for (var at = chains.lastOrNull ?? -1; at >= 0; at = before[at]) {
    longest.add(pairs[at]);
  }
  return longest.reversed.toList();
}

/// Where the words are that come only once, in the order of the text.
Map<String, int> _placesOfSingles(List<String> words) {
  final places = <String, int>{};
  for (final (i, word) in words.indexed) {
    places[word] = places.containsKey(word) ? -1 : i;
  }
  return places..removeWhere((_, place) => place < 0);
}
