import 'package:material_ui/material_ui.dart';

/// Storybook palette: sky blues, meadow greens, sunset golds and parchment, painted rather than flat.
/// Token names are kept from the native port so every screen re-skins without code changes.
class C {
  // Brand (meadow / forest)
  static const emerald500 = Color(0xFF6BAF5F); // sunlit meadow
  static const emerald600 = Color(0xFF4A8A4F); // forest leaf (primary)
  static const emerald700 = Color(0xFF356B3E);
  static const lime400 = Color(0xFFF4D98A); // honey light, used on painted heroes
  static const forest900 = Color(0xFF233B2C);
  static const forest800 = Color(0xFF2E4A37);
  // Macros (clay, honey, sky)
  static const protein = Color(0xFFE07B67);
  static const carbs = Color(0xFFE6A743);
  static const fat = Color(0xFF6E9BCB);
  // Meals (dawn, noon meadow, dusk lavender, berry)
  static const breakfast = Color(0xFFE6A743);
  static const lunch = Color(0xFF6BAF5F);
  static const dinner = Color(0xFF8D7BC8);
  static const snack = Color(0xFFE38BA6);
  // Neutrals (warm ink on parchment)
  static const ink900 = Color(0xFF3B2F24);
  static const ink600 = Color(0xFF75644F);
  static const ink400 = Color(0xFFAA9A80);
  static const mist100 = Color(0xFFF8F0DD); // parchment
  static const mist200 = Color(0xFFEFE3C7);
  static const mist300 = Color(0xFFE2D0AC);
  // Night / starlight
  static const night950 = Color(0xFF0E1230);
  static const night900 = Color(0xFF171C3D);
  static const night800 = Color(0xFF20264D);
  static const night700 = Color(0xFF2D345F);
  static const night500 = Color(0xFF4A5285);
  // Feature accents
  static const water = Color(0xFF5DAEDF);
  static const waterDeep = Color(0xFF3A77B5);
  static const fast = Color(0xFFE99C3C); // sunset
  static const weight = Color(0xFF9883CB);
  static const recipe = Color(0xFFD8775E);
  static const plan = Color(0xFF55A595);
  // Pro (treasure gold)
  static const proGold = Color(0xFFF2C14E);
  static const proGoldDeep = Color(0xFFD69527);
  // Storybook extras
  static const parchment = Color(0xFFFFF8E8);
  static const parchmentEdge = Color(0xFFE6D3AA);
  static const skyDawn = Color(0xFFCFE5F2);
  static const peach = Color(0xFFF7C9A0);
  static const lamp = Color(0xFFFFCF7A);
}

class Brushes {
  /// Painted dusk-over-the-meadow scene for hero panels (white text sits on it).
  static const hero = LinearGradient(
      colors: [Color(0xFF3E6F9C), Color(0xFF4A8470), Color(0xFF2F5C43)],
      stops: [0, .55, 1],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter);
  /// Starlit twilight version.
  static const heroDark = LinearGradient(
      colors: [Color(0xFF2B2F6B), Color(0xFF232552), Color(0xFF1B3A3E)],
      stops: [0, .6, 1],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter);
  static const accent = LinearGradient(
      colors: [Color(0xFF86C26B), Color(0xFF4A8A4F)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  /// Orb aura: honey → peach → meadow → sky.
  static const ring = [Color(0xFFFFE6A0), Color(0xFFF7B97A), Color(0xFF9CD48A), Color(0xFF79C6DA), Color(0xFFFFE6A0)];
  static const waterRing = [Color(0xFFB8E3F7), C.water, C.waterDeep, Color(0xFFB8E3F7)];
  static const fastRing = [Color(0xFFFFE3A3), C.fast, Color(0xFFE2725B), Color(0xFFFFE3A3)];
  static const waterBars = LinearGradient(colors: [Color(0xFFB8E3F7), C.waterDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter);
  static const insightHero = LinearGradient(
      colors: [Color(0xFF4C72A8), Color(0xFF6A5E9E), Color(0xFF8A5F7E)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const proHero = LinearGradient(
      colors: [Color(0xFF5A4A8E), Color(0xFF3B5A86), Color(0xFF2F5A47)], stops: [0, .55, 1], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const gold = LinearGradient(colors: [Color(0xFFFFE8A6), C.proGold, C.proGoldDeep], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// Extra theme values that Material's ColorScheme doesn't cover.
@immutable
class BitelyExtras extends ThemeExtension<BitelyExtras> {
  final Gradient hero;
  final bool isDark;
  final Color cardShadow;
  /// Whole-screen painted backdrop, top → bottom.
  final List<Color> sky;
  /// Rolling hill layers drawn along the bottom of the backdrop and hero panels (far → near).
  final List<Color> hills;
  /// Warm storybook border around panels.
  final Color cardBorder;
  /// Soft glow colour for orbs and highlights (sun by day, lamp by night).
  final Color glow;
  const BitelyExtras({
    required this.hero,
    required this.isDark,
    required this.cardShadow,
    required this.sky,
    required this.hills,
    required this.cardBorder,
    required this.glow,
  });
  @override
  BitelyExtras copyWith({Gradient? hero, bool? isDark, Color? cardShadow}) => BitelyExtras(
      hero: hero ?? this.hero,
      isDark: isDark ?? this.isDark,
      cardShadow: cardShadow ?? this.cardShadow,
      sky: sky,
      hills: hills,
      cardBorder: cardBorder,
      glow: glow);
  @override
  BitelyExtras lerp(BitelyExtras? other, double t) => t < .5 ? this : (other ?? this);
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  BitelyExtras get bx => Theme.of(this).extension<BitelyExtras>()!;
}

const _body = 'Nunito';
const _display = 'Fredoka';
const _fallback = ['BitelySymbols'];

TextStyle _s(double size, FontWeight w, double line, [double spacing = 0]) => TextStyle(
    fontFamily: _body, fontFamilyFallback: _fallback, fontSize: size, fontWeight: w, height: line / size, letterSpacing: spacing * size);

/// Rounded storybook display face for numbers and headings.
TextStyle _d(double size, FontWeight w, double line, [double spacing = 0]) => TextStyle(
    fontFamily: _display, fontFamilyFallback: _fallback, fontSize: size, fontWeight: w, height: line / size, letterSpacing: spacing * size);

final _textTheme = TextTheme(
  displayLarge: _d(56, FontWeight.w600, 60, -0.01),
  displayMedium: _d(44, FontWeight.w600, 48, -0.01),
  displaySmall: _d(36, FontWeight.w600, 40, -0.01),
  headlineLarge: _d(32, FontWeight.w600, 38),
  headlineMedium: _d(28, FontWeight.w600, 34),
  headlineSmall: _d(22, FontWeight.w600, 28),
  titleLarge: _d(20, FontWeight.w600, 26),
  titleMedium: _s(16, FontWeight.w800, 22),
  titleSmall: _s(14, FontWeight.w700, 20),
  bodyLarge: _s(16, FontWeight.w500, 22),
  bodyMedium: _s(14, FontWeight.w500, 20),
  bodySmall: _s(12, FontWeight.w600, 16),
  labelLarge: _s(14, FontWeight.w700, 18),
  labelMedium: _s(12, FontWeight.w700, 16, 0.01),
  labelSmall: _s(11, FontWeight.w700, 14, 0.02),
);

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: C.emerald600, onPrimary: Colors.white,
  primaryContainer: Color(0xFFDCEFCB), onPrimaryContainer: Color(0xFF26482C),
  secondary: Color(0xFF8A6A43), onSecondary: Colors.white,
  secondaryContainer: Color(0xFFF6E7C6), onSecondaryContainer: Color(0xFF4A3720),
  tertiary: Color(0xFF3F7DB3), onTertiary: Colors.white,
  tertiaryContainer: Color(0xFFDCEBF7), onTertiaryContainer: Color(0xFF1E3F63),
  error: Color(0xFFC8553D), onError: Colors.white,
  errorContainer: Color(0xFFFBE2D8), onErrorContainer: Color(0xFF6E2414),
  surface: C.parchment, onSurface: C.ink900,
  onSurfaceVariant: C.ink600,
  outline: C.mist300, outlineVariant: Color(0xFFEBDDBE),
  surfaceContainerLowest: Color(0xFFFFFCF4), surfaceContainerLow: Color(0xFFFCF3DF),
  surfaceContainer: C.parchment, surfaceContainerHigh: Color(0xFFF6EAD0), surfaceContainerHighest: C.mist200,
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFA9D98C), onPrimary: Color(0xFF173018),
  primaryContainer: Color(0xFF2E4A3A), onPrimaryContainer: Color(0xFFD5F0C2),
  secondary: Color(0xFFE5C99A), onSecondary: Color(0xFF2E2210),
  secondaryContainer: Color(0xFF3B3557), onSecondaryContainer: Color(0xFFF3E6CC),
  tertiary: Color(0xFF9EB8F0), onTertiary: Color(0xFF14204A),
  tertiaryContainer: Color(0xFF2C3768), onTertiaryContainer: Color(0xFFDCE4FF),
  error: Color(0xFFFF9A84), onError: Color(0xFF3A0E06),
  errorContainer: Color(0xFF55231B), onErrorContainer: Color(0xFFFFDAD0),
  surface: C.night900, onSurface: Color(0xFFF3ECDD),
  onSurfaceVariant: Color(0xFFB7B3CF),
  outline: C.night500, outlineVariant: C.night700,
  surfaceContainerLowest: C.night950, surfaceContainerLow: Color(0xFF1A1F43),
  surfaceContainer: C.night900, surfaceContainerHigh: C.night800, surfaceContainerHighest: C.night700,
);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final cs = dark ? _dark : _light;
  final tt = _textTheme.apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    // Screens are transparent so the painted backdrop (StorybookBackdrop) shows through everywhere.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: dark ? C.night900 : C.parchment,
    fontFamily: _body,
    textTheme: tt,
    splashFactory: InkSparkle.splashFactory,
    extensions: [
      dark
          ? const BitelyExtras(
              hero: Brushes.heroDark,
              isDark: true,
              cardShadow: Color(0x99050820),
              sky: [Color(0xFF151A45), Color(0xFF1C1F4D), Color(0xFF2A2556), Color(0xFF1A2740)],
              hills: [Color(0xFF232A55), Color(0xFF1C2A44), Color(0xFF152332)],
              cardBorder: Color(0xFF3A4275),
              glow: C.lamp)
          : const BitelyExtras(
              hero: Brushes.hero,
              isDark: false,
              cardShadow: Color(0x33704F22),
              sky: [Color(0xFFBFDDEF), Color(0xFFE4EEE6), Color(0xFFF9EFD9), Color(0xFFF6E6C8)],
              hills: [Color(0xFFDCE7C4), Color(0xFFCFE0B4), Color(0xFFC2D8A4)],
              cardBorder: C.parchmentEdge,
              glow: Color(0xFFFFE3A0)),
    ],
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A1F43) : const Color(0xFFFFFCF3),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: cs.outline)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: cs.outline)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: cs.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
    ),
    // Fade-through keeps the shared painted backdrop steady while pages change.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
    }),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStatePropertyAll(cs.outline),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? C.night700 : C.forest800,
      contentTextStyle: tt.bodyMedium?.copyWith(color: const Color(0xFFFFF8E8)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}
