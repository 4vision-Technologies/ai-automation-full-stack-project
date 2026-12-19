import 'package:flutter/material.dart';

/// Origyn Studio design tokens — dark editorial studio with a lime accent.
abstract final class AppColors {
  static const Color bg = Color(0xFF090A0C);
  static const Color bgElev = Color(0xFF0D0F12);
  static const Color panel = Color(0xFF111316);
  static const Color panel2 = Color(0xFF171A1E);
  static const Color panel3 = Color(0xFF1D2126);

  static const Color line = Color(0x14FFFFFF);
  static const Color lineStrong = Color(0x26FFFFFF);

  static const Color text = Color(0xFFF4F1E8);
  static const Color textSoft = Color(0xFFD5D2C9);
  static const Color muted = Color(0xFF989B9F);
  static const Color muted2 = Color(0xFF6C7075);

  static const Color lime = Color(0xFFD8FF5F);
  static const Color coral = Color(0xFFFF8A5B);
  static const Color violet = Color(0xFFA78BFA);
  static const Color cyan = Color(0xFF6EE7E7);
  static const Color amber = Color(0xFFFFB45A);
  static const Color danger = Color(0xFFFF6B6B);
  static const Color ink = Color(0xFF0B0C0E);

  static const Color limeSoft = Color(0x1FD8FF5F);
  static const Color dangerSoft = Color(0x1FFF6B6B);
  static const Color cyanSoft = Color(0x1F6EE7E7);
  static const Color coralSoft = Color(0x1FFF8A5B);
  static const Color violetSoft = Color(0x1FA78BFA);

  /// Parses `#RRGGBB` / `#RGB` strings defensively, falling back to lime.
  static Color fromHex(String? hex, {Color fallback = lime}) {
    if (hex == null) return fallback;
    var clean = hex.replaceAll('#', '').trim();
    if (clean.length == 3) {
      clean = clean.split('').map((c) => '$c$c').join();
    }
    if (clean.length != 6) return fallback;
    final value = int.tryParse(clean, radix: 16);
    if (value == null) return fallback;
    return Color(0xFF000000 | value);
  }
}
