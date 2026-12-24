import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';

void main() {
  group('TextCorrections.between', () {
    test('finds nothing to correct in the same text', () {
      final corrections = TextCorrections.between('All good.', 'All good.');

      expect(corrections.count, 0);
      expect(corrections.isNewText, isFalse);
      expect(_marked(corrections), 'All good.');
    });

    test('puts what was removed before what replaced it', () {
      final corrections = TextCorrections.between(
        'because tests is still red',
        'because the tests are still failing',
      );

      expect(
        _marked(corrections),
        'because (+the )tests (-is+are) still (-red+failing)',
      );
      expect(corrections.count, 3);
    });

    test('joins corrections with only spaces between them', () {
      final corrections = TextCorrections.between(
        'please look at this',
        'have a look at this',
      );

      expect(_marked(corrections), '(-please+have a) look at this');
    });

    test('takes a lone short word into the corrections around it', () {
      final corrections = TextCorrections.between(
        'when you will have a time.',
        'when you get a chance.',
      );

      expect(
        _marked(corrections),
        'when you (-will have a time+get a chance).',
      );
      expect(corrections.count, 1);
    });

    test('marks punctuation on its own', () {
      final corrections = TextCorrections.between('Hi, all', 'Hi! All');

      expect(_marked(corrections), 'Hi(-, all+! All)');
    });

    test('keeps line breaks and does not count changed spaces', () {
      final corrections = TextCorrections.between(
        'Hi team,\nit works',
        'Hi team,\n\nit works',
      );

      expect(corrections.count, 0);
      expect(_rewritten(corrections), 'Hi team,\n\nit works');
    });

    test('compares Chinese and Japanese character by character', () {
      final corrections = TextCorrections.between('我明天去上海', '我后天去上海');

      expect(_marked(corrections), '我(-明+后)天去上海');
      expect(corrections.isNewText, isFalse);
    });

    test('tells when hardly a word was kept', () {
      final corrections = TextCorrections.between(
        'can u send me that file pls',
        'Would you mind forwarding the document?',
      );

      expect(corrections.isNewText, isTrue);
    });

    test('handles empty texts', () {
      expect(TextCorrections.between('', '').spans, isEmpty);
      expect(_marked(TextCorrections.between('', 'New')), '(+New)');
      expect(_marked(TextCorrections.between('Old', '')), '(-Old)');
    });

    test('never loses or invents text', () {
      final random = math.Random(7);
      const words = ['a', 'the', 'red', ' ', ' ', '\n', ', ', '.', 'да', '天'];
      String text() => [
        for (var i = random.nextInt(24); i > 0; i--)
          words[random.nextInt(words.length)],
      ].join();

      for (var run = 0; run < 500; run++) {
        final source = text();
        final rewritten = text();
        final corrections = TextCorrections.between(source, rewritten);

        expect(_source(corrections), source);
        expect(_rewritten(corrections), rewritten);
      }
    });

    test('finds the few corrections of a very long text', () {
      final words = [for (var i = 0; i < 6000; i++) _wordNumber(i)];
      final source = words.join(' ');
      words[20] = 'here';
      words[5900] = 'there';

      final corrections = TextCorrections.between(source, words.join(' '));

      expect(corrections.count, 2);
      expect(corrections.isNewText, isFalse);
      expect(_source(corrections), source);
      expect(_rewritten(corrections), words.join(' '));
    });

    test('compares long texts as well as short ones', () {
      final random = math.Random(3);
      final source = [for (var i = 0; i < 2400; i++) _wordNumber(i)];
      final rewritten = [
        for (final (i, word) in source.indexed)
          if (i % 9 != 4) word else if (random.nextBool()) 'other$i',
      ];

      final corrections = TextCorrections.between(
        source.join(' '),
        rewritten.join(' '),
      );

      expect(corrections.isNewText, isFalse);
      expect(_source(corrections), source.join(' '));
      expect(_rewritten(corrections), rewritten.join(' '));
      final kept = corrections.spans.whereType<KeptSpan>();
      expect(
        kept.map((span) => span.text).join(' ').split(RegExp(' +')).length,
        greaterThan(0.85 * source.length),
      );
    });

    test('does not search a long translation for shared words', () {
      final source = [for (var i = 0; i < 400; i++) 'quelle$i 12 12'];
      final rewritten = [for (var i = 0; i < 400; i++) 'source$i 12 12'];

      final corrections = TextCorrections.between(
        source.join(' '),
        '${rewritten.join(' ')}.',
      );

      expect(corrections.isNewText, isTrue);
      expect(corrections.spans.whereType<KeptSpan>(), isEmpty);
    });

    test('shows a very long changed text as one replacement', () {
      final source = 'one two three '.padRight(14 * 1500, 'one two three ');
      final rewritten = 'six five four '.padRight(14 * 1500, 'six five four ');

      final corrections = TextCorrections.between(source, rewritten);

      expect(corrections.isNewText, isTrue);
      expect(_rewritten(corrections), rewritten);
    });
  });
}

/// Some words come again and again, most of them only once in a while.
String _wordNumber(int i) => switch (i % 5) {
  0 => 'the',
  1 => 'and',
  _ => 'word${i * 7919 % 4001}',
};

/// The corrections as one line: `(-removed+added)`, spaces at the edges aside.
String _marked(TextCorrections corrections) => corrections.spans.map((span) {
  switch (span) {
    case KeptSpan(:final text):
      return text;
    case ChangedSpan(:final removed, :final added):
      final minus = removed.isEmpty ? '' : '-$removed';
      final plus = added.isEmpty ? '' : '+$added';
      return '($minus$plus)';
  }
}).join();

String _source(TextCorrections corrections) => [
  for (final span in corrections.spans)
    switch (span) {
      KeptSpan(:final text) => text,
      ChangedSpan(:final removed) => removed,
    },
].join();

String _rewritten(TextCorrections corrections) => [
  for (final span in corrections.spans)
    switch (span) {
      KeptSpan(:final text) => text,
      ChangedSpan(:final added) => added,
    },
].join();
