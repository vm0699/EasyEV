import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Palette and type taken from the Voltra design system (Figma: 01 Color, 02 Typography).
// Geist for everything you read, Geist Mono for everything you measure.
const kLime = Color(0xFFC4EE3B);
const kInk = Color(0xFF0B100E);
const kBrand = Color(0xFF4E8A0B);
const kBrandDark = Color(0xFF3A6A06);
const kAccent = Color(0xFFF2A516);
const kInfo = Color(0xFF38BDF8);
const kDanger = Color(0xFFF0545A);
const kWarn = Color(0xFFF5A524);
const kPurple = Color(0xFF8B5CF6);

/// The dark hero surface used for the vehicle card in both themes.
const kHero = Color(0xFF111916);
const kHeroLine = Color(0xFF223029);

/// Geist Mono: numbers, units, codes and small uppercase labels.
TextStyle mono({double size = 13, FontWeight weight = FontWeight.w400, Color? color, double? letterSpacing, double? height}) =>
    GoogleFonts.geistMono(fontSize: size, fontWeight: weight, color: color, letterSpacing: letterSpacing, height: height);

/// Small uppercase mono label used above cards ("BAY 04 · MARINA HUB").
TextStyle eyebrow(BuildContext context, {Color? color}) => mono(size: 11, letterSpacing: 1.1, color: color ?? Theme.of(context).hintColor);

/// Accent colour for text and icons: lime on dark, deep green on light.
Color accentOf(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? kLime : kBrandDark;

ThemeData buildTheme(Brightness b) {
  final light = b == Brightness.light;
  final bg = light ? const Color(0xFFF2F3EE) : const Color(0xFF0A0F0D);
  final surface = light ? Colors.white : const Color(0xFF111916);
  final surfaceHigh = light ? const Color(0xFFECEEE8) : const Color(0xFF18221D);
  final outline = light ? const Color(0xFFE2E5DE) : const Color(0xFF1F2B25);
  final strong = light ? const Color(0xFFCDD2CA) : const Color(0xFF2C3B33);
  final text = light ? kInk : const Color(0xFFEEF2EC);
  final hint = light ? const Color(0xFF6A726C) : const Color(0xFF8A958E);
  final primary = light ? kInk : kLime;
  final onPrimary = light ? Colors.white : kInk;
  final cs = ColorScheme.fromSeed(seedColor: kLime, brightness: b).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    secondary: kLime,
    onSecondary: kInk,
    secondaryContainer: kLime,
    onSecondaryContainer: kInk,
    primaryContainer: light ? const Color(0xFFEDF8CF) : const Color(0xFF1E2B12),
    onPrimaryContainer: light ? kInk : kLime,
    surface: surface,
    onSurface: text,
    surfaceContainerHighest: surfaceHigh,
    surfaceContainerHigh: surfaceHigh,
    surfaceContainer: surface,
    outline: outline,
    outlineVariant: outline,
    error: kDanger,
  );
  final family = GoogleFonts.geist().fontFamily;
  final radius = BorderRadius.circular(14);
  const pill = StadiumBorder();
  final base = ThemeData(useMaterial3: true, colorScheme: cs, brightness: b, fontFamily: family);
  TextStyle t(double size, FontWeight w, {double ls = -0.2}) => TextStyle(fontFamily: family, fontSize: size, fontWeight: w, letterSpacing: ls, color: text);
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    hintColor: hint,
    dividerColor: outline,
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: text, displayColor: text, fontFamily: family).copyWith(
          headlineMedium: t(28, FontWeight.w600, ls: -0.9),
          headlineSmall: t(24, FontWeight.w600, ls: -0.7),
          titleLarge: t(20, FontWeight.w600, ls: -0.5),
          titleMedium: t(16, FontWeight.w500),
          bodyLarge: t(15, FontWeight.w400, ls: 0),
          bodyMedium: t(14, FontWeight.w400, ls: 0),
          labelLarge: t(14.5, FontWeight.w500, ls: 0),
        ),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: bg,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: t(17, FontWeight.w500, ls: -0.2),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: outline)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: outline)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: outline)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: light ? kInk : kLime, width: 1.2)),
      hintStyle: TextStyle(color: hint),
      labelStyle: TextStyle(color: hint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: pill,
        backgroundColor: kLime,
        foregroundColor: kInk,
        disabledBackgroundColor: surfaceHigh,
        textStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w500, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: pill, foregroundColor: text, side: BorderSide(color: strong), textStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w500, fontSize: 14.5)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: light ? kBrandDark : kLime, shape: pill, textStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w500))),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: text)),
    chipTheme: ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: outline)),
      side: BorderSide(color: strong),
      backgroundColor: surface,
      selectedColor: kLime,
      checkmarkColor: kInk,
      labelStyle: TextStyle(fontFamily: family, color: text, fontWeight: FontWeight.w500),
      secondaryLabelStyle: TextStyle(fontFamily: family, color: kInk, fontWeight: FontWeight.w500),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: WidgetStatePropertyAll(BorderSide(color: strong)),
        textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: family, fontWeight: FontWeight.w500)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kLime : surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : text),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 23, color: s.contains(WidgetState.selected) ? (light ? kInk : kLime) : hint)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontFamily: family, fontSize: 11.5, fontWeight: FontWeight.w500, color: s.contains(WidgetState.selected) ? text : hint)),
    ),
    tabBarTheme: TabBarThemeData(labelColor: text, unselectedLabelColor: hint, indicatorColor: light ? kInk : kLime, dividerColor: outline, labelStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w500), unselectedLabelStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w400)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kLime : null),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: light ? kInk : kLime, thumbColor: light ? kInk : kLime, inactiveTrackColor: outline, trackHeight: 4),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: light ? kInk : kLime, linearTrackColor: outline),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: kLime, foregroundColor: kInk),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: BottomSheetThemeData(showDragHandle: true, backgroundColor: surface, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), titleTextStyle: t(19, FontWeight.w600)),
    listTileTheme: ListTileThemeData(iconColor: text, titleTextStyle: t(15, FontWeight.w500, ls: 0), subtitleTextStyle: TextStyle(fontFamily: family, fontSize: 12.5, color: hint)),
    popupMenuTheme: PopupMenuThemeData(color: surface, surfaceTintColor: Colors.transparent),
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
      return kLime;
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
      return kDanger;
    case 'High':
      return const Color(0xFFEA580C);
    case 'Moderate':
      return kWarn;
    default:
      return kLime;
  }
}
