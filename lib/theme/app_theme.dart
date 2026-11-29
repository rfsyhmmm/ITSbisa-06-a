import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:itsbisa/theme/app_colors.dart';

class AppTheme {
  AppTheme._();

  // Font Figma: Inter untuk teks isi, Manrope untuk judul.
  static TextStyle? _inter(TextStyle? s) =>
      s == null ? null : GoogleFonts.inter(textStyle: s);
  static TextStyle? _manrope(TextStyle? s) =>
      s == null ? null : GoogleFonts.manrope(textStyle: s);

  static ThemeData get light {
    // Semua halaman otomatis ikut, jadi jangan menulis fontFamily di halaman.
    final m = ThemeData(useMaterial3: true).textTheme;
    final textTheme = TextTheme(
      displayLarge: _manrope(m.displayLarge),
      displayMedium: _manrope(m.displayMedium),
      displaySmall: _manrope(m.displaySmall),
      headlineLarge: _manrope(m.headlineLarge),
      headlineMedium: _manrope(m.headlineMedium),
      headlineSmall: _manrope(m.headlineSmall),
      titleLarge: _manrope(m.titleLarge),
      titleMedium: _inter(m.titleMedium),
      titleSmall: _inter(m.titleSmall),
      bodyLarge: _inter(m.bodyLarge),
      bodyMedium: _inter(m.bodyMedium),
      bodySmall: _inter(m.bodySmall),
      labelLarge: _inter(m.labelLarge),
      labelMedium: _inter(m.labelMedium),
      labelSmall: _inter(m.labelSmall),
    );

    final base = ThemeData(
      useMaterial3: true,
      textTheme: textTheme,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.navy,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return base.copyWith(
      // Gaya AppBar sama untuk semua halaman (Figma Canonical UI):
      // latar putih, judul navy tebal rata kiri, ikon kembali navy.
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.navy,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.manrope(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: const TextStyle(color: AppColors.textSecondary),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primaryLight,
        labelTextStyle: WidgetStateProperty.resolveWith(
              (states) => GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.textSecondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
              (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}