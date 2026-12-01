import 'package:flutter/material.dart';

/// Gold for money, calm greys for everything else — same look as the web system.
class AppColors {
  static const gold = Color(0xFFB45309);
  static const goldBright = Color(0xFFD97706);
  static const goldSoft = Color(0xFFFDF0DC);
  static const ink = Color(0xFF0F1720);
  static const muted = Color(0xFF64748B);
  static const line = Color(0xFFDCE3EA);
  static const bg = Color(0xFFECEFF3);
  static const good = Color(0xFF15803D);
  static const danger = Color(0xFFBE123C);
  static const dangerSoft = Color(0xFFFFE4E9);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.goldBright,
    brightness: b,
    primary: dark ? const Color(0xFFF0A83A) : AppColors.gold,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0B1014) : AppColors.bg,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF101820) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
  );
}
