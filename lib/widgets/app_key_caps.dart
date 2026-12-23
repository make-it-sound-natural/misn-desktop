import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_balanced.dart';

/// How large key caps are, which depends on the words around them.
enum AppKeyCapSize {
  /// In a sentence.
  sentence,

  /// In a small note.
  note,

  /// In a large title: they follow the size of its letters.
  title,

  /// Beside the main button.
  action,

  /// Beside the name of a style.
  name,

  /// The value of a setting.
  value,
}

/// The keys of a shortcut, each on a cap of its own.
///
/// Screen readers hear them as one word.
class AppKeyCaps extends StatelessWidget {
  /// Creates the caps of a shortcut.
  const AppKeyCaps({
    required this.keys,
    super.key,
    this.isBig = false,
    this.size,
    this.height,
    this.color,
    this.ink,
  });

  /// What stands on the caps, for example `['⌘', '⇧', 'J']`.
  final List<String> keys;

  /// Whether this is the value of a setting, short for
  /// [AppKeyCapSize.value].
  final bool isBig;

  /// How large the caps are, by default as in a sentence.
  final AppKeyCapSize? size;

  /// Height of the caps beside a button, which is that of the button. By
  /// default it follows from their letters.
  final double? height;

  /// Fill of the caps.
  final Color? color;

  /// Colour of the letters.
  final Color? ink;

  static const String _modifiers = '⌘⇧⌥⌃';

  /// The keys in a shortcut that is written as one word, such as `⌘⇧J`.
  static List<String> keysOf(String shortcut) {
    var i = 0;
    while (i < shortcut.length && _modifiers.contains(shortcut[i])) {
      i++;
    }
    return [
      ...shortcut.substring(0, i).split(''),
      if (i < shortcut.length) shortcut.substring(i),
    ];
  }

  /// How far down [key] has to go to stand in the middle of its cap, in
  /// shares of the font size. The fonts of macOS draw these signs at the top
  /// of a line.
  static double sinkOf(String key) => switch (key) {
    '↵' => 0.12,
    '⌃' => 0.17,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final look = _CapLook.of(
      context,
      size ?? (isBig ? AppKeyCapSize.value : AppKeyCapSize.sentence),
    );
    return Semantics(
      label: keys.join(),
      excludeSemantics: true,
      child: Row(
        // Shortcuts are written like this in every language.
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        spacing: look.gap,
        children: [
          for (final key in keys)
            Container(
              height: height,
              alignment: height == null ? null : Alignment.center,
              constraints: BoxConstraints(minWidth: look.minWidth),
              padding: look.padding,
              decoration: BoxDecoration(
                color: color ?? palette.mute,
                borderRadius: BorderRadius.circular(look.radius),
              ),
              child: Transform.translate(
                offset: Offset(0, sinkOf(key) * look.style.fontSize!),
                child: Text(
                  key,
                  // ⌥1 is written like this in every language.
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: look.style.copyWith(color: ink ?? palette.ink),
                  // The symbols come from another font than the letters. All
                  // of them stand on the same line.
                  strutStyle: StrutStyle.fromTextStyle(
                    look.style,
                    forceStrutHeight: true,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The measures of one [AppKeyCapSize].
class _CapLook {
  const _CapLook({
    required this.style,
    required this.minWidth,
    required this.padding,
    required this.radius,
    this.gap = 3,
  });

  factory _CapLook.of(BuildContext context, AppKeyCapSize size) {
    final k = AppTextStyles.scaleOf(context);
    TextStyle text(double size, [double height = 1.5]) =>
        AppTextStyles.strongOf(
          context,
        ).copyWith(fontSize: size, height: height);

    switch (size) {
      case AppKeyCapSize.sentence:
      case AppKeyCapSize.note:
        final letters = size == AppKeyCapSize.note ? 11 : 12;
        return _CapLook(
          style: text(math.max(11, letters * k)),
          minWidth: 20 * k,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          radius: 7,
        );
      case AppKeyCapSize.title:
        final title = DefaultTextStyle.of(context).style.fontSize ?? 36 * k;
        final em = 0.62 * title;
        return _CapLook(
          style: text(em, 1.3),
          minWidth: 1.8 * em,
          padding: EdgeInsets.symmetric(
            horizontal: 0.45 * em,
            vertical: 0.2 * em,
          ),
          radius: 0.45 * em,
        );
      case AppKeyCapSize.action:
        return _CapLook(
          style: text(13 * k, 21 / 13),
          minWidth: 28 * k,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
          radius: 9,
        );
      case AppKeyCapSize.name:
        return _CapLook(
          style: text(14 * k, 22 / 14),
          minWidth: 20 * k,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          radius: 11,
        );
      case AppKeyCapSize.value:
        return _CapLook(
          style: text(18 * k),
          minWidth: 46 * k,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
          radius: 14,
          gap: 6,
        );
    }
  }

  final TextStyle style;
  final double minWidth;
  final EdgeInsets padding;
  final double radius;
  final double gap;
}

/// A part of an [AppKeySentence].
sealed class AppKeySentencePart {
  const AppKeySentencePart();

  /// Words of the sentence, without a space at their ends.
  const factory AppKeySentencePart.words(String words) = _Words;

  /// A name that stands out from the words around it.
  const factory AppKeySentencePart.name(String name) = _Name;

  /// The keys to press, for example `['⌘', '⇧', 'J']`.
  const factory AppKeySentencePart.keys(List<String> keys) = _Keys;
}

class _Words extends AppKeySentencePart {
  const _Words(this.words);

  final String words;
}

class _Name extends AppKeySentencePart {
  const _Name(this.name);

  final String name;
}

class _Keys extends AppKeySentencePart {
  const _Keys(this.keys);

  final List<String> keys;
}

/// A sentence that names keys: «Select text and press ⌘⇧J to replace it».
///
/// The caps stand in the running text. When it breaks into lines, a comma
/// stays with the caps before it. Screen readers hear one sentence.
class AppKeySentence extends StatelessWidget {
  /// Creates a sentence of [parts]. There is a space between two parts.
  const AppKeySentence({
    required this.parts,
    super.key,
    this.style,
    this.textAlign,
    this.capColor,
    this.capSize = AppKeyCapSize.sentence,
    this.centersCaps = false,
    this.isBalanced = false,
  });

  /// Words and keys in the order in which they are read.
  final List<AppKeySentencePart> parts;

  /// Style of the words, by default that of the text around the sentence.
  final TextStyle? style;

  /// How the lines are aligned.
  final TextAlign? textAlign;

  /// Fill of the caps.
  final Color? capColor;

  /// Size of the caps.
  final AppKeyCapSize capSize;

  /// Whether the caps stand in the middle of the words and not on their line.
  ///
  /// The letters on the caps are smaller than large words, so the caps would
  /// hang below them.
  final bool centersCaps;

  /// Whether all lines are about equally long, for a sentence that stands on
  /// its own.
  final bool isBalanced;

  /// Punctuation that follows the keys without a space.
  static final RegExp _punctuation = RegExp('^[,.;:!?،؛؟。、，…)»”]+');

  /// The words of a part with the space before them.
  String _spaced(int index, String words) =>
      index == 0 || _punctuation.hasMatch(words) ? words : ' $words';

  String get _sentence => [
    for (final (i, part) in parts.indexed)
      _spaced(i, switch (part) {
        _Words(:final words) => words,
        _Name(:final name) => name,
        _Keys(:final keys) => keys.join(),
      }),
  ].join();

  /// The punctuation right behind the keys at [index]. Nothing else takes along
  /// what follows it.
  String _punctuationAfter(int index) => switch ((
    parts[index],
    parts.elementAtOrNull(index + 1),
  )) {
    (_Keys(), _Words(:final words)) => _punctuation.stringMatch(words) ?? '',
    _ => '',
  };

  List<InlineSpan> _spansOf(BuildContext context, int index) {
    switch (parts[index]) {
      case _Words(:final words):
        // The keys have taken it along.
        final taken = index == 0 ? 0 : _punctuationAfter(index - 1).length;
        return [TextSpan(text: _spaced(index, words).substring(taken))];
      case _Name(:final name):
        return [
          TextSpan(
            text: _spaced(index, name),
            style: TextStyle(
              color: AppPalette.of(context).ink,
              fontWeight: FontWeight.w500,
            ),
          ),
        ];
      case _Keys(:final keys):
        final onLine = AppKeyCaps(keys: keys, color: capColor, size: capSize);
        final caps = centersCaps
            ? _AmongLargeWords(size: capSize, child: onLine)
            : onLine;
        final punctuation = _punctuationAfter(index);
        return [
          if (index > 0) const TextSpan(text: ' '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            // A line could break between caps and a comma that are only
            // neighbours in the text.
            child: punctuation.isEmpty
                ? caps
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [caps, Text(punctuation)],
                  ),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = _TextWithCaps(
      TextSpan(
        children: [
          for (var i = 0; i < parts.length; i++) ..._spansOf(context, i),
        ],
      ),
      textAlign: textAlign,
      isLineFixed: capSize != AppKeyCapSize.title,
    );
    return Semantics(
      label: _sentence,
      excludeSemantics: true,
      child: DefaultTextStyle.merge(
        style: style,
        child: isBalanced
            ? AppBalanced(
                alignment: textAlign == TextAlign.center
                    ? Alignment.topCenter
                    : AlignmentDirectional.topStart,
                child: words,
              )
            : words,
      ),
    );
  }
}

/// Lifts caps of a [size] into the middle of the capitals around them.
class _AmongLargeWords extends StatelessWidget {
  const _AmongLargeWords({required this.size, required this.child});

  final AppKeyCapSize size;
  final Widget child;

  /// Half of the height of a capital, in shares of the font size.
  static const double _middle = 0.35;

  @override
  Widget build(BuildContext context) {
    final words = DefaultTextStyle.of(context).style.fontSize!;
    final letters = _CapLook.of(context, size).style.fontSize!;
    return Transform.translate(
      offset: Offset(0, _middle * (letters - words)),
      child: child,
    );
  }
}

/// The words of a sentence with the caps between them.
class _TextWithCaps extends StatelessWidget {
  const _TextWithCaps(
    this.words, {
    required this.textAlign,
    required this.isLineFixed,
  });

  final TextSpan words;
  final TextAlign? textAlign;

  /// Whether a line with caps is as high as one without them. Large caps need
  /// more room.
  final bool isLineFixed;

  @override
  Widget build(BuildContext context) {
    final around = DefaultTextStyle.of(context);
    final strut = isLineFixed
        ? StrutStyle.fromTextStyle(around.style, forceStrutHeight: true)
        : null;
    if (Directionality.of(context) == TextDirection.ltr) {
      return Text.rich(words, textAlign: textAlign, strutStyle: strut);
    }
    return _RightToLeftText(
      text: TextSpan(style: around.style, children: [words]),
      textAlign: textAlign ?? around.textAlign ?? TextAlign.start,
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: strut,
    );
  }
}

/// Flutter gives the places in a line to the widgets in the text from left to
/// right, whatever the direction of the text. The keys would stand in each
/// other's place, and with the room that others need.
class _RightToLeftText extends RichText {
  _RightToLeftText({
    required super.text,
    required super.textAlign,
    required super.textScaler,
    required super.strutStyle,
  });

  @override
  RenderParagraph createRenderObject(BuildContext context) =>
      _RenderRightToLeftText(
        text,
        textAlign: textAlign,
        textScaler: textScaler,
        strutStyle: strutStyle,
        locale: Localizations.maybeLocaleOf(context),
      );
}

class _RenderRightToLeftText extends RenderParagraph {
  _RenderRightToLeftText(
    super.text, {
    required super.textAlign,
    required super.textScaler,
    required super.strutStyle,
    required super.locale,
  }) : super(textDirection: TextDirection.rtl);

  /// The sizes of the keys in the order of their places. The first keys in a
  /// line have the last place in it.
  ///
  /// Every line is as long as before, so none breaks elsewhere. Only a line
  /// that begins with wider keys than it ends with could, but the app has no
  /// such sentence.
  @override
  List<PlaceholderDimensions> layoutInlineChildren(
    double maxWidth,
    ChildLayouter layoutChild,
    ChildBaselineGetter getChildBaseline,
  ) {
    final keys = super.layoutInlineChildren(
      maxWidth,
      layoutChild,
      getChildBaseline,
    );
    if (keys.length < 2) return keys;
    final lines =
        TextPainter(
            text: text,
            textDirection: textDirection,
            textScaler: textScaler,
            strutStyle: strutStyle,
            locale: locale,
          )
          ..setPlaceholderDimensions(keys)
          ..layout(maxWidth: maxWidth);
    final places = lines.inlinePlaceholderBoxes!;
    lines.dispose();
    final ordered = <PlaceholderDimensions>[];
    while (ordered.length < keys.length) {
      final first = ordered.length;
      final line = places
          .skip(first)
          .takeWhile((place) => place.top < places[first].bottom);
      ordered.addAll(
        keys.getRange(first, first + line.length).toList().reversed,
      );
    }
    return ordered;
  }

  @override
  void positionInlineChildren(List<TextBox> boxes) =>
      super.positionInlineChildren([...boxes]..sort(_compare));

  /// From the first line to the last one, and in a line from right to left.
  static int _compare(TextBox a, TextBox b) {
    if (a.bottom <= b.top) return -1;
    if (b.bottom <= a.top) return 1;
    return b.left.compareTo(a.left);
  }
}
