import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Sanketak palette: calm neutrals, one signal-orange accent, red only for accidents.
class C {
  static const bg = Color(0xFFF6F6F3);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFE8E8E3);
  static const soft = Color(0xFFF0F0EC);
  static const text = Color(0xFF111111);
  static const muted = Color(0xFF74746F);
  static const faint = Color(0xFFA9A9A3);

  static const accent = Color(0xFFFF5A1F);
  static const accentSoft = Color(0xFFFFEEE6);
  static const red = Color(0xFFE5133A);
  static const redDeep = Color(0xFFB80D2D);
  static const redSoft = Color(0xFFFDE9ED);
  static const green = Color(0xFF14A05A);
  static const greenSoft = Color(0xFFE6F6EE);
  static const amber = Color(0xFFD98A00);
  static const amberSoft = Color(0xFFFDF3E0);

  static Color forScore(num s) => s >= 80 ? green : (s >= 60 ? amber : red);
}

/// Spacing and radius scale used everywhere, so screens feel consistent.
class S {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const radius = 22.0;
  static const page = EdgeInsets.fromLTRB(20, 8, 20, 120);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.accent,
      primary: C.accent,
      surface: C.card,
      error: C.red,
    ),
    scaffoldBackgroundColor: C.bg,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: C.text, displayColor: C.text)
        .copyWith(
          headlineMedium: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: C.text),
          titleLarge: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: C.text),
          titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: C.text),
          bodyMedium: const TextStyle(fontSize: 14.5, height: 1.4, color: C.text),
          bodySmall: const TextStyle(fontSize: 12.5, height: 1.35, color: C.muted),
        ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -0.3),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.soft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.text, width: 1.2),
      ),
      labelStyle: const TextStyle(color: C.muted),
      hintStyle: const TextStyle(color: C.faint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.text,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        minimumSize: const Size.fromHeight(50),
        shape: const StadiumBorder(),
        side: const BorderSide(color: C.line),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: C.text, textStyle: const TextStyle(fontWeight: FontWeight.w600)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.green : C.line),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.card,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 1, space: 1),
  );
}
