import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'charge_log.dart';
import 'community.dart';
import 'history.dart';
import 'profile.dart';
import 'rescue.dart';
import 'shell.dart';
import 'smart.dart';
import 'station.dart';
import 'swap.dart';
import 'trip.dart';
import 'vehicle.dart';
import 'weather.dart';

/// Minimal home: your EV, one search, today's weather, eight features and the best charger nearby.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  J? weather;
  J? risk;
  J? best;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      await app.loadMe();
      final res = await Future.wait([
        app.api.get('/weather', app.loc),
        app.api.post('/weather/drive-risk', {...app.loc, 'area': 'Velachery', 'departAt': DateTime.now().add(const Duration(hours: 1)).toUtc().toIso8601String()}),
        if (app.activeVehicle != null) app.api.post('/recommendations', {...app.loc}) else Future.value(<String, dynamic>{}),
      ]);
      if (!mounted) return;
      setState(() {
        weather = res[0].m('now');
        risk = res[1];
        best = res[2].l('results').firstOrNull;
      });
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final hint = Theme.of(context).hintColor;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 28), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hi ${app.firstName.isEmpty ? 'there' : app.firstName}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(app.locationIsReal ? Icons.my_location_rounded : Icons.location_on_outlined, size: 14, color: hint),
                  const SizedBox(width: 4),
                  Text(app.locationIsReal ? 'Chennai · your location' : 'Guindy, Chennai · demo location', style: TextStyle(color: hint, fontSize: 12.5)),
                ]),
              ]),
            ),
            _circleButton(
              context,
              Badge(isLabelVisible: app.unread > 0, label: Text('${app.unread}'), child: const Icon(Icons.notifications_none_rounded)),
              () => push(context, const NotificationsScreen()).then((_) => app.refreshQuiet()),
            ),
          ]),
          const SizedBox(height: 18),
          _vehicleCard(context, app.activeVehicle),
          const SizedBox(height: 12),
          _search(context),
          if (weather != null && risk != null) ...[const SizedBox(height: 12), _weatherRow(context)],
          const SizedBox(height: 22),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: .86,
            children: [
              FeatureTile(Icons.auto_awesome_rounded, 'Smart pick', () => push(context, const RecommendScreen())),
              FeatureTile(Icons.alt_route_rounded, 'Trip planner', () => push(context, const TripPlannerScreen())),
              FeatureTile(Icons.health_and_safety_rounded, 'Rescue', () => push(context, const RescueScreen())),
              FeatureTile(Icons.swap_horiz_rounded, 'Battery swap', () => push(context, const SwapScreen())),
              FeatureTile(Icons.thunderstorm_outlined, 'Weather', () => push(context, const WeatherRiskScreen(area: 'Velachery'))),
              FeatureTile(Icons.battery_charging_full_rounded, 'Battery care', () => push(context, const BatteryScreen())),
              FeatureTile(Icons.people_alt_outlined, 'Community', () => push(context, const CommunityScreen())),
              FeatureTile(Icons.insights_rounded, 'Spending', () => push(context, const SpendingScreen())),
            ],
          ),
          if (best != null) ...[
            SectionHeader('Best charger nearby', action: 'See all', onAction: () => push(context, const RecommendScreen())),
            _bestCard(context, best!),
          ],
        ]),
      ),
    );
  }

  Widget _circleButton(BuildContext context, Widget child, VoidCallback onTap) => Material(
        shape: CircleBorder(side: BorderSide(color: Theme.of(context).colorScheme.outline)),
        color: Theme.of(context).colorScheme.surface,
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.all(11), child: child)),
      );

  Widget _vehicleCard(BuildContext context, J? v) {
    if (v == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => push(context, const AddVehicleScreen()).then((_) => _load()),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(24)),
          child: const Row(children: [
            Icon(Icons.add_circle_outline_rounded, size: 32, color: kLime),
            SizedBox(width: 12),
            Expanded(child: Text('Add your EV to get started', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16))),
          ]),
        ),
      );
    }
    final soc = v.i('soc');
    final range = (v.d('batteryKwh') * soc / 100 / v.d('effKwhPer100', 15) * 100).round();
    final verified = v.m('verification').s('status') == 'verified';
    final low = soc <= 20;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${v.s('make')} ${v.s('model')}', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (verified) const LimeBadge('Verified'),
          if (!verified)
            InkWell(
              onTap: () => push(context, VerificationScreen(vehicle: v)).then((_) => _load()),
              child: const Text('Verify RC ›', style: TextStyle(color: kLime, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
        ]),
        Text('${v.s('regNo', 'No reg. no.')} · ${v.d('batteryKwh')} kWh', style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$soc', style: const TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w900, letterSpacing: -2.5, height: .95)),
          const Padding(padding: EdgeInsets.only(bottom: 6, left: 2), child: Text('%', style: TextStyle(color: Colors.white70, fontSize: 20, fontWeight: FontWeight.w700))),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('~$range km', style: TextStyle(color: low ? kDanger : kLime, fontSize: 20, fontWeight: FontWeight.w800)),
            const Text('estimated range', style: TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        ]),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: soc / 100, minHeight: 6, color: low ? kDanger : kLime, backgroundColor: Colors.white12)),
        const SizedBox(height: 14),
        Row(children: [
          _heroButton('Update %', Icons.tune_rounded, () => _updateSoc(context, v)),
          const SizedBox(width: 8),
          _heroButton('Log a charge', Icons.edit_note_rounded, () => push(context, const LogChargeScreen()).then((_) => _load())),
          const Spacer(),
          IconButton(tooltip: 'My EVs', onPressed: () => push(context, const GarageScreen()).then((_) => _load()), icon: const Icon(Icons.garage_outlined, color: Colors.white70)),
        ]),
      ]),
    );
  }

  Widget _heroButton(String t, IconData i, VoidCallback f) => Material(
        color: Colors.white.withValues(alpha: .08),
        shape: const StadiumBorder(side: BorderSide(color: Colors.white24)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(i, size: 16, color: Colors.white), const SizedBox(width: 6), Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5))]),
          ),
        ),
      );

  Widget _search(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: StadiumBorder(side: BorderSide(color: cs.outline)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => shellTab.value = 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
          child: Row(children: [
            Icon(Icons.search_rounded, color: Theme.of(context).hintColor),
            const SizedBox(width: 10),
            Expanded(child: Text('Find a charger near you', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15))),
            Container(width: 40, height: 40, decoration: const BoxDecoration(color: kLime, shape: BoxShape.circle), child: const Icon(Icons.arrow_forward_rounded, color: kInk)),
          ]),
        ),
      ),
    );
  }

  Widget _weatherRow(BuildContext context) {
    final w = weather!;
    final level = risk!.s('level');
    final c = threatColor(level);
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: () => push(context, const WeatherRiskScreen(area: 'Velachery')),
      child: Row(children: [
        Icon(w.d('rainMm') > 1 ? Icons.thunderstorm_outlined : Icons.wb_sunny_outlined, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text('${w.d('tempC').round()}°C · ${w.s('condition')}', style: const TextStyle(fontWeight: FontWeight.w700))),
        Tag('$level risk', color: c),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }

  Widget _bestCard(BuildContext context, J r) {
    final s = r.m('station');
    final (cost, minutes) = perStep(r.m('estimate'));
    return Panel(
      onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${s.s('area')} · ${km(r.d('distanceKm'))} · ${s.i('freeCount')}/${s.i('compatibleCount')} free', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(inr(cost), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            Text('per 10% · ${mins(minutes)}', style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
          ]),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => openNavigation(s.d('lat'), s.d('lng')), child: const Text('Navigate'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => push(context, BookingCreateScreen(stationId: s.s('id'), chargerId: r.s('chargerId'))), child: const Text('Reserve'))),
        ]),
      ]),
    );
  }

  Future<void> _updateSoc(BuildContext context, J v) async {
    double soc = v.d('soc');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Battery level now'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${soc.round()}%', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
            Slider(value: soc, min: 1, max: 100, divisions: 99, onChanged: (x) => set(() => soc = x)),
            Text('Enter what your dashboard shows. Phase 2 reads it from the car automatically.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor), textAlign: TextAlign.center),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await guard(context, () async {
        await context.read<AppState>().api.put('/vehicles/${v.s('id')}', {'soc': soc.round()});
        await _load();
      });
    }
  }
}
