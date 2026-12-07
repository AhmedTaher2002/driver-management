import 'package:flutter/material.dart';

/// The El Sharaawy house style: navy ink on a pale blue page, white cards,
/// navy buttons. Same tokens as the staging site and the Angular preview.
class BrandColors {
  const BrandColors._();

  static const navy = Color(0xFF1D4E89);
  static const navyDeep = Color(0xFF0E2A56);
  static const page = Color(0xFFEFF4FA);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFD8E3F1);
  static const muted = Color(0xFF5B7089);
  static const navySoft = Color(0xFFDCE8F7);
  static const blueLight = Color(0xFF9CC0EA);
}

class AppTheme {
  static const Color seed = BrandColors.navy;

  /// The Arabic face the whole app is set in.
  static const String fontFamily = 'Cairo';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ColorScheme _scheme(Brightness brightness) {
    if (brightness == Brightness.light) {
      return const ColorScheme(
        brightness: Brightness.light,
        primary: BrandColors.navy,
        onPrimary: Colors.white,
        primaryContainer: BrandColors.navySoft,
        onPrimaryContainer: BrandColors.navyDeep,
        secondary: Color(0xFF2A5F9E),
        onSecondary: Colors.white,
        secondaryContainer: Color(0xFFE3EDF9),
        onSecondaryContainer: BrandColors.navyDeep,
        tertiary: Color(0xFF3A7BC8),
        onTertiary: Colors.white,
        tertiaryContainer: Color(0xFFE8F1FB),
        onTertiaryContainer: BrandColors.navyDeep,
        error: Color(0xFFB3261E),
        onError: Colors.white,
        errorContainer: Color(0xFFFBE4E2),
        onErrorContainer: Color(0xFF7A1A15),
        surface: BrandColors.page,
        onSurface: BrandColors.navyDeep,
        onSurfaceVariant: BrandColors.muted,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: BrandColors.card,
        surfaceContainer: Color(0xFFF6FAFE),
        surfaceContainerHigh: Color(0xFFE7EFF9),
        surfaceContainerHighest: Color(0xFFDEE9F6),
        outline: Color(0xFFAEC3DC),
        outlineVariant: BrandColors.line,
        shadow: Color(0x1A0E2A56),
        scrim: Color(0x800E2A56),
        inverseSurface: BrandColors.navyDeep,
        onInverseSurface: BrandColors.page,
        inversePrimary: BrandColors.blueLight,
      );
    }
    return const ColorScheme(
      brightness: Brightness.dark,
      primary: BrandColors.blueLight,
      onPrimary: Color(0xFF0A1F3D),
      primaryContainer: Color(0xFF16365F),
      onPrimaryContainer: Color(0xFFD6E6FA),
      secondary: Color(0xFF8FB8EA),
      onSecondary: Color(0xFF0A1F3D),
      secondaryContainer: Color(0xFF1B4275),
      onSecondaryContainer: Color(0xFFD6E6FA),
      tertiary: Color(0xFF7FA9DE),
      onTertiary: Color(0xFF0A1F3D),
      tertiaryContainer: Color(0xFF1B4275),
      onTertiaryContainer: Color(0xFFD6E6FA),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      errorContainer: Color(0xFF93000A),
      onErrorContainer: Color(0xFFFFDAD6),
      surface: BrandColors.navyDeep,
      onSurface: Color(0xFFEAF1FA),
      onSurfaceVariant: Color(0xFFB9CBE2),
      surfaceContainerLowest: Color(0xFF0A2145),
      surfaceContainerLow: Color(0xFF12325F),
      surfaceContainer: Color(0xFF14376A),
      surfaceContainerHigh: Color(0xFF1A4279),
      surfaceContainerHighest: Color(0xFF214C88),
      outline: Color(0xFF4A6E9E),
      outlineVariant: Color(0xFF2B4F80),
      shadow: Color(0x66000000),
      scrim: Color(0x99000000),
      inverseSurface: Color(0xFFEAF1FA),
      onInverseSurface: BrandColors.navyDeep,
      inversePrimary: BrandColors.navy,
    );
  }

  static ThemeData _build(Brightness brightness) {
    final scheme = _scheme(brightness);
    final light = brightness == Brightness.light;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
    );

    // Headings carry the identity: deep navy, semibold, tight.
    final text = base.textTheme
        .apply(
          fontFamily: fontFamily,
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        )
        .copyWith(
          headlineSmall: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          titleLarge: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          titleMedium: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          titleSmall: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
          labelLarge: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        );

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: light ? BrandColors.navy : BrandColors.navyDeep,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: light ? BrandColors.card : scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: light ? Colors.white : scheme.surfaceContainerHigh,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.outline),
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: light ? Colors.white : scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BrandColors.navyDeep,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: light ? Colors.white : scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: scheme.surfaceContainerHigh,
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}
