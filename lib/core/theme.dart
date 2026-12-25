import 'package:material_ui/material_ui.dart';

/// Warm ivory / deep ink palette with a single gold accent, echoing the
/// concert-programme feel of a Carnatic music book.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceStrong,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.gold,
    required this.goldSoft,
    required this.ok,
    required this.okSoft,
    required this.warn,
    required this.ring,
    required this.shadow,
  });

  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceStrong;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color line;
  final Color gold;
  final Color goldSoft;
  final Color ok;
  final Color okSoft;
  final Color warn;
  final Color ring;
  final Color shadow;

  bool get isDark => bg.computeLuminance() < 0.2;

  static const Palette light = Palette(
    bg: Color(0xFFFBF8F3),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF3EFE8),
    surfaceStrong: Color(0xFFE9E3D8),
    ink: Color(0xFF1E1B17),
    inkSoft: Color(0xFF6E6559),
    inkFaint: Color(0xFFA79D8E),
    line: Color(0xFFE5DED3),
    gold: Color(0xFFB47A25),
    goldSoft: Color(0xFFF1E3CB),
    ok: Color(0xFF5E9B4B),
    okSoft: Color(0xFFDDEBD4),
    warn: Color(0xFFB4553F),
    ring: Color(0x14000000),
    shadow: Color(0x142B2114),
  );

  static const Palette dark = Palette(
    bg: Color(0xFF12110F),
    surface: Color(0xFF1B1916),
    surfaceAlt: Color(0xFF24211D),
    surfaceStrong: Color(0xFF302C26),
    ink: Color(0xFFF4EFE6),
    inkSoft: Color(0xFFA79E90),
    inkFaint: Color(0xFF6F675C),
    line: Color(0xFF2E2A25),
    gold: Color(0xFFDBA748),
    goldSoft: Color(0xFF3A2F1F),
    ok: Color(0xFF7DBB63),
    okSoft: Color(0xFF25331F),
    warn: Color(0xFFE0795F),
    ring: Color(0x1FFFFFFF),
    shadow: Color(0x33000000),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>() ?? light;

  @override
  Palette copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? surfaceStrong,
    Color? ink,
    Color? inkSoft,
    Color? inkFaint,
    Color? line,
    Color? gold,
    Color? goldSoft,
    Color? ok,
    Color? okSoft,
    Color? warn,
    Color? ring,
    Color? shadow,
  }) {
    return Palette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkFaint: inkFaint ?? this.inkFaint,
      line: line ?? this.line,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      ok: ok ?? this.ok,
      okSoft: okSoft ?? this.okSoft,
      warn: warn ?? this.warn,
      ring: ring ?? this.ring,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    return Palette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      surfaceStrong: Color.lerp(surfaceStrong, other.surfaceStrong, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      inkFaint: Color.lerp(inkFaint, other.inkFaint, t)!,
      line: Color.lerp(line, other.line, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      okSoft: Color.lerp(okSoft, other.okSoft, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      ring: Color.lerp(ring, other.ring, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}

/// Typography: Cormorant Garamond for display, Manrope for interface text.
class AppText {
  const AppText._();

  static const String displayFamily = 'Cormorant';
  static const String sansFamily = 'Manrope';

  static TextStyle display(
    BuildContext context, {
    double size = 34,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double height = 1.02,
    double letterSpacing = 0.1,
  }) {
    return TextStyle(
      fontFamily: displayFamily,
      fontSize: size,
      fontWeight: weight,
      color: color ?? Palette.of(context).ink,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle sans(
    BuildContext context, {
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double height = 1.35,
    double letterSpacing = 0,
  }) {
    return TextStyle(
      fontFamily: sansFamily,
      fontSize: size,
      fontWeight: weight,
      color: color ?? Palette.of(context).ink,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Small tracked section label, e.g. "DIATONIC CHORDS".
  static TextStyle label(BuildContext context, {Color? color, double size = 11.5}) {
    return sans(
      context,
      size: size,
      weight: FontWeight.w800,
      color: color ?? Palette.of(context).gold,
      letterSpacing: 1.7,
      height: 1.1,
    );
  }
}

ThemeData buildAppTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.gold,
    brightness: brightness,
  ).copyWith(
    primary: palette.gold,
    onPrimary: palette.isDark ? const Color(0xFF1A1408) : Colors.white,
    surface: palette.surface,
    onSurface: palette.ink,
    secondary: palette.gold,
    outline: palette.line,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.bg,
    splashFactory: InkSparkle.splashFactory,
    extensions: [palette],
    textTheme: TextTheme(
      bodyMedium: TextStyle(fontFamily: AppText.sansFamily, color: palette.ink),
      bodyLarge: TextStyle(fontFamily: AppText.sansFamily, color: palette.ink),
      titleLarge: TextStyle(fontFamily: AppText.displayFamily, color: palette.ink),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
