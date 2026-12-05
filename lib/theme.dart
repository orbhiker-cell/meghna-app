import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Premium look for Meghna Marketing: deep charcoal with gold accents,
/// Playfair Display for headings and Inter for body text.
class PremiumTheme {
  static const gold = Color(0xFFC9A14A);
  static const goldLight = Color(0xFFE8CC85);
  static const charcoal = Color(0xFF111111);
  static const surface = Color(0xFF1A1918);
  static const surfaceHigh = Color(0xFF242220);

  static TextStyle _serif(TextStyle? base, {FontWeight w = FontWeight.w600}) =>
      GoogleFonts.playfairDisplay(textStyle: base, fontWeight: w);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: gold,
      brightness: Brightness.dark,
    ).copyWith(
      primary: gold,
      onPrimary: const Color(0xFF1A1407),
      secondary: goldLight,
      onSecondary: const Color(0xFF1A1407),
      surface: surface,
      onSurface: const Color(0xFFEDE6D8),
      surfaceContainerHighest: surfaceHigh,
      primaryContainer: const Color(0xFF3A3020),
      onPrimaryContainer: goldLight,
      secondaryContainer: const Color(0xFF332A1A),
      onSecondaryContainer: goldLight,
      outline: gold.withValues(alpha: 0.35),
      outlineVariant: gold.withValues(alpha: 0.18),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: charcoal,
    );
    final body = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    final text = body.copyWith(
      displaySmall: _serif(body.displaySmall),
      headlineLarge: _serif(body.headlineLarge),
      headlineMedium: _serif(body.headlineMedium),
      headlineSmall: _serif(body.headlineSmall),
      titleLarge: _serif(body.titleLarge),
      titleMedium: body.titleMedium?.copyWith(
          fontWeight: FontWeight.w600, letterSpacing: 0.2),
    );

    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: gold.withValues(alpha: 0.18)),
    );

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: charcoal,
        foregroundColor: goldLight,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: GoogleFonts.playfairDisplay(
            fontSize: 22, color: goldLight, fontWeight: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        color: surfaceHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: rounded,
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: surface),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: surface,
        indicatorColor: gold.withValues(alpha: 0.22),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: goldLight,
        selectedColor: goldLight,
        selectedTileColor: gold.withValues(alpha: 0.16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: const Color(0xFF1A1407),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.inter(
              fontWeight: FontWeight.w600, letterSpacing: 0.3),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: goldLight,
          side: BorderSide(color: gold.withValues(alpha: 0.6)),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: goldLight),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: gold.withValues(alpha: 0.25)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: gold.withValues(alpha: 0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: gold, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHigh,
        selectedColor: gold.withValues(alpha: 0.28),
        side: BorderSide(color: gold.withValues(alpha: 0.3)),
        labelStyle: GoogleFonts.inter(color: scheme.onSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: DividerThemeData(color: gold.withValues(alpha: 0.15)),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceHigh,
        contentTextStyle: GoogleFonts.inter(color: goldLight),
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: gold),
    );
  }
}
