import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

/// One colour of the design with everything that is drawn in it.
@immutable
class AppHue {
  /// Creates a hue.
  const AppHue({
    required this.field,
    required this.ink,
    required this.solid,
    required this.onSolid,
    required this.line,
  });

  /// Mixes two hues, [t] is the share of [b].
  factory AppHue.lerp(AppHue a, AppHue b, double t) => AppHue(
    field: Color.lerp(a.field, b.field, t)!,
    ink: Color.lerp(a.ink, b.ink, t)!,
    solid: Color.lerp(a.solid, b.solid, t)!,
    onSolid: Color.lerp(a.onSolid, b.onSolid, t)!,
    line: Color.lerp(a.line, b.line, t)!,
  );

  /// Soft fill of cards, fields, and notes.
  final Color field;

  /// Text and icons on [field] and on the page.
  final Color ink;

  /// Fill of the main button and of a chosen option.
  final Color solid;

  /// Text and icons on [solid].
  final Color onSolid;

  /// Waves and other thick lines, which need less contrast than text.
  final Color line;

  /// The side of a key with the face [solid].
  Color get edge => Color.lerp(const Color(0xFF000000), solid, 0.72)!;

  /// The same hue with another [field].
  AppHue withField(Color field) => AppHue(
    field: field,
    ink: ink,
    solid: solid,
    onSolid: onSolid,
    line: line,
  );

  @override
  bool operator ==(Object other) =>
      other is AppHue &&
      other.field == field &&
      other.ink == ink &&
      other.solid == solid &&
      other.onSolid == onSolid &&
      other.line == line;

  @override
  int get hashCode => Object.hash(field, ink, solid, onSolid, line);
}

/// The colours of the app: a white page, ink, and one hue for each style.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  /// Creates a palette.
  const AppPalette({
    required this.isDark,
    required this.page,
    required this.raised,
    required this.menu,
    required this.menuActive,
    required this.ink,
    required this.dim,
    required this.line,
    required this.mute,
    required this.muteStrong,
    required this.grey,
    required this.bad,
    required this.night,
    required this.shadows,
    required this.blue,
    required this.orange,
    required this.purple,
    required this.green,
    required this.pink,
    required this.red,
    required this.ring,
  });

  /// Palette of the light theme.
  static const AppPalette light = AppPalette(
    isDark: false,
    page: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    menu: Color(0xFFFFFFFF),
    menuActive: Color(0xFFF1F3F5),
    ink: Color(0xFF1B1D20),
    dim: Color(0xFF5F6368),
    line: Color(0xFFE4E6E8),
    mute: Color(0xFFF1F3F5),
    muteStrong: Color(0xFFE3E6EA),
    grey: Color(0xFFA5ABB2),
    bad: Color(0xFFB71C1C),
    night: AppHue(
      field: Color(0xFFF1F3F5),
      ink: Color(0xFF1B1D20),
      solid: Color(0xFF2B2E34),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF1B1D20),
    ),
    shadows: [
      BoxShadow(color: Color(0x2914181E), spreadRadius: 0.5),
      BoxShadow(
        color: Color(0x3814181E),
        blurRadius: 37,
        offset: Offset(0, 14),
      ),
    ],
    blue: AppHue(
      field: Color(0xFFE3F1FD),
      ink: Color(0xFF0B5CA8),
      solid: Color(0xFF1565C0),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF1565C0),
    ),
    orange: AppHue(
      field: Color(0xFFFFEFD9),
      ink: Color(0xFF8A4600),
      solid: Color(0xFFFB8C00),
      onSolid: Color(0xFF2B1600),
      line: Color(0xFFFB8C00),
    ),
    purple: AppHue(
      field: Color(0xFFF4E5F8),
      ink: Color(0xFF6F1A87),
      solid: Color(0xFF8E24AA),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF8E24AA),
    ),
    green: AppHue(
      field: Color(0xFFE2F3E3),
      ink: Color(0xFF1C6322),
      solid: Color(0xFF2E7D32),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF2E7D32),
    ),
    pink: AppHue(
      field: Color(0xFFFDE6EE),
      ink: Color(0xFFA3124A),
      solid: Color(0xFFD81B60),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFD81B60),
    ),
    red: AppHue(
      field: Color(0xFFFDE7E6),
      ink: Color(0xFFA81616),
      solid: Color(0xFFD32F2F),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFD32F2F),
    ),
    ring: [
      Color(0xFFE53935),
      Color(0xFFFB8C00),
      Color(0xFF43A047),
      Color(0xFF1E88E5),
      Color(0xFF8E24AA),
      Color(0xFFD81B60),
    ],
  );

  /// Palette of the dark theme.
  static const AppPalette dark = AppPalette(
    isDark: true,
    page: Color(0xFF17181B),
    raised: Color(0xFF22242A),
    menu: Color(0xFF2C2F37),
    menuActive: Color(0xFF3B3F4A),
    ink: Color(0xFFF1F2F4),
    dim: Color(0xFFA8ADB4),
    line: Color(0xFF32353C),
    mute: Color(0xFF22242A),
    muteStrong: Color(0xFF30333B),
    grey: Color(0xFF757B84),
    bad: Color(0xFFFF9D96),
    night: AppHue(
      field: Color(0xFF22242A),
      ink: Color(0xFFF1F2F4),
      solid: Color(0xFF3B3F49),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFF1F2F4),
    ),
    shadows: [
      BoxShadow(color: Color(0x24FFFFFF), spreadRadius: 0.5),
      BoxShadow(
        color: Color(0x8C000000),
        blurRadius: 40,
        offset: Offset(0, 16),
      ),
    ],
    blue: AppHue(
      field: Color(0xFF13293D),
      ink: Color(0xFF8CC8FF),
      solid: Color(0xFF1E6FC4),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF42A5F5),
    ),
    orange: AppHue(
      field: Color(0xFF38260C),
      ink: Color(0xFFFFC27A),
      solid: Color(0xFFD97706),
      onSolid: Color(0xFF1C0E00),
      line: Color(0xFFFFA726),
    ),
    purple: AppHue(
      field: Color(0xFF2F1838),
      ink: Color(0xFFE6B0F4),
      solid: Color(0xFF9A35B5),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFC86FDB),
    ),
    green: AppHue(
      field: Color(0xFF15301A),
      ink: Color(0xFF9ADB9E),
      solid: Color(0xFF2E7D32),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFF66BB6A),
    ),
    pink: AppHue(
      field: Color(0xFF3B1727),
      ink: Color(0xFFFFB1C9),
      solid: Color(0xFFD81B60),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFEC407A),
    ),
    red: AppHue(
      field: Color(0xFF3B1A1B),
      ink: Color(0xFFFFB4AE),
      solid: Color(0xFFD32F2F),
      onSolid: Color(0xFFFFFFFF),
      line: Color(0xFFEF5350),
    ),
    ring: [
      Color(0xFFEF5350),
      Color(0xFFFFA726),
      Color(0xFF66BB6A),
      Color(0xFF42A5F5),
      Color(0xFFBA68C8),
      Color(0xFFEC407A),
    ],
  );

  /// Whether the page is dark.
  final bool isDark;

  /// Window background.
  final Color page;

  /// Dialogs above the page.
  final Color raised;

  /// Menus. In the dark they are lighter than the dialogs they open over.
  final Color menu;

  /// The row of a menu under the pointer or the arrow keys.
  final Color menuActive;

  /// Text and icons.
  final Color ink;

  /// Secondary text.
  final Color dim;

  /// Hairlines.
  final Color line;

  /// Fill of quiet fields and buttons.
  final Color mute;

  /// [mute] under the pointer.
  final Color muteStrong;

  /// Parts that are off, for example the ring of a stopped run.
  final Color grey;

  /// Text of an error outside a red field.
  final Color bad;

  /// Messages and tooltips that belong to no style: dark in both themes.
  final AppHue night;

  /// Shadow of everything that floats above the page.
  final List<BoxShadow> shadows;

  /// Balanced.
  final AppHue blue;

  /// Casual.
  final AppHue orange;

  /// Formal.
  final AppHue purple;

  /// Concise.
  final AppHue green;

  /// Something is missing.
  final AppHue pink;

  /// Something failed or will be deleted.
  final AppHue red;

  /// The six arcs of the logo, clockwise from the right.
  final List<Color> ring;

  /// The palette of the current theme.
  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  /// The knob of a switch, in both themes.
  Color get knob => const Color(0xFFFFFFFF);

  /// Fill of a button on a message. It darkens every hue.
  Color get shade => const Color(0x33000000);

  /// Shadow of a message, which stands out by its own fill.
  BoxShadow get messageShadow => const BoxShadow(
    color: Color(0x42141820),
    offset: Offset(0, 10),
    blurRadius: 25,
    spreadRadius: 4,
  );

  /// Hue for controls that belong to no style.
  AppHue get neutral => AppHue(
    field: mute,
    ink: ink,
    solid: ink,
    onSolid: page,
    line: ink,
  );

  /// [hue] for a dialog. In the dark the panel is lighter than the page, so
  /// the fields on it are too.
  AppHue onRaised(AppHue hue) {
    if (!isDark) return hue;
    if (hue == neutral) return hue.withField(muteStrong);
    final share = hue == orange ? 0.2 : 0.27;
    return hue.withField(Color.lerp(raised, hue.solid, share)!);
  }

  /// The hue of a style.
  AppHue ofTone(CorrectionVariantKind tone) => switch (tone) {
    CorrectionVariantKind.balanced => blue,
    CorrectionVariantKind.casual => orange,
    CorrectionVariantKind.formal => purple,
    CorrectionVariantKind.concise => green,
  };

  @override
  AppPalette copyWith({
    bool? isDark,
    Color? page,
    Color? raised,
    Color? menu,
    Color? menuActive,
    Color? ink,
    Color? dim,
    Color? line,
    Color? mute,
    Color? muteStrong,
    Color? grey,
    Color? bad,
    AppHue? night,
    List<BoxShadow>? shadows,
    AppHue? blue,
    AppHue? orange,
    AppHue? purple,
    AppHue? green,
    AppHue? pink,
    AppHue? red,
    List<Color>? ring,
  }) {
    return AppPalette(
      isDark: isDark ?? this.isDark,
      page: page ?? this.page,
      raised: raised ?? this.raised,
      menu: menu ?? this.menu,
      menuActive: menuActive ?? this.menuActive,
      ink: ink ?? this.ink,
      dim: dim ?? this.dim,
      line: line ?? this.line,
      mute: mute ?? this.mute,
      muteStrong: muteStrong ?? this.muteStrong,
      grey: grey ?? this.grey,
      bad: bad ?? this.bad,
      night: night ?? this.night,
      shadows: shadows ?? this.shadows,
      blue: blue ?? this.blue,
      orange: orange ?? this.orange,
      purple: purple ?? this.purple,
      green: green ?? this.green,
      pink: pink ?? this.pink,
      red: red ?? this.red,
      ring: ring ?? this.ring,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      page: Color.lerp(page, other.page, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      menu: Color.lerp(menu, other.menu, t)!,
      menuActive: Color.lerp(menuActive, other.menuActive, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      dim: Color.lerp(dim, other.dim, t)!,
      line: Color.lerp(line, other.line, t)!,
      mute: Color.lerp(mute, other.mute, t)!,
      muteStrong: Color.lerp(muteStrong, other.muteStrong, t)!,
      grey: Color.lerp(grey, other.grey, t)!,
      bad: Color.lerp(bad, other.bad, t)!,
      night: AppHue.lerp(night, other.night, t),
      shadows: BoxShadow.lerpList(shadows, other.shadows, t)!,
      blue: AppHue.lerp(blue, other.blue, t),
      orange: AppHue.lerp(orange, other.orange, t),
      purple: AppHue.lerp(purple, other.purple, t),
      green: AppHue.lerp(green, other.green, t),
      pink: AppHue.lerp(pink, other.pink, t),
      red: AppHue.lerp(red, other.red, t),
      ring: [
        for (var i = 0; i < ring.length; i++)
          Color.lerp(ring[i], other.ring[i], t)!,
      ],
    );
  }
}
