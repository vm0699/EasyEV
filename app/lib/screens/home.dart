import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'charging.dart';
import 'community.dart';
import 'explore.dart';
import 'family.dart';
import 'history.dart';
import 'profile.dart';
import 'radar.dart';
import 'rescue.dart';
import 'shell.dart';
import 'smart.dart';
import 'station.dart';
import 'swap.dart';
import 'trip.dart';
import 'vehicle.dart';
import 'weather.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  J? weather;
  J? risk;
  List<J> recs = [];
  J? budget;
  bool loading = true;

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
        app.api.post('/weather/drive-risk', {...app.loc, 'area': 'Velachery','departAt': DateTime.now().add(const Duration(hours: 1)).toUtc().toIso8601String()}),
        if (app.activeVehicle != null) app.api.post('/recommendations', {...app.loc}) else Future.value(<String, dynamic>{}),
        app.api.get('/budget'),
      ]);
      if (!mounted) return;
      setState(() {
        weather = res[0].m('now');
        risk = res[1];
        recs = res[2].l('results').take(3).toList();
        budget = res[3];
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => loading = false);
      if (mounted) snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final v = app.activeVehicle;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hi ${app.firstName.isEmpty ? 'there' : app.firstName} 👋', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => push(context, const SettingsScreen()),
                  child: Row(children: [
                    Icon(app.locationIsReal ? Icons.my_location_rounded : Icons.location_on_rounded, size: 15, color: Theme.of(context).hintColor),
                    const SizedBox(width: 4),
                    Text(app.locationIsReal ? 'Your GPS location · Chennai' : 'Demo location · Guindy, Chennai', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
            IconButton.filledTonal(
              onPressed: () => push(context, const NotificationsScreen()).then((_) => app.refreshQuiet()),
              icon: Badge(isLabelVisible: app.unread > 0, label: Text('${app.unread}'), child: const Icon(Icons.notifications_none_rounded)),
            ),
          ]),
          const SizedBox(height: 14),
          if (app.activeSessionId != null)
            Panel(
              color: kBrand.withValues(alpha: .12),
              onTap: () => push(context, const LiveSessionScreen()).then((_) => _load()),
              child: const Row(children: [
                Icon(Icons.bolt_rounded, color: kBrand, size: 30),
                SizedBox(width: 12),
                Expanded(child: Text('Charging in progress\nTap to see live status', style: TextStyle(fontWeight: FontWeight.w700))),
                Icon(Icons.chevron_right_rounded),
              ]),
            ),
          if (app.activeSessionId != null) const SizedBox(height: 12),
          _vehicleCard(context, v),
          const SizedBox(height: 12),
          if (risk != null) _riskCard(context),
          const SizedBox(height: 12),
          Panel(
            color: const Color(0xFF0D9488).withValues(alpha: .1),
            onTap: () => push(context, const SwapScreen()),
            child: const Row(children: [
              IconCircle(Icons.swap_horiz_rounded, Color(0xFF0D9488), size: 46),
              SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('C2C Battery Swap', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text('Scooter or e-rickshaw running low? Swap packs with a neighbour in minutes.', style: TextStyle(fontSize: 12.5)),
              ])),
              Icon(Icons.chevron_right_rounded),
            ]),
          ),
          const SectionHeader('Quick actions'),
          _actions(context),
          SectionHeader('Recommended for you', action: 'Smart pick', onAction: () => push(context, const RecommendScreen())),
          if (loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
          if (!loading && recs.isEmpty) const EmptyBox(icon: Icons.ev_station_outlined, title: 'No recommendations yet', subtitle: 'Add your EV to get personalised suggestions.'),
          for (final r in recs) ...[
            StationTile(r.m('station'), extra: 'Score ${r.i('score')}', onTap: () => push(context, StationDetailScreen(stationId: r.m('station').s('id')))),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Text('✓ ${r.ls('reasons').take(2).join('  ✓ ')}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ),
          ],
          if (budget != null) ...[
            SectionHeader('This month', action: 'Budget', onAction: () => push(context, const BudgetScreen())),
            _budgetCard(context),
          ],
        ]),
      ),
    );
  }

  Widget _vehicleCard(BuildContext context, J? v) {
    if (v == null) {
      return Panel(
        onTap: () => push(context, const AddVehicleScreen()).then((_) => _load()),
        child: const Row(children: [Icon(Icons.add_circle_outline_rounded, size: 36, color: kBrand), SizedBox(width: 12), Expanded(child: Text('Add your EV to get started', style: TextStyle(fontWeight: FontWeight.w700)))]),
      );
    }
    final soc = v.i('soc');
    final range = (v.d('batteryKwh') * soc / 100 / v.d('effKwhPer100', 15) * 100).round();
    final verified = v.m('verification').s('status');
    return Container(
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF0FA968)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(22)),
      padding: const EdgeInsets.all(18),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${v.s('make')} ${v.s('model')}', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${v.s('regNo', 'No reg. no.')} · ${v.d('batteryKwh')} kWh', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _pill(verified == 'verified' ? 'Verified' : verified == 'pending' ? 'Verification pending' : 'Not verified', verified == 'verified' ? Icons.verified_rounded : Icons.info_outline_rounded),
              _pill('~$range km range', Icons.route_rounded),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _btn('Update %', () => _updateSoc(context, v)),
              const SizedBox(width: 8),
              _btn('My EVs', () => push(context, const GarageScreen()).then((_) => _load())),
            ]),
          ]),
        ),
        ScoreRing(value: soc / 100, center: '$soc%', sub: 'battery', color: Colors.white, size: 92),
      ]),
    );
  }

  Widget _pill(String t, IconData i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(i, color: Colors.white, size: 13), const SizedBox(width: 4), Text(t, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600))]),
      );
  Widget _btn(String t, VoidCallback f) => InkWell(
        onTap: f,
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)), child: Text(t, style: const TextStyle(color: kBrandDark, fontWeight: FontWeight.w700, fontSize: 12.5))),
      );

  Future<void> _updateSoc(BuildContext context, J v) async {
    double soc = v.d('soc');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Current battery level'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${soc.round()}%', style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900)),
            Slider(value: soc, min: 1, max: 100, divisions: 99, onChanged: (x) => set(() => soc = x)),
            Text('Phase 2 reads this automatically from the car (telematics).', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor), textAlign: TextAlign.center),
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

  Widget _riskCard(BuildContext context) {
    final r = risk!;
    final level = r.s('level');
    final c = threatColor(level);
    final w = weather ?? {};
    return Panel(
      color: c.withValues(alpha: .10),
      onTap: () => push(context, const WeatherRiskScreen(area: 'Velachery')),
      child: Row(children: [
        IconCircle(Icons.thunderstorm_rounded, c, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${w.d('tempC').round()}°C · ${w.s('condition')}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              Tag('$level risk', color: c),
            ]),
            const SizedBox(height: 4),
            Text('Velachery trip: ${r.s('verdict')}', style: const TextStyle(fontSize: 12.5), maxLines: 3, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }

  Widget _actions(BuildContext context) {
    final items = <(IconData, String, Color, VoidCallback)>[
      (Icons.map_rounded, 'Find charger', kBrand, () => shellTab.value = 1),
      (Icons.auto_awesome_rounded, 'Smart pick', kPurple, () => push(context, const RecommendScreen())),
      (Icons.radar_rounded, 'Charger Radar', kInfo, () => push(context, const RadarScreen())),
      (Icons.health_and_safety_rounded, 'Rescue Circle', kDanger, () => push(context, const RescueScreen())),
      (Icons.swap_horiz_rounded, 'Battery swap', const Color(0xFF0D9488), () => push(context, const SwapScreen())),
      (Icons.alt_route_rounded, 'Trip planner', const Color(0xFF0891B2), () => push(context, const TripPlannerScreen())),
      (Icons.thunderstorm_rounded, 'Weather risk', const Color(0xFFEA580C), () => push(context, const WeatherRiskScreen())),
      (Icons.battery_charging_full_rounded, 'Battery care', const Color(0xFF16A34A), () => push(context, const BatteryScreen())),
      (Icons.compare_arrows_rounded, 'Compare cost', kPurple, () => push(context, const CompareScreen())),
      (Icons.savings_rounded, 'Budget', kAccent, () => push(context, const BudgetScreen())),
      (Icons.wb_sunny_rounded, 'Climate tips', const Color(0xFFF97316), () => push(context, const ClimateScreen())),
      (Icons.people_alt_rounded, 'Community', const Color(0xFF0D9488), () => push(context, const CommunityScreen())),
      (Icons.local_mall_rounded, 'Charge & shop', const Color(0xFFDB2777), () => push(context, const ActivityScreen())),
      (Icons.solar_power_rounded, 'Green charging', const Color(0xFF059669), () => push(context, const GreenScreen())),
      (Icons.hub_rounded, 'All networks', kInfo, () => push(context, const ProvidersScreen())),
      (Icons.family_restroom_rounded, 'Family', const Color(0xFF9333EA), () => push(context, const FamilyScreen())),
      (Icons.history_rounded, 'History', const Color(0xFF475569), () => push(context, const HistoryScreen())),
    ];
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 8,
      childAspectRatio: .82,
      children: [
        for (final it in items)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: it.$4,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(width: 52, height: 52, decoration: BoxDecoration(color: it.$3.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)), child: Icon(it.$1, color: it.$3)),
              const SizedBox(height: 6),
              Text(it.$2, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
            ]),
          ),
      ],
    );
  }

  Widget _budgetCard(BuildContext context) {
    final b = budget!;
    final pct = b.m('pct').i('month');
    final st = b.m('status').s('month');
    final c = st == 'over' ? kDanger : st == 'warning' ? kWarn : kBrand;
    return Panel(
      onTap: () => push(context, const BudgetScreen()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(inr(b.m('spent').d('month')), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          Text('  of ${inr(b.m('budget').d('monthly'))}', style: TextStyle(color: Theme.of(context).hintColor)),
          const Spacer(),
          Tag('$pct%', color: c),
        ]),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (pct / 100).clamp(0, 1), minHeight: 10, color: c, backgroundColor: c.withValues(alpha: .15))),
        const SizedBox(height: 8),
        Text('Projected month end: ${inr(b.d('projectedMonth'))} · ${b.i('sessionsThisMonth')} sessions', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
      ]),
    );
  }
}
