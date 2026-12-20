import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const seed = Color(0xFFB39DDB);

  static Color stretchAccent(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFEAB8F0) : const Color(0xFF9C5BB0);

  static Color onStretchAccent(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF471E52) : Colors.white;

  static Color stretchContainer(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF4D2B57) : const Color(0xFFF3D5F7);

  static Color onStretchContainer(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFFAE4FF) : const Color(0xFF532361);

  static Color listeningAccent(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFA0E4DE) : const Color(0xFF55A8A2);

  static Color onListeningAccent(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF13423F) : Colors.white;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light).copyWith(
      primary: const Color(0xFF7B61C4),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE3D7FF),
      onPrimaryContainer: const Color(0xFF362266),
      secondary: const Color(0xFF3E8C76),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFCDEEE2),
      onSecondaryContainer: const Color(0xFF1A4B3D),
      tertiary: const Color(0xFFB8635A),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFFFDDD5),
      onTertiaryContainer: const Color(0xFF5E2921),
      error: const Color(0xFFC45B6E),
      onError: Colors.white,
      errorContainer: const Color(0xFFFFD8DF),
      onErrorContainer: const Color(0xFF6B2231),
      surface: const Color(0xFFFAF6FD),
      onSurface: const Color(0xFF322942),
      onSurfaceVariant: const Color(0xFF685D7A),
      outline: const Color(0xFF9789AD),
      outlineVariant: const Color(0xFFDDD2EC),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFF5EFFB),
      surfaceContainer: const Color(0xFFEFE7F8),
      surfaceContainerHigh: const Color(0xFFE9DFF5),
      surfaceContainerHighest: const Color(0xFFE0D4F0),
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).copyWith(
      primary: const Color(0xFFCCB8FF),
      onPrimary: const Color(0xFF31205A),
      primaryContainer: const Color(0xFF44346E),
      onPrimaryContainer: const Color(0xFFECE2FF),
      secondary: const Color(0xFFA8E6CF),
      onSecondary: const Color(0xFF144033),
      secondaryContainer: const Color(0xFF274D42),
      onSecondaryContainer: const Color(0xFFD6F7EA),
      tertiary: const Color(0xFFFFC4B8),
      onTertiary: const Color(0xFF522219),
      tertiaryContainer: const Color(0xFF5C342C),
      onTertiaryContainer: const Color(0xFFFFE2DC),
      error: const Color(0xFFFFB3C1),
      onError: const Color(0xFF591826),
      errorContainer: const Color(0xFF5E2835),
      onErrorContainer: const Color(0xFFFFDCE3),
      surface: const Color(0xFF181520),
      onSurface: const Color(0xFFF2ECF8),
      onSurfaceVariant: const Color(0xFFC4B8D4),
      outline: const Color(0xFF8E80A3),
      outlineVariant: const Color(0xFF433A56),
      surfaceContainerLowest: const Color(0xFF120F1A),
      surfaceContainerLow: const Color(0xFF1E1A28),
      surfaceContainer: const Color(0xFF241F30),
      surfaceContainerHigh: const Color(0xFF2C263B),
      surfaceContainerHighest: const Color(0xFF352E47),
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
