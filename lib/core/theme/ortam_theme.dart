import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

abstract final class OrtamTheme {
  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: OrtamColors.background,
      colorScheme: const ColorScheme.dark(
        primary: OrtamColors.whiteAction,
        onPrimary: Colors.black,
        secondary: OrtamColors.brand,
        surface: OrtamColors.surface,
        error: OrtamColors.danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: OrtamColors.textPrimary,
        displayColor: OrtamColors.textPrimary,
      ),
      dividerColor: OrtamColors.borderSoft,
      iconTheme: const IconThemeData(color: OrtamColors.textPrimary),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(OrtamColors.textPrimary),
        ),
      ),
      cardTheme: const CardThemeData(
        color: OrtamColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(22)),
          side: BorderSide(color: OrtamColors.border),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: OrtamColors.surfaceRaised,
        contentTextStyle: TextStyle(color: OrtamColors.textPrimary),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: OrtamColors.surface,
        hintStyle: TextStyle(color: OrtamColors.textMuted),
        labelStyle: TextStyle(color: OrtamColors.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: OrtamColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: OrtamColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: OrtamColors.brand),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: OrtamColors.danger),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: OrtamColors.surface,
        indicatorColor: Colors.transparent,
      ),
    );
  }
}
