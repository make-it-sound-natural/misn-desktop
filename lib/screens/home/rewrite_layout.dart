import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';

/// The sizes of everything on the Rewrite page: the two fields, the ring
/// button below them, and the four cards.
///
/// Only [unfold], [lift], [share], and [low] move. All heights are worked out
/// from them, so everything slides by the same share at the same moment. With
/// another window size only the [share] can slide, when the texts need another
/// one.
@immutable
class RewriteLayout {
  /// Works out the sizes for the place that the page has.
  const RewriteLayout({
    required this.size,
    required this.scale,
    required this.editorFontSize,
    this.unfold = 0,
    this.lift = 0,
    this.share = minShare,
    double? low,
  }) : _low = low;

  /// Smallest part of the height that the cards get while they show texts.
  static const double minShare = 0.62;

  /// Largest part of the height that the cards get for long texts.
  static const double maxShare = 0.76;

  /// Space between two cards.
  static const double gap = 12;

  /// Space between the edge of a card and what stands in it.
  static const double cardPadding = 18;

  /// Height of the wave while a card shows a text of ordinary length.
  static const double _readingWave = 40;

  /// Line height of a rewritten text, in font sizes.
  static const double textLineHeight = 1.5;

  /// Place for the fields, the button, and the cards together.
  final Size size;

  /// Chosen menu font size compared with the default one.
  final double scale;

  /// Font size of the fields and of the rewritten texts.
  final double editorFontSize;

  /// From 0, low cards without a text, to 1, cards of their full height.
  final double unfold;

  /// 1 while a card shows its corrections: the ring keeps clear of it.
  final double lift;

  /// Part of the height that the cards get when they are unfolded.
  final double share;

  final double? _low;

  /// Height of the cards while there is nothing to read in them. An error
  /// that takes their place brings its own height.
  double get low => _low ?? lowFor(scale);

  /// Height of cards without a text.
  static double lowFor(double scale) => 76 + 76 * scale;

  /// Least height of the two fields: three lines of text, two beside an open
  /// card.
  double get minFieldHeight =>
      math.min(82 + 4.5 * editorFontSize, 190) - 1.5 * editorFontSize * lift;

  /// Height of the row with the ring button.
  double get middleHeight => 28 + 28 * scale + 14 * lift;

  /// Distance of the middle of the ring button from the fields above it.
  double get buttonCentre => (middleHeight - 8 - 14 * lift) / 2;

  /// How far a message beside the ring button can reach from its middle: up to
  /// the fields, and down to where an open card begins. The words of the four
  /// cards begin right below that.
  ({double above, double below}) get messageRoom =>
      (above: buttonCentre, below: buttonCentre + 22);

  /// Height of the cards when they are unfolded.
  double get cardHeight {
    final rest = size.height - middleHeight;
    return math.max(0, math.min(share * rest, rest - minFieldHeight));
  }

  /// Height that the cards have now. [hintHeight] is what a line of text
  /// between the button and the cards takes.
  double floorHeight({double hintHeight = 0}) {
    final wanted = low + unfold * (cardHeight - low);
    final room = size.height - middleHeight - minFieldHeight - hintHeight;
    return math.max(0, math.min(wanted, room));
  }

  /// Height that the two fields have now: everything that is left.
  double bandHeight({double hintHeight = 0}) => math.max(
    0,
    size.height -
        middleHeight -
        hintHeight -
        floorHeight(hintHeight: hintHeight),
  );

  /// Whether there is room for the line that explains the empty page.
  bool get hasRoomForHint => size.height > 292 + 143 * scale;

  /// Width of a card while all four stand side by side. The texts are laid
  /// out for it, also while the cards get wider or narrower.
  double get cardWidth => math.max(0, (size.width - 3 * gap) / 4);

  /// Width of the text in a card.
  double get textWidth => math.max(0, cardWidth - 2 * cardPadding);

  /// Font size of the name of a style.
  double get nameSize => math.min(17 * scale, textWidth / 9.7);

  /// Width of the longest hint below a name, in font sizes.
  static const double longestHint = 12.6;

  /// Font size of a hint in a card, by default [small]. Every hint fits into
  /// the narrowest card.
  double hintSize(double small) => math.min(small, textWidth / longestHint);

  /// Width of the other cards while one shows its corrections.
  double get slimWidth => 38 + 7.2 * nameSize;

  /// Width of what stands in one of these cards.
  double get slimTextWidth => math.max(0, slimWidth - 2 * cardPadding);

  /// Width of the card that shows its corrections.
  double get wideWidth =>
      math.max(cardWidth, size.width - 3 * gap - 3 * slimWidth);

  /// Width of a card on its way between its three widths. [open] is 1 when it
  /// shows its corrections, [slim] is 1 when another card does.
  double widthOf({required double open, required double slim}) =>
      cardWidth +
      open * (wideWidth - cardWidth) +
      slim * (slimWidth - cardWidth);

  /// Height of the wave in a card. [rise] is 1 while the card waits for its
  /// text, [read] is 1 when the text is there.
  double waveHeight({required double rise, required double read}) {
    // Large letters in a low window need the room of the wave.
    final flat = size.height <= 240 + 229.5 * scale ? 16 : 0;
    return 48 + 48 * rise - read * (8 + flat + 86 * (share - minShare));
  }

  /// Space above the wave that puts a waiting card into the middle of its
  /// place.
  double pushHeight(double rise) {
    final foot = math.max<double>(66, 44 + 18.3 * scale);
    final rest = cardHeight - 146 - 1.3 * nameSize - 16 * scale - foot;
    return rise * math.max(0, rest / 2);
  }

  /// Height of a round button, which sets the height of the row with the
  /// buttons of a card.
  double get buttonHeight => math.max(36, AppButtonStyles.roundSizeAt(scale));

  /// The [share] that a card needs for a text that is [textHeight] high.
  double shareFor(double textHeight) {
    final head = 58 + 1.3 * nameSize + 16 * scale + _readingWave;
    final need = textHeight + head + 30 + buttonHeight;
    final rest = size.height - middleHeight;
    if (rest <= 0) return minShare;
    final part = (need / rest * 100).ceilToDouble() / 100;
    return part.clamp(minShare, maxShare);
  }
}

/// Keeps the height of the cards calm: a text that turns out a little shorter
/// than the last one moves nothing.
class SteadyShare {
  Object? _basis;
  double? _share;

  /// The share for a text that needs [part]. [basis] is everything else that
  /// decides about it, such as the size of the window and the fonts. When it
  /// changes, the share is worked out anew.
  double update(double part, {required Object basis}) {
    final kept = _share;
    if (kept == null || basis != _basis || part > kept || part < kept - 0.06) {
      _basis = basis;
      _share = part;
      return part;
    }
    return kept;
  }
}
