import 'package:flutter/material.dart';

/// 复刻原「青龙客户端」的视觉：浅灰底 + 白卡片/白列表 + 绿色主色，Material 3 但收敛圆角与阴影。
const Color kQlGreen = Color(0xFF2FBF86);

ThemeData buildQlTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: kQlGreen, brightness: b);
  final dark = b == Brightness.dark;
  final bg = dark ? const Color(0xFF101214) : const Color(0xFFF4F5F7);
  final card = dark ? const Color(0xFF1A1D21) : Colors.white;
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF16191D) : const Color(0xFFF7F8FA),
      foregroundColor: dark ? Colors.white : const Color(0xFF1A1A1A),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: dark ? Colors.white : const Color(0xFF1A1A1A),
      ),
    ),
    dividerColor: dark ? const Color(0xFF262A2F) : const Color(0xFFEDEFF2),
    listTileTheme: ListTileThemeData(
      tileColor: card,
      iconColor: scheme.primary,
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      type: BottomNavigationBarType.fixed,
      backgroundColor: card,
      selectedItemColor: const Color(0xFF2FBF86),
      unselectedItemColor: dark ? Colors.white60 : const Color(0xFF8A9099),
      selectedLabelStyle: const TextStyle(fontSize: 11),
      unselectedLabelStyle: const TextStyle(fontSize: 11),
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1F2328) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: dark ? const Color(0xFF2A2F35) : const Color(0xFFE3E6EA)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: kQlGreen, width: 1.2),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
