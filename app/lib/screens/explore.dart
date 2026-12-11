import 'package:flutter/material.dart';

import '../core/nav.dart';
import '../widgets/ui.dart';
import 'assistant.dart';
import 'charge_log.dart';
import 'community.dart';
import 'history.dart';
import 'rescue.dart';
import 'smart.dart';
import 'swap.dart';
import 'trip.dart';
import 'weather.dart';

/// Explore: every feature beyond the three home blocks, grouped by what the driver is trying to do.
class ExploreTab extends StatelessWidget {
  const ExploreTab({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 28), children: [
          const Text('Explore', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -1)),
          const SizedBox(height: 4),
          Text('Everything that helps you charge, drive and save.', style: TextStyle(color: Theme.of(context).hintColor)),
          const SizedBox(height: 14),
          RowGroup([
            MenuRow(Icons.auto_awesome_rounded, 'Ask EasyEV AI', subtitle: 'Find, book and plan by asking: "cheapest fast charger near me"', onTap: () => push(context, const AssistantScreen())),
          ]),
          const SectionHeader('Plan your charge'),
          RowGroup([
            MenuRow(Icons.auto_awesome_outlined, 'Smart pick', subtitle: 'Best charger for your EV: cheapest, fastest or greenest', onTap: () => push(context, const RecommendScreen())),
            MenuRow(Icons.percent_rounded, 'Cost per 10%', subtitle: 'What 10% of your battery costs at each station', onTap: () => push(context, const CompareScreen())),
            MenuRow(Icons.alt_route_rounded, 'Trip planner', subtitle: 'Charging stops, then drive with chargers ahead', onTap: () => push(context, const TripPlannerScreen())),
            MenuRow(Icons.thunderstorm_outlined, 'Weather', subtitle: 'Drive risk for the next hours and charging tips', onTap: () => push(context, const WeatherRiskScreen(area: 'Velachery'))),
          ]),
          const SectionHeader('On the road'),
          RowGroup([
            MenuRow(Icons.health_and_safety_outlined, 'Rescue Circle', subtitle: 'Tow, tyre or mechanic for cars, scooters and e-rickshaws', onTap: () => push(context, const RescueScreen())),
            MenuRow(Icons.swap_horiz_rounded, 'Battery swap', subtitle: 'Swap removable packs with riders nearby', onTap: () => push(context, const SwapScreen())),
            MenuRow(Icons.home_work_outlined, 'Community chargers', subtitle: 'Book a home charger near you', onTap: () => push(context, const CommunityScreen())),
          ]),
          const SectionHeader('Your EV'),
          RowGroup([
            MenuRow(Icons.battery_charging_full_outlined, 'Battery care', subtitle: 'Charge habits that make the battery last', onTap: () => push(context, const BatteryScreen())),
            MenuRow(Icons.insights_outlined, 'Spending', subtitle: 'Charging history and your budget', onTap: () => push(context, const SpendingScreen())),
            MenuRow(Icons.edit_note_rounded, 'Log a charge', subtitle: 'Add a charge from any charger', onTap: () => push(context, const LogChargeScreen())),
          ]),
        ]),
      );
}
