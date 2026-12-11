import 'package:flutter/material.dart';

// Voltra-inspired palette: near-black green surfaces, lime accent, pill buttons.
const kLime = Color(0xFFB8E635);
const kInk = Color(0xFF0B110E);
const kBrand = Color(0xFF5A9A0A);
const kBrandDark = Color(0xFF3D6B06);
const kAccent = Color(0xFFF2A516);
const kInfo = Color(0xFF3B82F6);
const kDanger = Color(0xFFE5484D);
const kWarn = Color(0xFFF59E0B);
const kPurple = Color(0xFF8B5CF6);

/// The dark hero surface used for the vehicle card in both themes.
const kHero = Color(0xFF0E1813);

ThemeData buildTheme(Brightness b) {
  final light = b == Brightness.light;
  final bg = light ? const Color(0xFFF3F4EF) : const Color(0xFF070C0A);
  final surface = light ? Colors.white : const Color(0xFF0E1612);
  final outline = light ? const Color(0xFFE3E6DE) : const Color(0xFF1C2922);
  final text = light ? kInk : const Color(0xFFEDF2EA);
  final hint = light ? const Color(0xFF69716B) : const Color(0xFF8C978F);
  final primary = light ? kInk : kLime;
  final onPrimary = light ? Colors.white : kInk;
  final cs = ColorScheme.fromSeed(seedColor: kLime, brightness: b).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    secondary: kLime,
    onSecondary: kInk,
    secondaryContainer: kLime,
    onSecondaryContainer: kInk,
    primaryContainer: light ? const Color(0xFFEAF7C9) : const Color(0xFF233411),
    onPrimaryContainer: light ? kInk : kLime,
    surface: surface,
    onSurface: text,
    surfaceContainerHighest: light ? const Color(0xFFEDEFE8) : const Color(0xFF15211B),
    outline: outline,
    outlineVariant: outline,
    error: kDanger,
  );
  final radius = BorderRadius.circular(16);
  const pill = StadiumBorder();
  final base = ThemeData(useMaterial3: true, colorScheme: cs, brightness: b);
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    hintColor: hint,
    dividerColor: outline,
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 20),
    textTheme: base.textTheme.apply(bodyColor: text, displayColor: text).copyWith(
          headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: text),
          titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: text),
        ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: bg,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: text),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: outline)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: outline)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: outline)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: light ? kInk : kLime, width: 1.4)),
      hintStyle: TextStyle(color: hint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: pill, backgroundColor: primary, foregroundColor: onPrimary, textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: pill, foregroundColor: text, side: BorderSide(color: light ? const Color(0xFFCFD4CB) : const Color(0xFF2A3A31)), textStyle: const TextStyle(fontWeight: FontWeight.w600)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: light ? kInk : kLime, shape: pill, textStyle: const TextStyle(fontWeight: FontWeight.w700))),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: text)),
    chipTheme: ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: outline)),
      side: BorderSide(color: outline),
      backgroundColor: surface,
      selectedColor: kLime,
      checkmarkColor: kInk,
      labelStyle: TextStyle(color: text, fontWeight: FontWeight.w600),
      secondaryLabelStyle: const TextStyle(color: kInk, fontWeight: FontWeight.w700),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: WidgetStatePropertyAll(BorderSide(color: outline)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kLime : surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : text),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kLime,
      height: 66,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? kInk : hint)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11.5, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500, color: s.contains(WidgetState.selected) ? text : hint)),
    ),
    tabBarTheme: TabBarThemeData(labelColor: text, unselectedLabelColor: hint, indicatorColor: light ? kInk : kLime, dividerColor: outline, labelStyle: const TextStyle(fontWeight: FontWeight.w800)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kLime : null),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: light ? kInk : kLime, thumbColor: light ? kInk : kLime, inactiveTrackColor: outline),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: light ? kInk : kLime),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: kLime, foregroundColor: kInk),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: BottomSheetThemeData(showDragHandle: true, backgroundColor: surface, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    listTileTheme: ListTileThemeData(iconColor: text),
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
