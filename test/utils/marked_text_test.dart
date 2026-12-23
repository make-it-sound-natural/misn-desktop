import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/marked_text.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';

void main() {
  test('keeps a removed word apart from what replaced it', () {
    expect(
      _marked('Hi! I have made it.', "Hi! I've made it."),
      "Hi! -I have-_|+I've+| made it.",
    );
    expect(
      _marked('We move on Thursday.', 'We move to Thursday.'),
      'We move -on-_|+to+| Thursday.',
    );
  });

  test('keeps the space after a word that nothing replaced', () {
    expect(
      _marked('the changes what you asked', 'the changes you asked'),
      'the changes -what-_you asked',
    );
    expect(
      _marked('this, because of that', 'this because of that'),
      'this-,- because of that',
    );
  });

  test('adds no space where the new words bring their own', () {
    expect(
      _marked('you asked, please look', 'you asked for. Take a look'),
      'you asked-, please- |+for. Take a+| look',
    );
    expect(
      _marked('on Friday, because it is', 'on Friday. The it is'),
      'on Friday-, because-|+. The+| it is',
    );
  });

  test('keeps spaces out of the field of an added word', () {
    expect(
      _marked('move release', 'move the release'),
      'move |+the+| release',
    );
  });

  test('marks no spaces', () {
    expect(_marked('Two  spaces', 'Two spaces'), 'Two spaces');
    expect(_marked('One. Two.', 'One.\n\nTwo.'), 'One.\n\nTwo.');
  });

  test('is only the new text when hardly a word was kept', () {
    const rewrite = 'Your changes are done, have a look.';
    final corrections = TextCorrections.between('I did it.', rewrite);
    expect(corrections.isNewText, isTrue);

    final text = MarkedText.of(corrections);

    expect({for (final piece in text.pieces) piece.kind}, {MarkedKind.kept});
    expect(text.rewritten(), rewrite);
  });

  test('knows where its pieces begin', () {
    final text = MarkedText.of(
      TextCorrections.between('We move on Thursday.', 'We move to Thursday.'),
    );

    final all = text.pieces.map((piece) => piece.text).join();
    for (final piece in text.pieces) {
      expect(all.indexOf(piece.text, piece.start), piece.start);
    }
    expect(all, 'We move on \u00a0to\u00a0 Thursday.');
  });

  test('leaves out of a part what is not in the rewritten text', () {
    final text = MarkedText.of(
      TextCorrections.between('We move on Thursday.', 'We move to Thursday.'),
    );

    // The text on screen is "We move on ˽to˽ Thursday."
    expect(text.rewritten(const TextRange(start: 3, end: 14)), 'move to');
    expect(text.rewritten(const TextRange(start: 9, end: 13)), 't');
    expect(text.rewritten(const TextRange(start: 8, end: 12)), '');
    expect(
      text.rewritten(const TextRange(start: 0, end: 25)),
      'We move to '
      'Thursday.',
    );
  });

  test('holds the edge of a field to the word but not in Chinese', () {
    const edge = '\u00a0';
    expect(
      _edgesOf('I made changes.', 'I made some changes.'),
      [edge, edge],
    );
    // Between two of these letters a line may end, but not before a comma.
    expect(_edgesOf('我想去那里', '我很想去那里'), [' ', ' ']);
    expect(_edgesOf('我想去，明天', '我想去玩，明天'), [' ', edge]);
  });

  test('is read in the direction of most of its words', () {
    TextDirection directionOf(String text) =>
        MarkedText.of(TextCorrections.between(text, text)).direction;

    expect(directionOf('Hi, مرحبًا, how are you?'), TextDirection.ltr);
    expect(directionOf('GitHub: مرحبًا يا فريق'), TextDirection.rtl);
    expect(directionOf('12.'), TextDirection.ltr);
  });

  test('is equal to a text with the same pieces', () {
    MarkedText text(String rewrite) =>
        MarkedText.of(TextCorrections.between('We move on Friday.', rewrite));

    expect(text('We move to Friday.'), text('We move to Friday.'));
    expect(
      text('We move to Friday.').hashCode,
      text('We move to Friday.').hashCode,
    );
    expect(text('We move to Friday.'), isNot(text('We move at Friday.')));
  });
}

/// The pieces in one line: -removed-, +added+, _ for a gap and | for an edge.
String _marked(String source, String rewrite) {
  final text = MarkedText.of(TextCorrections.between(source, rewrite));
  expect(text.rewritten(), rewrite);
  return [
    for (final (:kind, start: _, :text) in text.pieces)
      switch (kind) {
        MarkedKind.kept => text,
        MarkedKind.added => '+$text+',
        MarkedKind.removed => '-$text-',
        MarkedKind.gap => '_',
        MarkedKind.edge => '|',
      },
  ].join();
}

List<String> _edgesOf(String source, String rewrite) => [
  for (final piece in MarkedText.of(
    TextCorrections.between(source, rewrite),
  ).pieces)
    if (piece.kind == MarkedKind.edge) piece.text,
];
