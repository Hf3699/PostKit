import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// 8px spacing grid tokens for PostKit.
abstract final class PkSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;
}

/// Corner radius tokens for PostKit.
abstract final class PkRadius {
  static const double sm = 8;
  static const double card = 14;
  static const double input = 14;
  static const double sheet = 24;
  static const double pill = 999;
}

/// Semantic color tokens exposed via [ThemeExtension].
/// Inspired by calm, neutral dark interfaces (Gemini / ChatGPT).
@immutable
class PostKitColors extends ThemeExtension<PostKitColors> {
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color borderSubtle;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color onAccent;
  final Color accentMuted;
  final Color success;
  final Color warning;
  final Color danger;
  final Color navSurface;

  const PostKitColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.onAccent,
    required this.accentMuted,
    required this.success,
    required this.warning,
    required this.danger,
    required this.navSurface,
  });

  static const dark = PostKitColors(
    background: Color(0xFF131314),
    surface: Color(0xFF1E1F20),
    surfaceRaised: Color(0xFF282A2C),
    borderSubtle: Color(0x14FFFFFF), // 8% white
    borderStrong: Color(0x1FFFFFFF), // 12% white
    textPrimary: Color(0xFFE3E3E3),
    textSecondary: Color(0xFF9AA0A6),
    accent: Color(0xFF6C8EEF),
    onAccent: Color(0xFF0A1429),
    accentMuted: Color(0x246C8EEF),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    navSurface: Color(0xCC1E1F20), // 80% opacity
  );

  @override
  PostKitColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? borderSubtle,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? onAccent,
    Color? accentMuted,
    Color? success,
    Color? warning,
    Color? danger,
    Color? navSurface,
  }) {
    return PostKitColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentMuted: accentMuted ?? this.accentMuted,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      navSurface: navSurface ?? this.navSurface,
    );
  }

  @override
  PostKitColors lerp(ThemeExtension<PostKitColors>? other, double t) {
    if (other is! PostKitColors) return this;
    return PostKitColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentMuted: Color.lerp(accentMuted, other.accentMuted, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
    );
  }
}

/// Convenient accessors for PostKit design tokens on [BuildContext].
extension PostKitThemeX on BuildContext {
  PostKitColors get pkColors =>
      Theme.of(this).extension<PostKitColors>() ?? PostKitColors.dark;
  TextTheme get pkText => Theme.of(this).textTheme;
}

/// Builds the PostKit Material 3 dark theme using Plus Jakarta Sans (headings)
/// and Inter (body/labels).
ThemeData buildPostKitDarkTheme() {
  const c = PostKitColors.dark;

  final baseText = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);
  final headingStyle = GoogleFonts.plusJakartaSans();

  final textTheme = baseText.copyWith(
    // Title
    headlineLarge: headingStyle.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w700,
      height: 1.25,
      letterSpacing: -0.5,
      color: c.textPrimary,
    ),
    // Heading
    headlineMedium: headingStyle.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      height: 1.3,
      letterSpacing: -0.3,
      color: c.textPrimary,
    ),
    headlineSmall: headingStyle.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: -0.2,
      color: c.textPrimary,
    ),
    titleLarge: headingStyle.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: -0.2,
      color: c.textPrimary,
    ),
    titleMedium: baseText.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.4,
      color: c.textPrimary,
    ),
    // Body
    bodyLarge: baseText.bodyLarge?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: c.textPrimary,
    ),
    bodyMedium: baseText.bodyMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: c.textPrimary,
    ),
    // Caption
    bodySmall: baseText.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.4,
      color: c.textSecondary,
    ),
    labelLarge: baseText.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: c.textPrimary,
    ),
    labelMedium: baseText.labelMedium?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: c.textSecondary,
    ),
    labelSmall: baseText.labelSmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      height: 1.25,
      letterSpacing: 0.2,
      color: c.textSecondary,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: c.background,
    extensions: const [PostKitColors.dark],
    textTheme: textTheme,
    colorScheme: ColorScheme.dark(
      primary: c.accent,
      onPrimary: c.onAccent,
      secondary: c.accent,
      onSecondary: c.onAccent,
      surface: c.surface,
      onSurface: c.textPrimary,
      surfaceContainerHighest: c.surfaceRaised,
      onSurfaceVariant: c.textSecondary,
      outline: c.borderSubtle,
      outlineVariant: c.borderStrong,
      error: c.danger,
      onError: c.onAccent,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.headlineMedium,
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PkRadius.card),
        side: BorderSide(color: c.borderSubtle, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: textTheme.bodyMedium?.copyWith(color: c.textSecondary),
      labelStyle: textTheme.bodyMedium?.copyWith(color: c.textSecondary),
      errorStyle: textTheme.bodySmall?.copyWith(color: c.danger),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PkRadius.input),
        borderSide: BorderSide(color: c.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PkRadius.input),
        borderSide: BorderSide(color: c.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PkRadius.input),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PkRadius.input),
        borderSide: BorderSide(color: c.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PkRadius.input),
        borderSide: BorderSide(color: c.danger, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: PkSpacing.md,
        vertical: PkSpacing.md,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        disabledBackgroundColor: c.accent.withValues(alpha: 0.35),
        disabledForegroundColor: c.onAccent.withValues(alpha: 0.6),
        minimumSize: const Size(0, 48),
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(
          horizontal: PkSpacing.lg,
          vertical: PkSpacing.sm,
        ),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.textPrimary,
        backgroundColor: c.surface,
        side: BorderSide(color: c.borderSubtle),
        minimumSize: const Size(0, 48),
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(
          horizontal: PkSpacing.lg,
          vertical: PkSpacing.sm,
        ),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: const Size(44, 44),
        textStyle: textTheme.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.accentMuted,
      side: BorderSide(color: c.borderSubtle),
      labelStyle: textTheme.labelMedium,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(
        horizontal: PkSpacing.sm,
        vertical: PkSpacing.xs,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PkRadius.card),
        side: BorderSide(color: c.borderStrong),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.surfaceRaised,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: c.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PkRadius.card),
        side: BorderSide(color: c.borderSubtle),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: c.borderSubtle,
      thickness: 1,
      space: 1,
    ),
  );
}
