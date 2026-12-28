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
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Color(bg),
    appBarTheme: AppBarTheme(
      backgroundColor: Color(bg),
      foregroundColor: Color(text),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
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
        side: BorderSide(color: Color(line)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        foregroundColor: Color(text),
        backgroundColor: Color(card),
        side: BorderSide(color: Color(line)),
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color(card),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// Keys are stored in the settings, so the old ones stay.
final themes = <String, ThemeData>{
  'forest': _theme(
    Brightness.light,
    bg: 0xFFF2F4F0,
    card: 0xFFFFFFFF,
    text: 0xFF171B18,
    muted: 0xFF4F5851,
    line: 0xFFD3D8D1,
    primary: 0xFF1E5B3A,
    onPrimary: 0xFFFFFFFF,
    accent: 0xFFA9551F,
    onAccent: 0xFFFFFFFF,
    soft: 0xFFE4EFE6,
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
