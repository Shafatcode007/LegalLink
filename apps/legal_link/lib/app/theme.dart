import 'package:flutter/material.dart';
import 'package:legal_link/shared/tokens/app_colors.dart';

abstract final class AppTheme {
  static ThemeData light(String language) {
    final isBangla = language == 'bn';
    final colorScheme = _colorScheme();
    final textTheme = _textTheme(isBangla);
    return ThemeData(
      fontFamily: isBangla ? 'NotoSansBengali' : null,
      fontFamilyFallback: const ['NotoSansBengali'],
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.parchment,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.parchment,
        foregroundColor: AppColors.oxford,
        elevation: 0,
        titleTextStyle: textTheme.headlineSmall,
      ),
      inputDecorationTheme: _inputTheme(colorScheme),
      elevatedButtonTheme: _buttonTheme(textTheme),
    );
  }

  static ColorScheme _colorScheme() =>
      ColorScheme.fromSeed(
        seedColor: AppColors.brass,
        brightness: Brightness.light,
        surface: AppColors.parchment,
      ).copyWith(
        primary: AppColors.brass,
        secondary: AppColors.oxford,
        onPrimary: AppColors.white,
        onSecondary: AppColors.white,
        onSurface: AppColors.oxford,
      );

  static TextStyle _heading(
    bool isBangla, {
    required double fontSize,
    required FontWeight fontWeight,
    required double height,
  }) => isBangla
      ? TextStyle(
          fontFamily: 'NotoSansBengali',
          fontSize: fontSize < 16 ? 16 : fontSize,
          fontWeight: fontWeight,
          height: 1.6,
          color: AppColors.oxford,
        )
      : TextStyle(
          fontFamily: 'serif',
          fontFamilyFallback: const ['NotoSansBengali'],
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: height,
          color: AppColors.oxford,
        );

  static TextStyle _body(
    bool isBangla, {
    required double fontSize,
    required FontWeight fontWeight,
    required double height,
    Color color = AppColors.oxford,
    double? letterSpacing,
  }) => isBangla
      ? TextStyle(
          fontFamily: 'NotoSansBengali',
          fontSize: fontSize < 16 ? 16 : fontSize,
          fontWeight: fontWeight,
          height: 1.6,
          color: color,
        )
      : TextStyle(
          fontFamilyFallback: const ['NotoSansBengali'],
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: height,
          color: color,
          letterSpacing: letterSpacing,
        );

  static TextTheme _textTheme(bool isBangla) {
    TextStyle h(double size, double height) => _heading(
      isBangla,
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: height,
    );
    TextStyle b(
      double size,
      FontWeight w,
      double height, {
      Color color = AppColors.oxford,
      double? spacing,
    }) => _body(
      isBangla,
      fontSize: size,
      fontWeight: w,
      height: height,
      color: color,
      letterSpacing: spacing,
    );
    return TextTheme(
      headlineLarge: h(32, 1.2),
      headlineMedium: h(24, 1.25),
      headlineSmall: h(20, 1.25),
      titleLarge: b(18, FontWeight.w700, 1.35),
      titleMedium: b(16, FontWeight.w600, 1.35),
      titleSmall: b(16, FontWeight.w600, 1.35),
      bodyLarge: b(16, FontWeight.w400, 1.6),
      bodyMedium: b(16, FontWeight.w400, 1.6),
      bodySmall: b(
        isBangla ? 16 : 13,
        FontWeight.w400,
        isBangla ? 1.6 : 1.45,
        color: AppColors.oxfordMuted,
      ),
      labelLarge: b(15, FontWeight.w600, 1.2, spacing: isBangla ? null : 0.2),
    );
  }

  static InputDecorationTheme _inputTheme(ColorScheme colorScheme) {
    const normalBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: AppColors.stone),
    );
    return InputDecorationTheme(
      filled: true,
      fillColor: AppColors.white,
      border: normalBorder,
      enabledBorder: normalBorder,
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: AppColors.brass, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: colorScheme.error, width: 2),
      ),
    );
  }

  static ElevatedButtonThemeData _buttonTheme(TextTheme textTheme) =>
      ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 52),
          backgroundColor: AppColors.brass,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.parchmentSunken,
          disabledForegroundColor: AppColors.oxfordMuted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: textTheme.labelLarge,
        ),
      );
}
