import 'package:flutter/material.dart';

/// Monochrome on true black; red is the only color and marks what is live.
abstract final class Palette {
  static const ground = Color(0xFF000000);
  static const surface = Color(0xFF141414);
  static const raised = Color(0xFF1F1F1F);
  static const nav = Color(0xFF000000);
  static const line = Color(0xFF262626);
  static const text = Color(0xFFF5F5F5);
  static const textSoft = Color(0xFFCFCFCF);
  static const muted = Color(0xFF8C8C8C);
  static const dim = Color(0xFF5C5C5C);
  static const accent = Color(0xFFFF4433);
  static const onAccent = Color(0xFF000000);
  static const onAccentSoft = Color(0xFF3D0A05);
  static const accentSoft = Color(0xFF2A0E0B);
  static const accentLine = Color(0xFF5E1B14);
  // Warnings are amber so they never read as the red "on" state.
  static const heat = Color(0xFFFFB020);
  static const heatSoft = Color(0xFF1F1606);
  static const heatTile = Color(0xFF2A1E08);
  static const heatLine = Color(0xFF5A420F);
  static const heatText = Color(0xFFFFD27A);
}

abstract final class Fonts {
  static const body = 'IBMPlexSansThai';
  static const mono = 'IBMPlexMono';

  /// Dot-matrix, Latin digits only: numbers and short Latin labels.
  static const dot = 'Doto';
}

abstract final class AppText {
  static const display = TextStyle(fontFamily: Fonts.body, fontWeight: FontWeight.w600, color: Palette.text);
  static const heading = TextStyle(fontFamily: Fonts.body, fontWeight: FontWeight.w600, color: Palette.text);
  static const mono = TextStyle(fontFamily: Fonts.mono, color: Palette.textSoft);
  static const dot = TextStyle(
    fontFamily: Fonts.dot,
    color: Palette.text,
    fontVariations: [FontVariation('wght', 900), FontVariation('ROND', 100)],
  );

  /// Small spaced caption above a section, like a label on hardware.
  static const label = TextStyle(
    fontFamily: Fonts.mono,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.6,
    color: Palette.muted,
  );
}

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Palette.accent,
    onPrimary: Palette.onAccent,
    primaryContainer: Palette.accentSoft,
    onPrimaryContainer: Palette.accent,
    secondary: Palette.textSoft,
    onSecondary: Palette.ground,
    secondaryContainer: Palette.raised,
    onSecondaryContainer: Palette.text,
    tertiary: Palette.heat,
    onTertiary: Palette.ground,
    tertiaryContainer: Palette.heatSoft,
    onTertiaryContainer: Palette.heatText,
    error: Palette.heat,
    onError: Palette.ground,
    errorContainer: Palette.heatSoft,
    onErrorContainer: Palette.heatText,
    surface: Palette.ground,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.muted,
    surfaceContainerLowest: Palette.ground,
    surfaceContainerLow: Palette.nav,
    surfaceContainer: Palette.surface,
    surfaceContainerHigh: Palette.raised,
    surfaceContainerHighest: Palette.line,
    outline: Palette.muted,
    outlineVariant: Palette.line,
    inverseSurface: Palette.text,
    onInverseSurface: Palette.ground,
    inversePrimary: Palette.onAccent,
  );

  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: Fonts.body);
  const shape = StadiumBorder();

  return base.copyWith(
    scaffoldBackgroundColor: Palette.ground,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.ground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    textTheme: base.textTheme.apply(bodyColor: Palette.text, displayColor: Palette.text),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Palette.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
    ),
    dividerTheme: const DividerThemeData(color: Palette.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        backgroundColor: Palette.text,
        foregroundColor: Palette.ground,
        disabledBackgroundColor: Palette.raised,
        disabledForegroundColor: Palette.muted,
        textStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 16, fontWeight: FontWeight.w600),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: Palette.text,
        side: const BorderSide(color: Palette.line),
        textStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 15, fontWeight: FontWeight.w500),
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        foregroundColor: Palette.text,
        textStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Palette.line;
        return states.contains(WidgetState.selected) ? Palette.text : Palette.dim;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Palette.raised;
        return states.contains(WidgetState.selected) ? Palette.accent : Palette.raised;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.raised,
      contentTextStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 14, color: Palette.text),
      actionTextColor: Palette.accent,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: Palette.nav,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(size: 24, color: states.contains(WidgetState.selected) ? Palette.text : Palette.dim),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: Fonts.body,
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: states.contains(WidgetState.selected) ? Palette.text : Palette.dim,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Palette.dim,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Palette.raised),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Palette.accent,
      linearTrackColor: Colors.transparent,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      iconColor: Palette.muted,
      collapsedIconColor: Palette.muted,
      textColor: Palette.text,
      collapsedTextColor: Palette.text,
    ),
  );
}
