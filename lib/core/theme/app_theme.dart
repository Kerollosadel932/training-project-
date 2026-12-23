import 'package:flutter/material.dart';

import '../constants/app_dimens.dart';
import 'app_colors.dart';

class AppThemeFlags extends ThemeExtension<AppThemeFlags> {
  const AppThemeFlags({required this.highContrast});

  final bool highContrast;

  @override
  AppThemeFlags copyWith({bool? highContrast}) =>
      AppThemeFlags(highContrast: highContrast ?? this.highContrast);

  @override
  AppThemeFlags lerp(ThemeExtension<AppThemeFlags>? other, double t) {
    if (other is! AppThemeFlags) return this;
    return AppThemeFlags(
      highContrast: t < 0.5 ? highContrast : other.highContrast,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static const String fontFamily = 'Poppins';

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);
  static final ThemeData highContrast =
      _build(Brightness.light, highContrast: true);
  static final ThemeData highContrastDark =
      _build(Brightness.dark, highContrast: true);

  static ThemeData _build(Brightness brightness, {bool highContrast = false}) {
    final bool isLight = brightness == Brightness.light;

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: isLight
          ? (highContrast ? AppColors.highContrastBlue : AppColors.blue)
          : (highContrast
              ? AppColors.darkHighContrastBlue
              : AppColors.lightBlue),
      onPrimary: isLight
          ? AppColors.white
          : (highContrast ? AppColors.black : AppColors.darkSurface),
      primaryContainer: isLight
          ? (highContrast ? AppColors.highContrastBlue : AppColors.blue)
          : (highContrast
              ? AppColors.highContrastBlue
              : AppColors.darkPrimaryContainer),
      onPrimaryContainer: AppColors.white,
      secondary: AppColors.yellow,
      onSecondary: isLight
          ? (highContrast ? AppColors.black : AppColors.blue)
          : AppColors.black,
      error: isLight
          ? (highContrast ? AppColors.red : AppColors.error)
          : AppColors.darkRed,
      onError: isLight ? AppColors.white : AppColors.black,
      surface: isLight
          ? AppColors.white
          : (highContrast ? AppColors.black : AppColors.darkSurface),
      surfaceContainer: isLight
          ? (highContrast ? AppColors.white : AppColors.offWhite)
          : (highContrast
              ? AppColors.darkHighContrastCard
              : AppColors.darkCard),
      surfaceContainerHigh: isLight
          ? AppColors.white
          : (highContrast
              ? AppColors.darkHighContrastCard
              : AppColors.darkCard),
      surfaceContainerHighest: isLight
          ? (highContrast ? AppColors.white : AppColors.offWhite)
          : (highContrast ? const Color(0xFF1E1E1E) : AppColors.darkElevated),
      onSurface: isLight
          ? (highContrast ? AppColors.black : AppColors.navy)
          : AppColors.white,
      onSurfaceVariant: isLight
          ? (highContrast ? AppColors.black : AppColors.muted)
          : (highContrast ? AppColors.white : AppColors.darkMuted),
      outline: isLight
          ? (highContrast ? AppColors.black : AppColors.lightOutline)
          : (highContrast ? AppColors.white : AppColors.lightBlue),
      outlineVariant: isLight
          ? (highContrast ? AppColors.black : AppColors.borderGray)
          : (highContrast ? AppColors.white : AppColors.darkBorder),
    );

    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
    );

    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimens.radius),
      borderSide: BorderSide(color: scheme.primary, width: 1.5),
    );

    final Color focusRingColor =
        highContrast ? scheme.onSurface : scheme.primary;

    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[
        AppThemeFlags(highContrast: highContrast),
      ],
      focusColor: focusRingColor.withValues(alpha: 0.16),
      textTheme: base.textTheme.copyWith(
        displaySmall: base.textTheme.displaySmall?.copyWith(
          fontSize: 36,
          fontWeight: FontWeight.w700,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14),
        bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        centerTitle: true,
        titleTextStyle: base.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: scheme.onPrimaryContainer,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: border,
        border: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.secondary,
          foregroundColor: scheme.onSecondary,
          minimumSize: const Size.fromHeight(AppDimens.buttonHeight),
          textStyle: base.textTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radius),
          ),
        ).copyWith(
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: focusRingColor, width: 3);
            }
            return null;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: focusRingColor, width: 3);
            }
            return BorderSide(
              color: scheme.outline,
              width: highContrast ? 2 : 1.5,
            );
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: focusRingColor, width: 2.5);
            }
            return null;
          }),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: focusRingColor, width: 3);
            }
            return null;
          }),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.primaryContainer,
        contentTextStyle: TextStyle(
          color: scheme.onPrimaryContainer,
          fontFamily: fontFamily,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radius),
        ),
      ),
    );
  }
}
