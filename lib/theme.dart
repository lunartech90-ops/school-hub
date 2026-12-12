import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// SchoolHub visual identity: deep navy, clear blue and restrained gold.
const brandNavy = Color(0xFF10254F);
const brandBlue = Color(0xFF2864D7);
const brandCyan = Color(0xFF38BDF8);
const brandPurple = Color(0xFF6865D9);
const accentGold = Color(0xFFF2B84B);
const paleBg = Color(0xFFF5F7FC);
const darkBg = Color(0xFF09152D);
const darkCard = Color(0xFF122342);
const hairline = Color(0xFFE4EAF4);

const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF10254F), Color(0xFF1C438F), Color(0xFF2864D7)],
);

Color tint(Color c, double opacity) => c.withAlpha((opacity * 255).round());

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: brandBlue,
    brightness: brightness,
    primary: dark ? const Color(0xFF8FB5FF) : brandNavy,
    secondary: dark ? const Color(0xFFF2C66D) : const Color(0xFFB47B16),
    surface: dark ? darkCard : Colors.white,
  );
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: dark ? const Color(0xFFE8EEF9) : const Color(0xFF1B2B49),
    displayColor: dark ? Colors.white : brandNavy,
  );
  final ink = dark ? Colors.white : brandNavy;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: BorderSide(color: dark ? Colors.white24 : hairline),
  );

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: dark ? darkBg : paleBg,
    dividerColor: dark ? Colors.white12 : hairline,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? darkCard : Colors.white,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      shadowColor: tint(brandNavy, .08),
      titleTextStyle: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: ink,
        letterSpacing: -.25,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Colors.white.withAlpha(15) : Colors.white,
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: brandBlue, width: 1.7),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC4C55)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      hintStyle: TextStyle(color: dark ? Colors.white54 : const Color(0xFF8995A9)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: dark ? brandBlue : brandNavy,
        foregroundColor: Colors.white,
        disabledBackgroundColor: dark ? Colors.white12 : const Color(0xFFDCE3EF),
        disabledForegroundColor: dark ? Colors.white38 : const Color(0xFF8A96A8),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? Colors.white : brandNavy,
        side: BorderSide(color: dark ? Colors.white24 : const Color(0xFFCBD5E5)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: dark ? const Color(0xFF9DBEFF) : brandBlue,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? Colors.white10 : Colors.white,
      selectedColor: tint(brandBlue, .16),
      side: BorderSide(color: dark ? Colors.white24 : hairline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: text.labelMedium,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? darkCard : Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tint(dark ? const Color(0xFF8FB5FF) : brandBlue, .15),
      height: 70,
      labelTextStyle: WidgetStatePropertyAll(
        text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? darkCard : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

Color mutedText(BuildContext context) => Theme.of(context).colorScheme.onSurface.withAlpha(150);
Color accent(BuildContext context) => Theme.of(context).colorScheme.primary;
