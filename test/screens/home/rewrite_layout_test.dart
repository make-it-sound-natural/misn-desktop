import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';

void main() {
  RewriteLayout layout({
    Size size = const Size(1140, 644),
    double scale = 1,
    double editor = 14,
    double unfold = 0,
    double lift = 0,
    double share = RewriteLayout.minShare,
    double? low,
  }) => RewriteLayout(
    size: size,
    scale: scale,
    editorFontSize: editor,
    unfold: unfold,
    lift: lift,
    share: share,
    low: low,
  );

  test('the three parts always fill the page', () {
    for (final unfold in [0.0, 0.3, 1.0]) {
      for (final lift in [0.0, 0.5, 1.0]) {
        final sizes = layout(unfold: unfold, lift: lift);
        expect(
          sizes.bandHeight() + sizes.middleHeight + sizes.floorHeight(),
          moreOrLessEquals(644),
        );
      }
    }
  });

  test('without a text the cards are low, with one they are high', () {
    expect(layout().floorHeight(), 152);
    expect(
      layout(unfold: 1).floorHeight(),
      moreOrLessEquals(0.62 * (644 - 56)),
    );
    expect(layout(low: 90).floorHeight(), 90);
  });

  test('the fields keep their least height in a low window', () {
    final sizes = layout(
      size: const Size(940, 524),
      scale: 20 / 14,
      editor: 24,
      unfold: 1,
      share: RewriteLayout.maxShare,
    );

    expect(sizes.minFieldHeight, 190);
    expect(sizes.bandHeight(), greaterThanOrEqualTo(sizes.minFieldHeight));
    expect(
      sizes.bandHeight(hintHeight: 60),
      greaterThanOrEqualTo(sizes.minFieldHeight - 0.001),
    );
  });

  test('the ring stands in the middle of its row, above its keys', () {
    final sizes = layout();
    expect(sizes.buttonCentre, 24);
    expect(sizes.buttonCentre * 2, sizes.middleHeight - 8);
    // An open card pushes the row down, not the ring.
    expect(layout(lift: 1).buttonCentre, 24);
  });

  test('a message has the room between the fields and an open card', () {
    for (final scale in [1.0, 20 / 14]) {
      final room = layout(scale: scale).messageRoom;
      final opened = layout(scale: scale, lift: 1);
      expect(room, opened.messageRoom);
      expect(room.above, opened.buttonCentre);
      expect(
        room.above + room.below,
        moreOrLessEquals(opened.middleHeight),
      );
    }
  });

  test('nothing gets a negative size in a tiny window', () {
    final sizes = layout(size: const Size(60, 80), scale: 1.4, unfold: 1);

    for (final value in [
      sizes.bandHeight(hintHeight: 50),
      sizes.floorHeight(hintHeight: 50),
      sizes.cardHeight,
      sizes.cardWidth,
      sizes.textWidth,
      sizes.nameSize,
      sizes.pushHeight(1),
    ]) {
      expect(value, greaterThanOrEqualTo(0));
    }
    expect(sizes.shareFor(500), RewriteLayout.maxShare);
  });

  test('one wide and three slim cards take the width of four equal ones', () {
    final sizes = layout();

    expect(sizes.cardWidth * 4 + 36, 1140);
    expect(sizes.wideWidth + sizes.slimWidth * 3 + 36, moreOrLessEquals(1140));
    expect(sizes.nameSize, 17);
    // In the narrowest window with the largest letters the name still fits.
    final small = layout(size: const Size(940, 524), scale: 20 / 14);
    expect(small.nameSize * 9.7, lessThanOrEqualTo(small.textWidth + 0.001));
  });

  test('a longer text gets higher cards, within limits', () {
    final sizes = layout();

    expect(sizes.shareFor(20), RewriteLayout.minShare);
    expect(sizes.shareFor(200), inExclusiveRange(0.62, 0.76));
    expect(sizes.shareFor(3000), RewriteLayout.maxShare);
  });

  test('the wave settles down when there is something to read', () {
    final sizes = layout();

    expect(sizes.waveHeight(rise: 0, read: 0), 48);
    expect(sizes.waveHeight(rise: 1, read: 0), 96);
    expect(sizes.waveHeight(rise: 0, read: 1), 40);
    expect(
      layout(size: const Size(940, 440)).waveHeight(rise: 0, read: 1),
      24,
      reason: 'the letters need the room in a low window',
    );
  });

  group('SteadyShare', () {
    test('a slightly shorter text moves nothing', () {
      final steady = SteadyShare();

      expect(steady.update(0.70, basis: 1), 0.70);
      expect(steady.update(0.66, basis: 1), 0.70);
      expect(steady.update(0.72, basis: 1), 0.72);
      expect(steady.update(0.62, basis: 1), 0.62);
    });

    test('another window size is a new beginning', () {
      final steady = SteadyShare()..update(0.70, basis: 1);

      expect(steady.update(0.68, basis: 2), 0.68);
    });
  });
}
