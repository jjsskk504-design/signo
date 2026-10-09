import 'package:flutter/material.dart';

/// Design v3, "annotated street": the app reads like a well-set field guide
/// laid over real photos. Warm paper and ink instead of app-grey and neon;
/// one marker-yellow for "this is the text you picked"; a cobalt for how a
/// word is read (romanization, links). Structure comes from type, spacing
/// and hairlines, not from wrapping everything in rounded cards.
///
/// Roles:
/// * primary — ink. Main actions are ink buttons on paper.
/// * secondary — cobalt. Readings (romanization) and links.
/// * [marker] — the highlighter over chosen text on a photo.
/// * [known] / [unknown] — swipe answers only.
abstract final class AppTheme {
  /// Highlighter yellow: chosen text on photos, small "now" accents.
  static const marker = Color(0xFFFFD23F);

  /// Ink on [marker], in both themes.
  static const onMarker = Color(0xFF15140F);
  static const known = Color(0xFF2E7D4F);
  static const unknown = Color(0xFFD9472B);

  // Spacing scale (4-pt grid) and radii, used across screens.
  static const s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 16.0, s5 = 24.0, s6 = 32.0, s7 = 48.0;
  static const radius = 14.0, radiusLarge = 20.0;

  /// Page side margin; content is capped at [maxContentWidth] on tablets.
  static const gutter = 20.0, maxContentWidth = 560.0;

  static const _light = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF15140F),
    onPrimary: Color(0xFFF7F4EC),
    primaryContainer: Color(0xFFE9E3D3),
    onPrimaryContainer: Color(0xFF15140F),
    secondary: Color(0xFF2747C4),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFE4E8FA),
    onSecondaryContainer: Color(0xFF0F2170),
    tertiary: Color(0xFF8A6A00),
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFFFF1C2),
    onTertiaryContainer: Color(0xFF4A3800),
    error: Color(0xFFC0392B),
    onError: Colors.white,
    surface: Color(0xFFF4F1E9),
    onSurface: Color(0xFF15140F),
    onSurfaceVariant: Color(0xFF625E53),
    surfaceContainerLowest: Color(0xFFFFFDF8),
    surfaceContainerLow: Color(0xFFFAF7F0),
    surfaceContainer: Color(0xFFEFEBE1),
    surfaceContainerHigh: Color(0xFFE8E3D6),
    surfaceContainerHighest: Color(0xFFDFD9CA),
    outline: Color(0xFF8E897C),
    outlineVariant: Color(0xFFDAD4C5),
  );

  static const _dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFF3EFE4),
    onPrimary: Color(0xFF15140F),
    primaryContainer: Color(0xFF2C2A24),
    onPrimaryContainer: Color(0xFFF3EFE4),
    secondary: Color(0xFF9DB0FF),
    onSecondary: Color(0xFF0B1A5C),
    secondaryContainer: Color(0xFF243063),
    onSecondaryContainer: Color(0xFFDDE3FF),
    tertiary: Color(0xFFFFD23F),
    onTertiary: Color(0xFF15140F),
    tertiaryContainer: Color(0xFF3B3218),
    onTertiaryContainer: Color(0xFFFFE9A3),
    error: Color(0xFFFF7A6B),
    onError: Color(0xFF2B0000),
    surface: Color(0xFF12110E),
    onSurface: Color(0xFFF3EFE4),
    onSurfaceVariant: Color(0xFFA9A497),
    surfaceContainerLowest: Color(0xFF1B1A16),
    surfaceContainerLow: Color(0xFF1B1A16),
    surfaceContainer: Color(0xFF211F1A),
    surfaceContainerHigh: Color(0xFF292720),
    surfaceContainerHighest: Color(0xFF333028),
    outline: Color(0xFF77736A),
    outlineVariant: Color(0xFF34312A),
  );

  static ThemeData light([String lang = 'en']) => _build(_light, lang);
  static ThemeData dark([String lang = 'en']) => _build(_dark, lang);

  /// Small spaced capitals above a section ("TODAY", "YOUR DECKS"): the
  /// editorial kicker that names a block without a heavy heading.
  static TextStyle kicker(BuildContext context) {
    final t = Theme.of(context);
    return t.textTheme.labelSmall!.copyWith(
      color: t.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
      fontSize: 11.5,
    );
  }

  /// Han characters look different in Japanese, Chinese and Korean, so the
  /// app language decides which CJK fonts come first. Names that aren't
  /// installed are skipped; the system fills in the rest.
  static List<String> fontFallback(String lang) {
    const ko = ['Apple SD Gothic Neo', 'Noto Sans KR', 'Malgun Gothic'];
    const ja = ['Hiragino Sans', 'Noto Sans JP', 'Yu Gothic'];
    const zh = ['PingFang SC', 'Noto Sans SC', 'Microsoft YaHei'];
    const emoji = ['Apple Color Emoji', 'Noto Color Emoji', 'Segoe UI Emoji'];
    return switch (lang.split('-').first) {
      'ja' => [...ja, ...ko, ...zh, ...emoji],
      'zh' => [...zh, ...ko, ...ja, ...emoji],
      _ => [...ko, ...ja, ...zh, ...emoji],
    };
  }

  static ThemeData _build(ColorScheme s, String lang) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final base = ThemeData(
      colorScheme: s,
      useMaterial3: true,
      scaffoldBackgroundColor: s.surface,
      fontFamilyFallback: fontFallback(lang),
      splashFactory: InkSparkle.splashFactory,
    );
    final text = base.textTheme.apply(bodyColor: s.onSurface, displayColor: s.onSurface);
    return base.copyWith(
      textTheme: text.copyWith(
        displaySmall: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.05),
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8, height: 1.1),
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5, height: 1.15),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.1),
        bodyLarge: text.bodyLarge?.copyWith(height: 1.4),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.4),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: 0),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        foregroundColor: s.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
      ),
      cardTheme: CardThemeData(
        color: s.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: BorderSide(color: s.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: shape,
          textStyle: text.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          shape: shape,
          foregroundColor: s.onSurface,
          side: BorderSide(color: s.outline.withValues(alpha: .55), width: 1.2),
          textStyle: text.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: shape,
          foregroundColor: s.onSurface,
          minimumSize: const Size(48, 44),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: const CircleBorder(), minimumSize: const Size(44, 44))),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: s.outlineVariant, width: 1.2),
        backgroundColor: s.surfaceContainerLowest,
        selectedColor: s.primary,
        secondarySelectedColor: s.primary,
        labelStyle: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: s.onPrimary, fontWeight: FontWeight.w600),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: s.primary,
        linearTrackColor: s.surfaceContainerHighest,
        linearMinHeight: 4,
        circularTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: s.onSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: s.surface, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLarge))),
      ),
      dividerTheme: DividerThemeData(color: s.outlineVariant, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
        iconColor: s.onSurface,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall?.copyWith(color: s.onSurfaceVariant),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: s.onSurface, borderRadius: BorderRadius.circular(8)),
        textStyle: text.bodySmall?.copyWith(color: s.surface),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? s.onPrimary : null),
        trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? s.primary : null),
      ),
    );
  }
}
