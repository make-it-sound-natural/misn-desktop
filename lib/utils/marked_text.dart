import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:make_it_sound_natural/utils/text_corrections.dart';

/// How a piece of a [MarkedText] came there.
enum MarkedKind {
  /// Stands in the rewritten text as it stood in the source.
  kept,

  /// Is new in the rewritten text.
  added,

  /// Stood in the source text only.
  removed,

  /// Only keeps a removed word apart from its neighbours.
  gap,

  /// Room for the edge of the field that is painted behind an added word.
  edge,
}

/// A stretch of a [MarkedText], and the number of characters before it.
typedef MarkedPiece = ({MarkedKind kind, int start, String text});

/// Corrections as they stand on the screen: the rewritten text, the removed
/// words before what replaced them, and some spaces between them that belong to
/// neither text.
@immutable
class MarkedText {
  /// Writes down [corrections]. The removed words are left out when hardly a
  /// word was kept: they would be a second text between the lines.
  factory MarkedText.of(TextCorrections corrections) {
    final pieces = _Pieces();
    for (final span in corrections.spans) {
      switch (span) {
        case KeptSpan(:final text):
          pieces.add(MarkedKind.kept, text);
        case ChangedSpan(:final added) when corrections.isNewText:
          pieces.add(MarkedKind.kept, added);
        case ChangedSpan(:final removed, :final added):
          _addRemoved(pieces, removed, before: added);
          _addAdded(pieces, added);
      }
    }
    return MarkedText._(pieces.done());
  }

  const MarkedText._(this.pieces);

  /// All of the text, in order.
  final List<MarkedPiece> pieces;

  /// Where the rewritten text begins to be read: at the side of its first
  /// letter, whatever the language of the app is.
  TextDirection get direction =>
      Bidi.startsWithRtl(rewritten()) ? TextDirection.rtl : TextDirection.ltr;

  /// The rewritten text, or what of it stands in a [part] of this text.
  String rewritten([TextRange? part]) {
    final result = StringBuffer();
    for (final (:kind, :start, :text) in pieces) {
      if (kind != MarkedKind.kept && kind != MarkedKind.added) continue;
      if (part == null) {
        result.write(text);
      } else {
        final from = (part.start - start).clamp(0, text.length);
        final to = (part.end - start).clamp(0, text.length);
        result.write(text.substring(from, to));
      }
    }
    return result.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is MarkedText && listEquals(other.pieces, pieces);

  @override
  int get hashCode => Object.hashAll(pieces);
}

void _addRemoved(_Pieces pieces, String removed, {required String before}) {
  final (space, word, spaceAfter) = _trim(removed);
  if (word.isEmpty) return;
  pieces
    ..add(MarkedKind.gap, space)
    ..add(MarkedKind.removed, word);
  if (before.isEmpty) {
    pieces.add(MarkedKind.gap, spaceAfter);
  } else if (!_startsApart.hasMatch(before)) {
    pieces.add(MarkedKind.gap, ' ');
  }
}

void _addAdded(_Pieces pieces, String added) {
  final (space, word, spaceAfter) = _trim(added);
  pieces.add(MarkedKind.kept, space);
  if (word.isNotEmpty) {
    pieces
      ..add(MarkedKind.edge, _edge)
      ..add(MarkedKind.added, word)
      ..add(MarkedKind.edge, _edge);
  }
  pieces.add(MarkedKind.kept, spaceAfter);
}

/// A space at which no line ends, so that the edge stays with its word.
const _edge = '\u00a0';

/// A space or a comma needs no space before it.
final _startsApart = RegExp(r'^[\s\p{P}]', unicode: true);

/// The space before a text, the text, and the space after it.
(String, String, String) _trim(String text) {
  final word = text.trim();
  final start = text.indexOf(word);
  return (
    text.substring(0, start),
    word,
    text.substring(start + word.length),
  );
}

class _Pieces {
  final List<MarkedPiece> _list = [];
  int _length = 0;

  void add(MarkedKind kind, String text) {
    if (text.isEmpty) return;
    _list.add((kind: kind, start: _length, text: text));
    _length += text.length;
  }

  List<MarkedPiece> done() {
    for (var i = 1; i < _list.length - 1; i++) {
      final (:kind, :start, text: _) = _list[i];
      if (kind == MarkedKind.edge &&
          _mayBreak(_list[i - 1].text, _list[i + 1].text)) {
        _list[i] = (kind: kind, start: start, text: ' ');
      }
    }
    return List.unmodifiable(_list);
  }
}

/// Whether a line may end between two texts without a space: Chinese and
/// Japanese allow it between any two letters.
bool _mayBreak(String before, String after) => _unspaced.hasMatch(
  String.fromCharCodes([before.runes.last, after.runes.first]),
);

final _unspaced = RegExp(
  r'^(?=.*[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}])[^\s\p{P}]+$',
  unicode: true,
);
