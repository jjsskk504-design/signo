import 'package:flutter/material.dart';

import 'cjk_fonts.dart';

/// Design v3: in dark mode a near-black page, charcoal cards and one lime
/// accent for "what to do now" (lime buttons carry dark text); in light mode
/// the same layout on warm paper-grey with the brand green.
abstract final class AppTheme {
  static const brand = Color(0xFF0A9A00);

  /// The dark design's lime, and the light and deep ends of its gradient on
  /// the big buttons.
  static const lime = Color(0xFFA6EE4B);
  static const limeLight = Color(0xFFC4F77A);
  static const limeDeep = Color(0xFF7FD12A);
  static const onLime = Color(0xFF0E1A05);

  /// The page behind the home and study tabs: dark green at the top fading
  /// to black in dark mode (top to bottom, so the few steps the dark colours
  /// show run along the layout rather than across it); the plain surface in
  /// light mode.
  static BoxDecoration page(ColorScheme s) => s.brightness == Brightness.dark
      ? const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF10211A), Color(0xFF0A130E), Color(0xFF080A09)],
            stops: [0, .35, .8],
          ),
        )
      : BoxDecoration(color: s.surface);

  /// The lime gradient of the main buttons in dark mode; the plain primary
  /// colour in light mode.
  static Gradient actionGradient(ColorScheme s) => s.brightness == Brightness.dark
      ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [limeLight, lime, limeDeep])
      : LinearGradient(colors: [s.primary, s.primary]);
  // Blue and orange: a pair people with colour-blindness still tell apart.
  // The two answers also differ by icon, word and side.
  static const known = Color(0xFF1E63D6);
  static const unknown = Color(0xFFE8590C);

  static const _light = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF078A00),
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFE2F3DD),
    onPrimaryContainer: Color(0xFF0B3B07),
    secondary: Color(0xFF3F5F3A),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFEAEAE5),
    onSecondaryContainer: Color(0xFF121212),
    tertiary: Color(0xFF8A6A00),
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFFFF4D6),
    onTertiaryContainer: Color(0xFF5A4300),
    error: Color(0xFFD32F2F),
    onError: Colors.white,
    surface: Color(0xFFF2F2EE),
    onSurface: Color(0xFF121212),
    onSurfaceVariant: Color(0xFF5F5F5A),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: Color(0xFFF7F7F4),
    surfaceContainerHigh: Color(0xFFEAEAE5),
    surfaceContainerHighest: Color(0xFFE2E2DC),
    outline: Color(0xFF8C8C86),
    outlineVariant: Color(0xFFD9D9D3),
  );

  static const _dark = ColorScheme(
    brightness: Brightness.dark,
    primary: lime,
    onPrimary: onLime,
    primaryContainer: Color(0xFF1F2E12),
    onPrimaryContainer: Color(0xFFD9F7B4),
    secondary: Color(0xFFA9C9A2),
    onSecondary: Color(0xFF102010),
    secondaryContainer: Color(0xFF252925),
    onSecondaryContainer: Color(0xFFF2F4F1),
    tertiary: Color(0xFFF5D27A),
    onTertiary: Color(0xFF3A2C00),
    tertiaryContainer: Color(0xFF3A3220),
    onTertiaryContainer: Color(0xFFFBE7B0),
    error: Color(0xFFFF6F6F),
    onError: Color(0xFF2B0000),
    surface: Color(0xFF0A0C0B),
    onSurface: Color(0xFFF3F5F2),
    onSurfaceVariant: Color(0xFFA3A9A1),
    surfaceContainerLowest: Color(0xFF151917),
    surfaceContainerLow: Color(0xFF181C1A),
    surfaceContainer: Color(0xFF1B201D),
    surfaceContainerHigh: Color(0xFF232825),
    surfaceContainerHighest: Color(0xFF2C322E),
    outline: Color(0xFF69716A),
    outlineVariant: Color(0xFF29302B),
  );

  static ThemeData light([String lang = 'en']) => _build(_light, lang);
  static ThemeData dark([String lang = 'en']) => _build(_dark, lang);

  /// The swipe study screen's own dark look, whatever the phone is set to:
  /// a charcoal page, slightly lighter cards and quiet borders.
  static ThemeData study([String lang = 'en']) => _build(
        _dark.copyWith(
          surface: const Color(0xFF0D0F11),
          surfaceContainerLowest: const Color(0xFF16191C),
          surfaceContainerHigh: const Color(0xFF22262B),
          surfaceContainerHighest: const Color(0xFF2B3036),
          outlineVariant: const Color(0xFF2A2E34),
        ),
        lang,
      );

  /// Han characters look different in Japanese, Chinese and Korean, so the
  /// app language decides which CJK fonts come first. Names that aren't
  /// installed are skipped; the system fills in the rest.
  static List<String> fontFallback(String lang) {
    const ko = ['Apple SD Gothic Neo', 'Noto Sans KR', 'Malgun Gothic'];
    const ja = ['Hiragino Sans', 'Noto Sans JP', 'Yu Gothic'];
    const zh = ['PingFang SC', 'Noto Sans SC', 'Microsoft YaHei'];
    const emoji = ['Apple Color Emoji', 'Noto Color Emoji', 'Segoe UI Emoji'];
    // Web: the bundled Japanese and Chinese pieces (the names above are
    // system fonts, which the web engine can't use).
    final bundled = cjkFallbackFamilies(lang);
    return switch (lang.split('-').first) {
      'ja' => [...ja, ...ko, ...zh, ...bundled, ...emoji],
      'zh' => [...zh, ...ko, ...ja, ...bundled, ...emoji],
      _ => [...ko, ...ja, ...zh, ...bundled, ...emoji],
    };
  }

  static ThemeData _build(ColorScheme s, String lang) {
    const pill = StadiumBorder();
    final base = ThemeData(
      colorScheme: s,
      useMaterial3: true,
      scaffoldBackgroundColor: s.surface,
      fontFamilyFallback: fontFallback(lang),
    );
    final text = base.textTheme.apply(bodyColor: s.onSurface, displayColor: s.onSurface);
    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.2),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        foregroundColor: s.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: s.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: s.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: pill, textStyle: text.labelLarge),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: pill,
          foregroundColor: s.onSurface,
          side: BorderSide(color: s.outlineVariant, width: 1.5),
          backgroundColor: s.surfaceContainerLowest,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: pill, foregroundColor: s.primary)),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: const CircleBorder())),
      chipTheme: base.chipTheme.copyWith(
        shape: pill,
        side: BorderSide(color: s.outlineVariant, width: 1.5),
        backgroundColor: s.surfaceContainerLowest,
        selectedColor: s.primary,
        secondarySelectedColor: s.primary,
        labelStyle: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: s.onPrimary, fontWeight: FontWeight.w600),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: s.primary,
        linearTrackColor: s.surfaceContainerHigh,
        linearMinHeight: 6,
      ),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: s.surface, surfaceTintColor: Colors.transparent),
      dividerTheme: DividerThemeData(color: s.outlineVariant),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? s.onPrimary : null),
        trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? s.primary : null),
      ),
    );
  }
}
