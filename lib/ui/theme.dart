import 'package:material_ui/material_ui.dart';

ThemeData _theme({
  required Brightness brightness,
  required Color background,
  required Color card,
  required Color text,
  required Color line,
  required Color bar,
  required Color onBar,
  required Color accent,
  required Color onAccent,
}) {
  final scheme = ColorScheme.fromSeed(seedColor: bar, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: onAccent,
        surface: background,
        onSurface: text,
        surfaceContainerLow: card,
        outlineVariant: line,
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: bar,
      foregroundColor: onBar,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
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
        foregroundColor: text,
        side: BorderSide(color: line),
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

final themes = <String, ThemeData>{
  'forest': _theme(
    brightness: Brightness.light,
    background: const Color(0xFFEEF3EE),
    card: const Color(0xFFFFFFFF),
    text: const Color(0xFF14241A),
    line: const Color(0xFFC3D2C6),
    bar: const Color(0xFF14402A),
    onBar: const Color(0xFFFFFFFF),
    accent: const Color(0xFFF2B705),
    onAccent: const Color(0xFF17201A),
  ),
  'night': _theme(
    brightness: Brightness.dark,
    background: const Color(0xFF101214),
    card: const Color(0xFF1C2024),
    text: const Color(0xFFF2F3F4),
    line: const Color(0xFF49525B),
    bar: const Color(0xFF1C2024),
    onBar: const Color(0xFFF2F3F4),
    accent: const Color(0xFFFFC53D),
    onAccent: const Color(0xFF17191C),
  ),
  'sun': _theme(
    brightness: Brightness.light,
    background: const Color(0xFFFFFFFF),
    card: const Color(0xFFFFFFFF),
    text: const Color(0xFF000000),
    line: const Color(0xFF000000),
    bar: const Color(0xFF000000),
    onBar: const Color(0xFFFFFFFF),
    accent: const Color(0xFFFFD000),
    onAccent: const Color(0xFF000000),
  ),
  'oled': _theme(
    brightness: Brightness.dark,
    background: const Color(0xFF000000),
    card: const Color(0xFF0F0F12),
    text: const Color(0xFFFFFFFF),
    line: const Color(0xFF3A3A42),
    bar: const Color(0xFF0F0F12),
    onBar: const Color(0xFFFFFFFF),
    accent: const Color(0xFF4ADE80),
    onAccent: const Color(0xFF04210F),
  ),
};
