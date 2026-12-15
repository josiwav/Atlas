import 'package:flutter/material.dart';

ThemeData atlasTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final canvas = Color(dark ? 0xff111820 : 0xfff7f8fa);
  final panel = Color(dark ? 0xff1b2632 : 0xffffffff);
  final primary = Color(dark ? 0xffb3d8ff : 0xff243b53);
  final foreground = Color(dark ? 0xfff7f8fa : 0xff202a35);
  final secondary = Color(dark ? 0xffabb9c8 : 0xff526477);
  final scheme =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        surface: panel,
        onSurface: foreground,
        onSurfaceVariant: secondary,
        primary: primary,
        onPrimary: Color(dark ? 0xff111820 : 0xffffffff),
        primaryContainer: Color(dark ? 0xff2d4358 : 0xffe8eef4),
        onPrimaryContainer: foreground,
        error: Color(dark ? 0xffffa3a3 : 0xffa52f37),
        outline: Color(dark ? 0xff8191a3 : 0xff66798a),
        outlineVariant: Color(dark ? 0xff374553 : 0xffdce3ea),
      );
  final base = ThemeData(colorScheme: scheme, scaffoldBackgroundColor: canvas);
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: foreground,
    ),
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontSize: 30,
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontSize: 19,
        height: 1.36,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
    ),
    cardTheme: CardThemeData(
      color: panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
