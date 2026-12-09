import 'package:flutter/material.dart';

const kBrand = Color(0xFF0FA968);
const kBrandDark = Color(0xFF0A7A4B);
const kAccent = Color(0xFFFFB020);
const kInfo = Color(0xFF2563EB);
const kDanger = Color(0xFFE11D48);
const kWarn = Color(0xFFF59E0B);
const kPurple = Color(0xFF7C3AED);

ThemeData buildTheme(Brightness b) {
  final light = b == Brightness.light;
  final cs = ColorScheme.fromSeed(seedColor: kBrand, brightness: b, primary: light ? kBrandDark : const Color(0xFF3DDC97));
  final radius = BorderRadius.circular(14);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    brightness: b,
    scaffoldBackgroundColor: light ? const Color(0xFFF4F7F5) : const Color(0xFF0D1311),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: light ? const Color(0xFFF4F7F5) : const Color(0xFF0D1311),
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: cs.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: light ? Colors.white : const Color(0xFF161F1B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: light ? const Color(0xFFE3EAE6) : const Color(0xFF223029))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: light ? Colors.white : const Color(0xFF161F1B),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: light ? const Color(0xFFDCE4DF) : const Color(0xFF2A3A32))),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: light ? const Color(0xFFDCE4DF) : const Color(0xFF2A3A32))),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: cs.primary, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: radius), textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: radius), textStyle: const TextStyle(fontWeight: FontWeight.w600)),
    ),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
  );
}

Color statusColor(String s) {
  switch (s) {
    case 'available':
    case 'verified':
    case 'confirmed':
    case 'completed':
    case 'success':
    case 'resolved':
    case 'arrived':
    case 'active':
      return const Color(0xFF16A34A);
    case 'occupied':
    case 'charging':
    case 'accepted':
    case 'pending':
    case 'in_progress':
    case 'searching':
      return kInfo;
    case 'reserved':
    case 'invited':
    case 'open':
    case 'ready':
      return kWarn;
    case 'faulty':
    case 'rejected':
    case 'cancelled':
    case 'no_show':
      return kDanger;
    default:
      return const Color(0xFF64748B);
  }
}

Color threatColor(String level) {
  switch (level) {
    case 'Severe':
      return const Color(0xFFB91C1C);
    case 'High':
      return const Color(0xFFEA580C);
    case 'Moderate':
      return kWarn;
    default:
      return const Color(0xFF16A34A);
  }
}
