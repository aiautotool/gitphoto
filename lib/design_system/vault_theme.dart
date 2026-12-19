import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const intelligence = Color(0xff8b7cf6), secureAccent = Color(0xff35b889);
final appearance = ValueNotifier(ThemeMode.system);
final developerMode = ValueNotifier(false);
const appearanceNames = {
  ThemeMode.system: 'Theo hệ thống',
  ThemeMode.light: 'Sáng',
  ThemeMode.dark: 'Tối',
};
Future<void> loadDesign() async {
  try {
    final prefs = SharedPreferencesAsync();
    final value = await prefs.getString('appearance.v2');
    appearance.value =
        ThemeMode.values.where((e) => e.name == value).firstOrNull ??
        ThemeMode.system;
    developerMode.value = await prefs.getBool('ui.developer') ?? false;
  } catch (_) {
    /* Keep platform defaults when preferences are unavailable. */
  }
}

ThemeData vaultTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final canvas = dark ? const Color(0xff101115) : const Color(0xfff5f5f7);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: intelligence,
        brightness: brightness,
      ).copyWith(
        surface: dark ? const Color(0xff202229) : Colors.white,
        primary: dark ? const Color(0xffbab0ff) : const Color(0xff5645bc),
        secondary: dark ? secureAccent : const Color(0xff087966),
        onSurface: dark ? const Color(0xfff4f4fb) : const Color(0xff141524),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: canvas,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -.45,
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.square(48))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      showDragHandle: true,
    ),
  );
}
