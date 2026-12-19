import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// Shared typography helpers so every screen reads from one source of truth.
abstract final class AppFonts {
  static const String serif = 'Georgia';
  static const List<String> serifFallback = ['Iowan Old Style', 'Palatino', 'Noto Serif', 'serif'];
  static const List<String> monoFallback = ['SF Mono', 'Menlo', 'Roboto Mono', 'monospace'];
}

abstract final class AppText {
  static TextStyle serif({
    double size = 28,
    FontWeight weight = FontWeight.w600,
    Color color = AppColors.text,
    double height = 1.12,
    double letterSpacing = -0.4,
  }) {
    return TextStyle(
      fontFamily: AppFonts.serif,
      fontFamilyFallback: AppFonts.serifFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle mono({
    double size = 11,
    Color color = AppColors.muted,
    FontWeight weight = FontWeight.w600,
    double letterSpacing = 1.2,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: AppFonts.monoFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.3,
    );
  }

  static TextStyle body({
    double size = 14.5,
    Color color = AppColors.textSoft,
    FontWeight weight = FontWeight.w400,
    double height = 1.5,
  }) {
    return TextStyle(fontSize: size, color: color, fontWeight: weight, height: height);
  }
}

abstract final class AppTheme {
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.lime,
      onPrimary: AppColors.ink,
      secondary: AppColors.cyan,
      onSecondary: AppColors.ink,
      surface: AppColors.panel,
      onSurface: AppColors.text,
      error: AppColors.danger,
      onError: AppColors.ink,
      outline: AppColors.lineStrong,
    );

    final baseText = ThemeData.dark(useMaterial3: true).textTheme.apply(
          bodyColor: AppColors.textSoft,
          displayColor: AppColors.text,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      splashFactory: InkSparkle.splashFactory,
      dividerColor: AppColors.line,
      textTheme: baseText.copyWith(
        bodyLarge: AppText.body(size: 15),
        bodyMedium: AppText.body(),
        bodySmall: AppText.body(size: 12.5, color: AppColors.muted),
        labelLarge: AppText.body(size: 14, weight: FontWeight.w600, color: AppColors.text),
        titleLarge: AppText.serif(size: 24),
        titleMedium: AppText.serif(size: 20),
        titleSmall: AppText.serif(size: 17),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.panel2,
        hintStyle: AppText.body(color: AppColors.muted2),
        labelStyle: AppText.body(color: AppColors.muted, size: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.lime, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.panel3,
        contentTextStyle: AppText.body(color: AppColors.text, size: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.bgElev,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.bgElev,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.bgElev,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.limeSoft,
        height: 68,
        labelTextStyle: WidgetStatePropertyAll(AppText.body(size: 11.5, color: AppColors.textSoft)),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? AppColors.lime : AppColors.muted,
            size: 22,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.bgElev,
        indicatorColor: AppColors.limeSoft,
        selectedIconTheme: const IconThemeData(color: AppColors.lime, size: 22),
        unselectedIconTheme: const IconThemeData(color: AppColors.muted, size: 22),
        selectedLabelTextStyle: AppText.body(size: 12, color: AppColors.text, weight: FontWeight.w600),
        unselectedLabelTextStyle: AppText.body(size: 12, color: AppColors.muted),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.lime,
        linearTrackColor: Color(0x1AFFFFFF),
        circularTrackColor: Color(0x1AFFFFFF),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.bgElev,
      ),
    );
  }
}

/// Keeps the workspace layout readable on large screens while staying
/// edge-to-edge on phones.
abstract final class AppLayout {
  static const double maxWidth = 1180;
  static const double gutter = 18;
  static const double compactBreakpoint = 700;
  static const double railBreakpoint = 960;

  static bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < compactBreakpoint;
  static bool useRail(BuildContext context) => MediaQuery.sizeOf(context).width >= railBreakpoint;
}
