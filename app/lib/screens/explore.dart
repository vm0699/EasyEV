import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'station.dart';

/// FR17 Activity-based charging.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String type = 'mall';
  int duration = 90;
  static const types = {'mall': ('Shopping', Icons.local_mall_rounded), 'restaurant': ('Dining', Icons.restaurant_rounded), 'cafe': ('Café', Icons.local_cafe_rounded), 'workplace': ('At work', Icons.business_center_rounded), 'hotel': ('Hotel stay', Icons.hotel_rounded), 'park': ('Park / walk', Icons.park_rounded)};

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Charge while you…')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
            for (final t in types.entries) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(avatar: Icon(t.value.$2, size: 18), label: Text(t.value.$1), selected: type == t.key, onSelected: (_) => setState(() => type = t.key))),
          ]),
        ),
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), children: [
            for (final m in [30, 60, 90, 120, 180, 480]) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(m == 480 ? 'Workday' : mins(m)), selected: duration == m, onSelected: (_) => setState(() => duration = m))),
          ]),
        ),
        Expanded(
          child: AsyncView<J>(
            key: ValueKey('$type$duration'),
            load: () => app.api.get('/activity', {...app.loc, 'type': type, 'durationMin': duration}),
            builder: (c, d, reload) {
              final list = d.l('results');
              if (list.isEmpty) return const EmptyBox(icon: Icons.search_off_rounded, title: 'No stations with this activity nearby');
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text('Your EV is at ${d.i('vehicleSoc')}%. Here is what you gain while you ${types[type]!.$1.toLowerCase()} for ${mins(duration)}:', style: TextStyle(color: Theme.of(context).hintColor)),
                const SizedBox(height: 10),
                for (final r in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(children: [
                      StationTile(r.m('station'), onTap: () => push(context, StationDetailScreen(stationId: r.m('station').s('id')))),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: kBrand.withValues(alpha: .09), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14))),
                        child: Row(children: [
                          const Icon(Icons.trending_up_rounded, color: kBrand),
                          const SizedBox(width: 8),
                          Expanded(child: Text('+${r.i('gainPct')}% → ${r.i('socAfter')}% · ~${r.i('rangeAddedKm')} km added', style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text(inr(r.d('cost')), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ]),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

/// FR18 Renewable-energy charging.
class GreenScreen extends StatelessWidget {
  const GreenScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Green charging')),
      body: AsyncView<J>(
        load: () => app.api.get('/green', app.loc),
        builder: (c, d, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF065F46), Color(0xFF10B981)]), borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              ScoreRing(value: d.d('greenShare') / 100, center: '${d.i('greenShare')}%', sub: 'green', color: Colors.white, size: 86),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your clean energy', style: TextStyle(color: Colors.white70)),
                Text('${d.d('myGreenKwh')} of ${d.d('myTotalKwh')} kWh', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('${d.d('co2AvoidedKg')} kg CO₂ avoided ≈ ${d.i('treesEquivalent')} trees for a year', style: const TextStyle(color: Colors.white, fontSize: 12.5)),
              ])),
            ]),
          ),
          SectionHeader('${d.l('stations').length} renewable-powered stations'),
          for (final s in d.l('stations')) Padding(padding: const EdgeInsets.only(bottom: 10), child: StationTile(s, extra: s.m('renewable').s('source'), onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))))),
        ]),
      ),
    );
  }
}

/// FR21 Unified charging across providers.
class ProvidersScreen extends StatelessWidget {
  const ProvidersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('All charging networks')),
      body: AsyncView<J>(
        load: () => app.api.get('/providers'),
        builder: (c, d, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          Panel(color: kInfo.withValues(alpha: .08), child: const Text('One app, one wallet, one invoice format for every network. Link a network to see it on your map by default and pay with your EasyEV wallet. Phase 2 connects live via OCPI roaming.', style: TextStyle(fontSize: 13))),
          const SizedBox(height: 12),
          for (final p in d.l('providers'))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(child: Row(children: [
                Container(width: 46, height: 46, decoration: BoxDecoration(color: hexColor(p.s('color')).withValues(alpha: .15), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.hub_rounded, color: hexColor(p.s('color')))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(p.s('desc'), style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                  Text('${p.i('stations')} stations · ${p.i('chargers')} chargers · DC ₹${p.d('avgDcRate')} · AC ₹${p.d('avgAcRate')}', style: const TextStyle(fontSize: 12)),
                ])),
                Switch(value: p.b('linked'), onChanged: (v) => guard(context, () async { await app.api.post('/providers/${p.s('id')}/link', {'link': v}); await reload(); })),
              ])),
            ),
        ]),
      ),
    );
  }
}
