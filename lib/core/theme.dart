import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// "Dark Glass" palette: near-black charcoal, frosted translucent surfaces and a neon lime → teal accent.
/// Token names are kept from the native port so every screen re-skins from here.
class C {
  // Accent (neon lime → teal)
  static const lime = Color(0xFFB6FF3B);
  static const teal = Color(0xFF16E0B4);
  static const purple = Color(0xFF9B6BFF);
  static const emerald500 = teal;
  static const emerald600 = lime; // primary
  static const emerald700 = Color(0xFF7FD61F);
  static const lime400 = lime;
  static const forest900 = Color(0xFF0B0D10);
  static const forest800 = Color(0xFF15181C);
  // Macros
  static const protein = lime;
  static const carbs = teal;
  static const fat = purple;
  // Meals
  static const breakfast = Color(0xFFFFB547);
  static const lunch = teal;
  static const dinner = purple;
  static const snack = Color(0xFFFF6BAE);
  // Neutrals
  static const ink900 = Color(0xFFF4F6F8);
  static const ink600 = Color(0xFF9AA1AB);
  static const ink400 = Color(0xFF6B727C);
  static const mist100 = Color(0xFF0B0D10);
  static const mist200 = Color(0xFF15181C);
  static const mist300 = Color(0xFF23272D);
  // Backgrounds
  static const bg = Color(0xFF0B0D10);
  static const bgTop = Color(0xFF111419);
  static const bgBottom = Color(0xFF07080A);
  static const night950 = bg;
  static const night900 = Color(0xFF14171B);
  static const night800 = Color(0xFF1B1F24);
  static const night700 = Color(0xFF252A31);
  static const night500 = Color(0xFF3A414A);
  // Feature accents
  static const water = Color(0xFF3BB2FF);
  static const waterDeep = Color(0xFF2D6BFF);
  static const fast = Color(0xFFFF9F43);
  static const weight = Color(0xFF16E0B4);
  static const recipe = Color(0xFFFF7A59);
  static const plan = Color(0xFF9B6BFF);
  static const danger = Color(0xFFFF5C6C);
  // Pro (neon, with a warm crown)
  static const proGold = lime;
  static const proGoldDeep = teal;
  static const crown = Color(0xFFFFD166);
  // Glass
  static const glass = Color(0x0FFFFFFF); // ~6% white
  static const glassHi = Color(0x17FFFFFF); // ~9% white
  static const glassBorder = Color(0x17FFFFFF); // ~9% white
  static const parchment = night900;
  static const parchmentEdge = glassBorder;
  static const lamp = lime;
}

class Brushes {
  /// Hero glass: slightly brighter frosted panel used for the big cards (white text sits on it).
  static const hero = LinearGradient(
      colors: [Color(0x1CFFFFFF), Color(0x0DFFFFFF)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const heroDark = hero;
  /// Primary neon accent.
  static const accent = LinearGradient(colors: [C.lime, C.teal], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const accentV = LinearGradient(colors: [C.lime, C.teal], begin: Alignment.topCenter, end: Alignment.bottomCenter);
  /// Ring sweeps, spread along the filled arc.
  static const ring = [C.lime, Color(0xFF5CF08A), C.teal];
  static const waterRing = [Color(0xFF7FD3FF), C.water, C.waterDeep];
  static const fastRing = [Color(0xFFFFD166), C.fast, Color(0xFFFF5E62)];
  static const waterBars = LinearGradient(colors: [Color(0xFF7FD3FF), C.waterDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter);
  static const insightHero = hero;
  static const proHero = LinearGradient(
      colors: [Color(0xFF1A2318), Color(0xFF10161A), Color(0xFF151027)], stops: [0, .55, 1], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const gold = accent;
}

/// Extra theme values that Material's ColorScheme doesn't cover.
@immutable
class BitelyExtras extends ThemeExtension<BitelyExtras> {
  final Gradient hero;
  final bool isDark;
  final Color cardShadow;
  /// 1px glass edge around panels.
  final Color cardBorder;
  /// Accent glow colour for rings, active nav and highlights.
  final Color glow;
  /// Frosted panel fill.
  final Color glass;
  const BitelyExtras({
    required this.hero,
    required this.isDark,
    required this.cardShadow,
    required this.cardBorder,
    required this.glow,
    required this.glass,
  });
  @override
  BitelyExtras copyWith({Gradient? hero, bool? isDark, Color? cardShadow}) => BitelyExtras(
      hero: hero ?? this.hero, isDark: isDark ?? this.isDark, cardShadow: cardShadow ?? this.cardShadow, cardBorder: cardBorder, glow: glow, glass: glass);
  @override
  BitelyExtras lerp(BitelyExtras? other, double t) => t < .5 ? this : (other ?? this);
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  BitelyExtras get bx => Theme.of(this).extension<BitelyExtras>()!;
}

const _body = 'Inter';
const _display = 'InterDisplay';
const _fallback = ['BitelySymbols'];

TextStyle _s(double size, FontWeight w, double line, [double spacing = 0]) => TextStyle(
    fontFamily: _body, fontFamilyFallback: _fallback, fontSize: size, fontWeight: w, height: line / size, letterSpacing: spacing * size);

/// Tight geometric display cut for big numbers and headings.
TextStyle _d(double size, FontWeight w, double line, [double spacing = 0]) => TextStyle(
    fontFamily: _display,
    fontFamilyFallback: _fallback,
    fontSize: size,
    fontWeight: w,
    height: line / size,
    letterSpacing: spacing * size,
    fontFeatures: const [FontFeature.tabularFigures()]);

final _textTheme = TextTheme(
  displayLarge: _d(60, FontWeight.w800, 62, -0.035),
  displayMedium: _d(46, FontWeight.w800, 50, -0.03),
  displaySmall: _d(36, FontWeight.w700, 40, -0.025),
  headlineLarge: _d(32, FontWeight.w700, 38, -0.02),
  headlineMedium: _d(26, FontWeight.w700, 32, -0.015),
  headlineSmall: _d(22, FontWeight.w700, 28, -0.01),
  titleLarge: _d(19, FontWeight.w600, 24, -0.005),
  titleMedium: _s(16, FontWeight.w600, 22, -0.005),
  titleSmall: _s(14, FontWeight.w600, 20),
  bodyLarge: _s(16, FontWeight.w400, 23),
  bodyMedium: _s(14, FontWeight.w400, 20),
  bodySmall: _s(12, FontWeight.w400, 16),
  labelLarge: _s(14, FontWeight.w600, 18),
  labelMedium: _s(12, FontWeight.w500, 16, 0.01),
  labelSmall: _s(11, FontWeight.w500, 14, 0.02),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: C.lime, onPrimary: C.bg,
  primaryContainer: Color(0xFF1F2A12), onPrimaryContainer: Color(0xFFD9FF9C),
  secondary: C.teal, onSecondary: C.bg,
  secondaryContainer: Color(0xFF0E2A24), onSecondaryContainer: Color(0xFFA6F5E2),
  tertiary: C.purple, onTertiary: Colors.white,
  tertiaryContainer: Color(0xFF221A3A), onTertiaryContainer: Color(0xFFDCCFFF),
  error: C.danger, onError: Colors.white,
  errorContainer: Color(0xFF3A1519), onErrorContainer: Color(0xFFFFD3D7),
  surface: C.night900, onSurface: C.ink900,
  onSurfaceVariant: C.ink600,
  outline: Color(0x29FFFFFF), outlineVariant: Color(0x14FFFFFF),
  surfaceContainerLowest: C.bg, surfaceContainerLow: Color(0xFF111418),
  surfaceContainer: C.night900, surfaceContainerHigh: C.night800, surfaceContainerHighest: C.night700,
);

/// Dark-first: Bitely ships one polished dark theme ([b] is accepted for API compatibility).
ThemeData buildTheme([Brightness b = Brightness.dark]) {
  const cs = _dark;
  final tt = _textTheme.apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: cs,
    // Screens are transparent so the shared charcoal backdrop (GlassBackdrop) shows through everywhere.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: C.night900,
    fontFamily: _body,
    textTheme: tt,
    splashFactory: InkRipple.splashFactory,
    splashColor: Colors.white.withValues(alpha: 0.06),
    highlightColor: Colors.white.withValues(alpha: 0.04),
    dividerTheme: const DividerThemeData(color: Color(0x12FFFFFF), thickness: 1, space: 1),
    iconTheme: const IconThemeData(color: C.ink900),
    extensions: const [
      BitelyExtras(
        hero: Brushes.hero,
        isDark: true,
        cardShadow: Color(0x73000000),
        cardBorder: C.glassBorder,
        glow: C.lime,
        glass: C.glass,
      ),
    ],
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x0DFFFFFF),
      border: border(const Color(0x1AFFFFFF)),
      enabledBorder: border(const Color(0x1AFFFFFF)),
      focusedBorder: border(C.lime, 1.5),
      errorBorder: border(C.danger),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
      floatingLabelStyle: tt.bodyMedium?.copyWith(color: C.lime),
      hintStyle: tt.bodyLarge?.copyWith(color: C.ink400),
      suffixStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
    ),
    textSelectionTheme: TextSelectionThemeData(
        cursorColor: C.lime, selectionColor: C.lime.withValues(alpha: 0.3), selectionHandleColor: C.lime),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
    }),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.bg : C.ink600),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : const Color(0x14FFFFFF)),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : const Color(0x29FFFFFF)),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(C.bg),
      side: const BorderSide(color: Color(0x40FFFFFF), width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : C.ink600)),
    sliderTheme: SliderThemeData(
      activeTrackColor: C.lime,
      inactiveTrackColor: const Color(0x1AFFFFFF),
      thumbColor: C.lime,
      overlayColor: C.lime.withValues(alpha: 0.12),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.lime, linearTrackColor: Color(0x14FFFFFF)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.lime, textStyle: tt.labelLarge)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, textStyle: tt.labelLarge, shape: const StadiumBorder())),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: C.ink900, side: const BorderSide(color: Color(0x29FFFFFF)), shape: const StadiumBorder(), textStyle: tt.labelLarge)),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0x0DFFFFFF),
      selectedColor: C.lime.withValues(alpha: 0.16),
      side: const BorderSide(color: Color(0x1AFFFFFF)),
      labelStyle: tt.labelLarge,
      shape: const StadiumBorder(),
    ),
    listTileTheme: ListTileThemeData(iconColor: C.ink600, textColor: C.ink900, titleTextStyle: tt.titleSmall, subtitleTextStyle: tt.bodySmall?.copyWith(color: C.ink600)),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFF15181D),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: C.glassBorder)),
      titleTextStyle: tt.headlineSmall,
      contentTextStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xE615181D),
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Color(0xE615181D),
      showDragHandle: true,
      dragHandleColor: Color(0x40FFFFFF),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)), side: BorderSide(color: C.glassBorder)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xFF181B20),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.glassBorder)),
      textStyle: tt.bodyMedium,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: const Color(0xFF15181D),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      todayForegroundColor: const WidgetStatePropertyAll(C.lime),
      todayBorder: const BorderSide(color: C.lime),
      dayForegroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.bg : C.ink900),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : null),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: const Color(0xFF15181D),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      dialHandColor: C.lime,
      hourMinuteColor: const Color(0x14FFFFFF),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xF21A1E23),
      contentTextStyle: tt.bodyMedium?.copyWith(color: C.ink900),
      actionTextColor: C.lime,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.glassBorder)),
    ),
  );
}

/// Frosted blur for floating chrome (bottom nav, sheets). Use sparingly: it is the expensive part of glass.
ImageFilter glassBlur([double sigma = 22]) => ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
