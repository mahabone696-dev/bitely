import 'package:material_ui/material_ui.dart';

/// Design tokens ported 1:1 from the native app (ui/theme/Color.kt, Type.kt, Theme.kt).
class C {
  // Brand
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const lime400 = Color(0xFFA3E635);
  static const forest900 = Color(0xFF0B2E22);
  static const forest800 = Color(0xFF0F3D2E);
  // Macros
  static const protein = Color(0xFFFF6B6B);
  static const carbs = Color(0xFFFFB020);
  static const fat = Color(0xFF6C8CFF);
  // Meals
  static const breakfast = Color(0xFFFFB020);
  static const lunch = Color(0xFF10B981);
  static const dinner = Color(0xFF7C6CFF);
  static const snack = Color(0xFFFF6B9A);
  // Neutrals
  static const ink900 = Color(0xFF0F172A);
  static const ink600 = Color(0xFF475569);
  static const ink400 = Color(0xFF94A3B8);
  static const mist100 = Color(0xFFF1F4F7);
  static const mist200 = Color(0xFFE6EBF0);
  static const mist300 = Color(0xFFD5DCE3);
  static const night950 = Color(0xFF090D0C);
  static const night900 = Color(0xFF111816);
  static const night800 = Color(0xFF18211E);
  static const night700 = Color(0xFF223029);
  static const night500 = Color(0xFF3A4A43);
  // Feature accents
  static const water = Color(0xFF38BDF8);
  static const waterDeep = Color(0xFF2563EB);
  static const fast = Color(0xFFF59E0B);
  static const weight = Color(0xFF8B5CF6);
  static const recipe = Color(0xFFEF6C57);
  static const plan = Color(0xFF14B8A6);
  // Pro
  static const proGold = Color(0xFFFBBF24);
  static const proGoldDeep = Color(0xFFF59E0B);
}

class Brushes {
  static const hero = LinearGradient(colors: [Color(0xFF0E4D38), C.forest900], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const heroDark = LinearGradient(colors: [Color(0xFF123F31), Color(0xFF0A1D17)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const accent = LinearGradient(colors: [C.emerald500, Color(0xFF0EA371)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const ring = [C.lime400, C.emerald500, Color(0xFF2DD4BF), C.lime400];
  static const waterRing = [Color(0xFF7DD3FC), C.water, C.waterDeep, Color(0xFF7DD3FC)];
  static const fastRing = [Color(0xFFFDE68A), C.fast, Color(0xFFF97316), Color(0xFFFDE68A)];
  static const waterBars = LinearGradient(colors: [Color(0xFF7DD3FC), C.waterDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter);
  static const insightHero = LinearGradient(colors: [Color(0xFF1E3A8A), Color(0xFF0B2E22)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const proHero = LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF0B2E22), Color(0xFF0A1D17)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const gold = LinearGradient(colors: [Color(0xFFFDE68A), C.proGold, C.proGoldDeep], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// Extra theme values that Material's ColorScheme doesn't cover.
@immutable
class BitelyExtras extends ThemeExtension<BitelyExtras> {
  final Gradient hero;
  final bool isDark;
  final Color cardShadow;
  const BitelyExtras({required this.hero, required this.isDark, required this.cardShadow});
  @override
  BitelyExtras copyWith({Gradient? hero, bool? isDark, Color? cardShadow}) =>
      BitelyExtras(hero: hero ?? this.hero, isDark: isDark ?? this.isDark, cardShadow: cardShadow ?? this.cardShadow);
  @override
  BitelyExtras lerp(BitelyExtras? other, double t) => t < .5 ? this : (other ?? this);
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  BitelyExtras get bx => Theme.of(this).extension<BitelyExtras>()!;
}

const _font = 'Jakarta';

TextStyle _s(double size, FontWeight w, double line, [double spacing = 0]) =>
    TextStyle(fontFamily: _font, fontSize: size, fontWeight: w, height: line / size, letterSpacing: spacing * size);

final _textTheme = TextTheme(
  displayLarge: _s(56, FontWeight.w800, 60, -0.03),
  displayMedium: _s(44, FontWeight.w800, 48, -0.03),
  displaySmall: _s(36, FontWeight.w800, 40, -0.02),
  headlineLarge: _s(32, FontWeight.w800, 38, -0.02),
  headlineMedium: _s(28, FontWeight.w800, 34, -0.02),
  headlineSmall: _s(22, FontWeight.w700, 28, -0.01),
  titleLarge: _s(20, FontWeight.w700, 26, -0.01),
  titleMedium: _s(16, FontWeight.w700, 22),
  titleSmall: _s(14, FontWeight.w600, 20),
  bodyLarge: _s(16, FontWeight.w500, 22),
  bodyMedium: _s(14, FontWeight.w500, 20),
  bodySmall: _s(12, FontWeight.w500, 16),
  labelLarge: _s(14, FontWeight.w600, 18),
  labelMedium: _s(12, FontWeight.w600, 16, 0.01),
  labelSmall: _s(11, FontWeight.w600, 14, 0.02),
);

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: C.emerald600, onPrimary: Colors.white,
  primaryContainer: Color(0xFFD1FAE5), onPrimaryContainer: Color(0xFF064E3B),
  secondary: C.ink600, onSecondary: Colors.white,
  secondaryContainer: Color(0xFFE2F5EC), onSecondaryContainer: Color(0xFF064E3B),
  tertiary: Color(0xFF3B6BF6), onTertiary: Colors.white,
  tertiaryContainer: Color(0xFFE6EDFF), onTertiaryContainer: Color(0xFF1E3A8A),
  error: Color(0xFFE5484D), onError: Colors.white,
  errorContainer: Color(0xFFFDE8E8), onErrorContainer: Color(0xFF8A1C1C),
  surface: Colors.white, onSurface: C.ink900,
  onSurfaceVariant: C.ink600,
  outline: C.mist300, outlineVariant: C.mist200,
  surfaceContainerLowest: Colors.white, surfaceContainerLow: Color(0xFFF8FAFC),
  surfaceContainer: Colors.white, surfaceContainerHigh: Color(0xFFF5F7FA), surfaceContainerHighest: C.mist200,
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF34D399), onPrimary: Color(0xFF00281A),
  primaryContainer: Color(0xFF0F3D2E), onPrimaryContainer: Color(0xFFA7F3D0),
  secondary: Color(0xFFA3B3AC), onSecondary: Color(0xFF0B1512),
  secondaryContainer: Color(0xFF1C3A2F), onSecondaryContainer: Color(0xFFCFF5E4),
  tertiary: Color(0xFF8FA8FF), onTertiary: Color(0xFF0B1530),
  tertiaryContainer: Color(0xFF1D2A52), onTertiaryContainer: Color(0xFFDCE4FF),
  error: Color(0xFFFF7A7F), onError: Color(0xFF3A0A0C),
  errorContainer: Color(0xFF4A1416), onErrorContainer: Color(0xFFFFDADB),
  surface: C.night900, onSurface: Color(0xFFE8EFEC),
  onSurfaceVariant: Color(0xFF9DB0A8),
  outline: C.night500, outlineVariant: C.night700,
  surfaceContainerLowest: C.night950, surfaceContainerLow: C.night900,
  surfaceContainer: C.night900, surfaceContainerHigh: C.night800, surfaceContainerHighest: C.night700,
);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final cs = dark ? _dark : _light;
  final tt = _textTheme.apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: dark ? C.night950 : C.mist100,
    fontFamily: _font,
    textTheme: tt,
    splashFactory: InkSparkle.splashFactory,
    extensions: [
      dark
          ? const BitelyExtras(hero: Brushes.heroDark, isDark: true, cardShadow: Color(0x66000000))
          : const BitelyExtras(hero: Brushes.hero, isDark: false, cardShadow: Color(0x260F172A)),
    ],
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: cs.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: cs.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: cs.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
