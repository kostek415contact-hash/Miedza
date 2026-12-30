import 'package:material_ui/material_ui.dart';

/// The colours of one theme, named as in the mockups.
ThemeData _theme(
  Brightness brightness, {
  required int bg,
  required int card,
  required int text,
  required int muted,
  required int line,
  required int primary,
  required int onPrimary,
  required int accent,
  required int onAccent,
  required int soft,
  required int warn,
}) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Color(primary),
        brightness: brightness,
      ).copyWith(
        primary: Color(primary),
        onPrimary: Color(onPrimary),
        secondaryContainer: Color(soft),
        onSecondaryContainer: Color(text),
        tertiary: Color(accent),
        onTertiary: Color(onAccent),
        tertiaryContainer: Color(warn),
        onTertiaryContainer: Color(text),
        surface: Color(bg),
        onSurface: Color(text),
        onSurfaceVariant: Color(muted),
        surfaceContainerLowest: Color(card),
        surfaceContainerLow: Color(card),
        surfaceContainer: Color(card),
        outlineVariant: Color(line),
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final edge = BorderSide(color: Color(line), width: 2);
  const action = TextStyle(
    fontFamily: 'Barlow',
    fontSize: 18,
    fontWeight: FontWeight.w800,
  );
  OutlineInputBorder field(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: side,
  );
  // a picked chip is filled with the colour of the text
  final picked = WidgetStateColor.resolveWith(
    (s) => Color(s.contains(WidgetState.selected) ? bg : text),
  );
  return ThemeData(
    fontFamily: 'Barlow',
    colorScheme: scheme,
    scaffoldBackgroundColor: Color(bg),
    appBarTheme: AppBarTheme(
      backgroundColor: Color(bg),
      foregroundColor: Color(text),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Barlow',
        color: Color(text),
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: Color(card),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: edge,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: action,
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: action,
        foregroundColor: Color(text),
        backgroundColor: Color(card),
        side: edge,
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color(card),
      border: field(edge),
      enabledBorder: field(edge),
      focusedBorder: field(BorderSide(color: Color(primary), width: 3)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: edge,
      color: WidgetStateProperty.resolveWith(
        (s) => Color(s.contains(WidgetState.selected) ? text : card),
      ),
      checkmarkColor: Color(bg),
      labelStyle: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: picked,
      ),
    ),
  );
}

/// Keys are stored in the settings, so the old ones stay.
final themes = <String, ThemeData>{
  'forest': _theme(
    Brightness.light,
    bg: 0xFFFBF8F1,
    card: 0xFFFFFFFF,
    text: 0xFF17150F,
    muted: 0xFF4C473A,
    line: 0xFF17150F,
    primary: 0xFF1F5C38,
    onPrimary: 0xFFFFFFFF,
    accent: 0xFFB23F17,
    onAccent: 0xFFFFFFFF,
    soft: 0xFFF1EDE1,
    warn: 0xFFFBEBDD,
  ),
  'night': _theme(
    Brightness.dark,
    bg: 0xFF101311,
    card: 0xFF1B201D,
    text: 0xFFF1F3F1,
    muted: 0xFFB7C0B9,
    line: 0xFF3D4740,
    primary: 0xFF8FD3A8,
    onPrimary: 0xFF0B2416,
    accent: 0xFFF0A26B,
    onAccent: 0xFF2A1204,
    soft: 0xFF22332A,
    warn: 0xFF3A281B,
  ),
  'sun': _theme(
    Brightness.light,
    bg: 0xFFFFFFFF,
    card: 0xFFFFFFFF,
    text: 0xFF000000,
    muted: 0xFF1F1F1F,
    line: 0xFF000000,
    primary: 0xFF004D25,
    onPrimary: 0xFFFFFFFF,
    accent: 0xFF8A3B00,
    onAccent: 0xFFFFFFFF,
    soft: 0xFFE3F5E8,
    warn: 0xFFFFEBD6,
  ),
  'oled': _theme(
    Brightness.dark,
    bg: 0xFF000000,
    card: 0xFF0E100F,
    text: 0xFFFFFFFF,
    muted: 0xFFB4BCB6,
    line: 0xFF313833,
    primary: 0xFF4ADE80,
    onPrimary: 0xFF04210F,
    accent: 0xFFFFB077,
    onAccent: 0xFF2A1204,
    soft: 0xFF10271A,
    warn: 0xFF2A1B10,
  ),
  'copper': _theme(
    Brightness.dark,
    bg: 0xFF17120F,
    card: 0xFF251D18,
    text: 0xFFF6EDE6,
    muted: 0xFFCBBAAE,
    line: 0xFF57443A,
    primary: 0xFFE8935A,
    onPrimary: 0xFF231005,
    accent: 0xFF9FD6AE,
    onAccent: 0xFF0C2616,
    soft: 0xFF3A2A20,
    warn: 0xFF3D2C16,
  ),
};
