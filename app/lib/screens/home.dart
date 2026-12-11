import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'assistant.dart';
import 'charge_log.dart';
import 'profile.dart';
import 'smart.dart';
import 'station.dart';
import 'trip.dart';
import 'vehicle.dart';
import 'weather.dart';

/// Home shows only what EasyEV is for: your battery, finding a charger, and whether it is safe to drive.
/// Everything else lives in Explore.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  J? weather;
  J? risk;
  List<J> nearby = [];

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
        nearby = res[2].l('results').take(3).toList();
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
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 28), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((app.locationIsReal ? 'Your location · Chennai' : 'Guindy · Chennai').toUpperCase(), style: eyebrow(context)),
                const SizedBox(height: 4),
                Text('Hi ${app.firstName.isEmpty ? 'there' : app.firstName}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -1)),
              ]),
            ),
            CircleIconButton(Icons.auto_awesome_outlined, size: 44, onTap: () => push(context, const AssistantScreen())),
            const SizedBox(width: 8),
            CircleIconButton(
              Icons.notifications_none_rounded,
              size: 44,
              badge: app.unread > 0 ? Text('${app.unread}') : null,
              onTap: () => push(context, const NotificationsScreen()).then((_) => app.refreshQuiet()),
            ),
          ]),
          const SizedBox(height: 18),
          _batteryCard(context, app.activeVehicle),
          const SizedBox(height: 12),
          _search(context),
          const SizedBox(height: 12),
          _riskCard(context),
          if (nearby.isNotEmpty) ...[
            SectionHeader('Chargers for you', action: 'See all', onAction: () => push(context, const RecommendScreen())),
            RowGroup([
              for (final r in nearby)
                StationTile(
                  {...r.m('station'), 'distanceKm': r.d('distanceKm')},
                  flat: true,
                  extra: () {
                    final (cost, minutes) = perStep(r.m('estimate'));
                    return '10% for ${inr(cost)} in ${mins(minutes)}';
                  }(),
                  onTap: () => push(context, StationDetailScreen(stationId: r.m('station').s('id'))),
                ),
            ]),
          ],
          if (nearby.isEmpty && app.activeVehicle != null && risk != null)
            Padding(padding: const EdgeInsets.only(top: 24), child: Text('No compatible chargers nearby right now.', textAlign: TextAlign.center, style: TextStyle(color: hint))),
        ]),
      ),
    );
  }

  // ---- Block 1: your battery (Figma "Charging session" card) ----
  Widget _batteryCard(BuildContext context, J? v) {
    if (v == null) {
      return _hero(
        onTap: () => push(context, const AddVehicleScreen()).then((_) => _load()),
        child: Row(children: [
          const Icon(Icons.add_circle_outline_rounded, size: 30, color: kLime),
          const SizedBox(width: 12),
          const Expanded(child: Text('Add your EV to see battery, range and the right chargers', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 15))),
          Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: .6)),
        ]),
      );
    }
    final soc = v.i('soc');
    final range = (v.d('batteryKwh') * soc / 100 / v.d('effKwhPer100', 15) * 100).round();
    final verified = v.m('verification').s('status') == 'verified';
    final low = soc <= 20;
    const muted = Color(0xFF8A958E);
    return _hero(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${v.s('make')} ${v.s('model')}${v.s('regNo', '').isEmpty ? '' : ' · ${v.s('regNo', '')}'}'.toUpperCase(), style: mono(size: 11, letterSpacing: 1.1, color: muted), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          if (verified)
            const Tag('Verified', color: kLime, icon: Icons.check_circle_outline_rounded, onDark: true)
          else
            InkWell(
              onTap: () => push(context, VerificationScreen(vehicle: v)).then((_) => _load()),
              child: const Tag('Verify RC', color: kWarn, icon: Icons.error_outline_rounded, onDark: true),
            ),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          ScoreRing(value: soc / 100, center: '$soc%', sub: 'battery', size: 124, color: low ? kDanger : kLime, track: Colors.white.withValues(alpha: .08), textColor: Colors.white),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Estimated range', style: TextStyle(color: muted, fontSize: 12.5)),
              const SizedBox(height: 2),
              Text('$range km', style: mono(size: 30, weight: FontWeight.w500, color: low ? kDanger : Colors.white, letterSpacing: -1)),
              const SizedBox(height: 8),
              Text('${v.d('batteryKwh')} kWh · ${v.s('connector', 'CCS2')}', style: mono(size: 12, color: muted)),
              if (low) ...[const SizedBox(height: 6), const Text('Charge soon', style: TextStyle(color: kDanger, fontSize: 12.5, fontWeight: FontWeight.w500))],
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: kHeroLine), minimumSize: const Size(0, 44)),
              onPressed: () => _updateSoc(context, v),
              child: const Text('Update %'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => push(context, const LogChargeScreen()).then((_) => _load()),
              child: const Text('Log a charge'),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _hero({required Widget child, VoidCallback? onTap}) => Material(
        color: kHero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kHeroLine)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(18), child: child)),
      );

  // ---- Block 2: start a journey (chargers are searched along the route, not before) ----
  Widget _search(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: cs.outline)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => push(context, const TripPlannerScreen()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 14, 22),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('JOURNEY', style: eyebrow(context)),
                const SizedBox(height: 8),
                const Text('Start a journey', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -.6)),
                const SizedBox(height: 4),
                Text('Pick where you are going. Chargers appear along your route.', style: TextStyle(color: hint, fontSize: 13.5, height: 1.3)),
              ]),
            ),
            const SizedBox(width: 12),
            Container(width: 56, height: 56, decoration: const BoxDecoration(color: kLime, shape: BoxShape.circle), child: const Icon(Icons.arrow_forward_rounded, color: kInk, size: 26)),
          ]),
        ),
      ),
    );
  }

  // ---- Block 3: is it safe to drive? ----
  Widget _riskCard(BuildContext context) {
    if (weather == null || risk == null) {
      return const Card(child: SizedBox(height: 112, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))));
    }
    final w = weather!, r = risk!;
    final level = r.s('level');
    final c = level == 'Low' ? kLime : threatColor(level);
    final rain = w.d('rainMm') > 1;
    return Panel(
      padding: const EdgeInsets.all(16),
      onTap: () => push(context, const WeatherRiskScreen(area: 'Velachery')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('DRIVE RISK · ${r.s('destination', 'Velachery').toUpperCase()} · 1 H', style: eyebrow(context), maxLines: 1, overflow: TextOverflow.ellipsis)),
          Tag(level, color: c, icon: level == 'Low' ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Icon(rain ? Icons.thunderstorm_outlined : Icons.wb_sunny_outlined, size: 30, color: c),
          const SizedBox(width: 12),
          Text('${w.d('tempC').round()}°', style: mono(size: 30, weight: FontWeight.w500, letterSpacing: -1)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.s('condition'), style: const TextStyle(fontWeight: FontWeight.w500)),
              Text('Range −${r.i('rangeImpactPct')}% · flood ${(r.d('floodRisk') * 100).round()}%', style: mono(size: 11.5, color: Theme.of(context).hintColor)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
        ]),
        if (r.s('verdict').isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(r.s('verdict'), style: TextStyle(fontSize: 13, height: 1.35, color: Theme.of(context).hintColor), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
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
            Text('${soc.round()}%', style: mono(size: 44, weight: FontWeight.w500, letterSpacing: -1.5)),
            Slider(value: soc, min: 1, max: 100, divisions: 99, onChanged: (x) => set(() => soc = x)),
            Text('Enter what your dashboard shows. Phase 2 reads it from the car.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor), textAlign: TextAlign.center),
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
