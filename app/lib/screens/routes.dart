import 'package:flutter/material.dart';

import '../core/json.dart';
import '../core/nav.dart';
import 'booking.dart';
import 'family.dart';
import 'history.dart';
import 'rescue.dart';
import 'smart.dart';
import 'swap.dart';
import 'explore.dart';
import 'trip.dart';
import 'vehicle.dart';
import 'wallet.dart';
import 'weather.dart';

/// Maps assistant / notification routes to screens.
Future<void> openRoute(BuildContext context, String route, [J? args]) async {
  final a = args ?? {};
  final Widget? page = switch (route) {
    '/rescue' => const RescueScreen(),
    '/swap' => const SwapScreen(),
    '/sos' => const SosScreen(),
    '/trip' => TripPlannerScreen(to: a['to'] as String?),
    '/weather' => WeatherRiskScreen(area: a['area'] as String?),
    '/battery' => const BatteryScreen(),
    '/budget' => const BudgetScreen(),
    '/wallet/topup' => const TopUpScreen(),
    '/green' => const GreenScreen(),
    '/booking/new' => BookingCreateScreen(stationId: a.s('stationId')),
    '/compare' => const CompareScreen(),
    '/recommend' => const RecommendScreen(),
    '/vehicle/add' => const AddVehicleScreen(),
    '/queue' => const QueueScreen(),
    '/history' => const HistoryScreen(),
    '/family' => const FamilyScreen(),
    '/climate' => const ClimateScreen(),
    _ => null,
  };
  if (page != null) await push(context, page);
}
