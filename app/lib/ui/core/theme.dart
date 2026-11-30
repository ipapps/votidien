import 'package:flutter/material.dart';

/// The colours of the flag, then the two tints of the moodboard.
const baroBlue = Color(0xFF002395);
const baroRed = Color(0xFFED2939);
const baroWhite = Color(0xFFFFFFFF);
const baroMuted = Color(0xFF4A5680);
const baroLine = Color(0xFFDCE2F0);
const baroOff = Color(0xFFE6EAF4);

/// The second blue of the duel bar: the two sides differ by their share, never
/// by a colour that could belong to a party.
const baroBlueLight = Color(0xFF8C9BD3);

/// A press darkens a surface a little, instead of the grey splash of Flutter.
const _press = Color(0x14002395);

/// The widest a page gets, so that a tablet keeps one readable column.
const pageMaxWidth = 560.0;

/// Anton, for the titles and the figures.
TextStyle displayStyle(double size, {Color? color, double height = 1.15}) {
  return TextStyle(
    fontFamily: 'Anton',
    fontSize: size,
    fontWeight: FontWeight.w400,
    height: height,
    color: color,
  );
}

/// Archivo, for the names and the texts. The file is a variable font, whose
/// weight only follows the axis.
TextStyle bodyStyle(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color? color,
}) {
  return TextStyle(
    fontFamily: 'Archivo',
    fontSize: size,
    fontWeight: weight,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
    color: color,
  );
}

ThemeData buildTheme() {
  final colors = ColorScheme.fromSeed(seedColor: baroBlue).copyWith(
    primary: baroBlue,
    onPrimary: baroWhite,
    secondary: baroRed,
    onSecondary: baroWhite,
    surface: baroWhite,
    onSurface: baroBlue,
    onSurfaceVariant: baroMuted,
    outline: baroLine,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: baroWhite,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: _press,
    hoverColor: _press,
    fontFamily: 'Archivo',
    appBarTheme: const AppBarTheme(
      backgroundColor: baroWhite,
      foregroundColor: baroBlue,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: const DividerThemeData(color: baroLine, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: baroBlue),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? baroBlue : baroOff,
      ),
      thumbColor: const WidgetStatePropertyAll(baroWhite),
      trackOutlineColor: const WidgetStatePropertyAll(baroLine),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: baroWhite,
      surfaceTintColor: baroWhite,
    ),
  );
}
