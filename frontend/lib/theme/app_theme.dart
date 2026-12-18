import 'package:flutter/material.dart';

enum AppAccentPreset {
  sapphireTeal,
  emeraldCyan,
  cobaltAmber;

  String get label {
    switch (this) {
      case AppAccentPreset.sapphireTeal:
        return 'Sapphire & Teal';
      case AppAccentPreset.emeraldCyan:
        return 'Emerald & Cyan';
      case AppAccentPreset.cobaltAmber:
        return 'Cobalt & Amber';
    }
  }

  String get storageKey => name;

  static AppAccentPreset fromStorage(String? raw) {
    for (final preset in AppAccentPreset.values) {
      if (preset.name == raw) return preset;
    }
    return AppAccentPreset.sapphireTeal;
  }

  Color get darkPrimary {
    switch (this) {
      case AppAccentPreset.sapphireTeal:
        return const Color(0xFF3B82F6);
      case AppAccentPreset.emeraldCyan:
        return const Color(0xFF10B981);
      case AppAccentPreset.cobaltAmber:
        return const Color(0xFF6366F1);
    }
  }

  Color get darkSecondary {
    switch (this) {
      case AppAccentPreset.sapphireTeal:
        return const Color(0xFF14B8A6);
      case AppAccentPreset.emeraldCyan:
        return const Color(0xFF06B6D4);
      case AppAccentPreset.cobaltAmber:
        return const Color(0xFFF59E0B);
    }
  }

  Color get lightPrimary {
    switch (this) {
      case AppAccentPreset.sapphireTeal:
        return const Color(0xFF1D4ED8);
      case AppAccentPreset.emeraldCyan:
        return const Color(0xFF059669);
      case AppAccentPreset.cobaltAmber:
        return const Color(0xFF4338CA);
    }
  }

  Color get lightSecondary {
    switch (this) {
      case AppAccentPreset.sapphireTeal:
        return const Color(0xFF0D9488);
      case AppAccentPreset.emeraldCyan:
        return const Color(0xFF0891B2);
      case AppAccentPreset.cobaltAmber:
        return const Color(0xFFD97706);
    }
  }
}

@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  const AppColorTokens({
    required this.canvas,
    required this.sidebar,
    required this.card,
    required this.cardElevated,
    required this.inputFill,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final Color canvas;
  final Color sidebar;
  final Color card;
  final Color cardElevated;
  final Color inputFill;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentPrimary;
  final Color accentSecondary;
  final Color success;
  final Color warning;
  final Color danger;

  Color scoreColor(num score) {
    if (score >= 80) return success;
    if (score >= 60) return warning;
    return danger;
  }

  static AppColorTokens of(BuildContext context) {
    return Theme.of(context).extension<AppColorTokens>() ?? _fallbackDark;
  }

  static const AppColorTokens _fallbackDark = AppColorTokens(
    canvas: Color(0xFF0A0F1E),
    sidebar: Color(0xFF0D1426),
    card: Color(0xFF111A2E),
    cardElevated: Color(0xFF16223B),
    inputFill: Color(0xFF0C1425),
    border: Color(0xFF1E2D4A),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    accentPrimary: Color(0xFF3B82F6),
    accentSecondary: Color(0xFF14B8A6),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFF43F5E),
  );

  @override
  AppColorTokens copyWith({
    Color? canvas,
    Color? sidebar,
    Color? card,
    Color? cardElevated,
    Color? inputFill,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accentPrimary,
    Color? accentSecondary,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return AppColorTokens(
      canvas: canvas ?? this.canvas,
      sidebar: sidebar ?? this.sidebar,
      card: card ?? this.card,
      cardElevated: cardElevated ?? this.cardElevated,
      inputFill: inputFill ?? this.inputFill,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class AppTheme {
  static ThemeData buildDark(AppAccentPreset preset) {
    final primary = preset.darkPrimary;
    final secondary = preset.darkSecondary;
    final tokens = AppColorTokens(
      canvas: const Color(0xFF0A0F1E),
      sidebar: const Color(0xFF0D1426),
      card: const Color(0xFF111A2E),
      cardElevated: const Color(0xFF16223B),
      inputFill: const Color(0xFF0C1425),
      border: const Color(0xFF1E2D4A),
      textPrimary: const Color(0xFFF1F5F9),
      textSecondary: const Color(0xFF94A3B8),
      accentPrimary: primary,
      accentSecondary: secondary,
      success: const Color(0xFF10B981),
      warning: const Color(0xFFF59E0B),
      danger: const Color(0xFFF43F5E),
    );

    final colorScheme = ColorScheme.dark(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primary.withValues(alpha: 0.2),
      onPrimaryContainer: const Color(0xFFDBEAFE),
      secondary: secondary,
      onSecondary: const Color(0xFF042F2E),
      secondaryContainer: secondary.withValues(alpha: 0.2),
      onSecondaryContainer: const Color(0xFFCCFBF1),
      surface: tokens.card,
      onSurface: tokens.textPrimary,
      surfaceContainerHighest: tokens.cardElevated,
      outline: tokens.border,
      error: tokens.danger,
      onError: Colors.white,
      errorContainer: tokens.danger.withValues(alpha: 0.16),
      onErrorContainer: const Color(0xFFFFE4E6),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.sidebar,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: tokens.border)),
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.sidebar,
        indicatorColor: primary.withValues(alpha: 0.22),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.textPrimary : tokens.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primary : tokens.textSecondary,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: tokens.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.cardElevated,
        contentTextStyle: TextStyle(color: tokens.textPrimary),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: ThemeData.dark().textTheme.apply(
        bodyColor: tokens.textPrimary,
        displayColor: tokens.textPrimary,
      ),
    );
  }

  static ThemeData buildLight(AppAccentPreset preset) {
    final primary = preset.lightPrimary;
    final secondary = preset.lightSecondary;
    final tokens = AppColorTokens(
      canvas: const Color(0xFFF4F7FB),
      sidebar: const Color(0xFFFFFFFF),
      card: const Color(0xFFFFFFFF),
      cardElevated: const Color(0xFFF8FAFC),
      inputFill: const Color(0xFFF8FAFC),
      border: const Color(0xFFE2E8F0),
      textPrimary: const Color(0xFF0F172A),
      textSecondary: const Color(0xFF475569),
      accentPrimary: primary,
      accentSecondary: secondary,
      success: const Color(0xFF059669),
      warning: const Color(0xFFD97706),
      danger: const Color(0xFFE11D48),
    );

    final colorScheme = ColorScheme.light(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primary.withValues(alpha: 0.12),
      onPrimaryContainer: primary,
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: secondary.withValues(alpha: 0.12),
      onSecondaryContainer: secondary,
      surface: tokens.card,
      onSurface: tokens.textPrimary,
      surfaceContainerHighest: tokens.cardElevated,
      outline: tokens.border,
      error: tokens.danger,
      onError: Colors.white,
      errorContainer: tokens.danger.withValues(alpha: 0.12),
      onErrorContainer: const Color(0xFF9F1239),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvas,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.sidebar,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: tokens.border)),
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.sidebar,
        indicatorColor: primary.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.textPrimary : tokens.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primary : tokens.textSecondary,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: tokens.border),
        ),
      ),
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: tokens.textPrimary,
        displayColor: tokens.textPrimary,
      ),
    );
  }
}
