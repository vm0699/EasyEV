import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'charging.dart';
import 'station.dart';

// =====================================================================
// FR09 Smart charger selection (multi-criteria)
// =====================================================================
class RecommendScreen extends StatefulWidget {
  const RecommendScreen({super.key});
  @override
  State<RecommendScreen> createState() => _RecommendScreenState();
}

class _RecommendScreenState extends State<RecommendScreen> {
  late Map<String, double> w;
  double radius = 15;
  String? sortBy;
  int version = 0;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppState>().user?.m('prefs') ?? {};
    w = {for (final k in ['cost', 'time', 'reliability', 'battery', 'green']) k: p.d(k, 2)};
  }


  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Smart charger pick')),
      body: Column(children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final s in [(null, 'Best match'), ('cost', 'Cheapest'), ('time', 'Fastest'), ('distance', 'Nearest')])
              Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(s.$2), selected: sortBy == s.$1, onSelected: (_) => setState(() { sortBy = s.$1; version++; }))),
          ]),
        ),
        Expanded(
          child: AsyncView<J>(
            key: ValueKey(version),
            load: () => app.api.post('/recommendations', {...app.loc, 'prefs': w.map((k, v) => MapEntry(k, v.round())), 'radiusKm': radius.round(), 'sortBy': sortBy}),
            builder: (c, d, reload) {
              final res = d.l('results');
              if (res.isEmpty) return const EmptyBox(icon: Icons.search_off_rounded, title: 'No compatible chargers in range', subtitle: 'Increase the search radius.');
              final v = d.m('vehicle');
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: res.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (c, i) {
                  if (i == 0) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('For your ${v.s('model')} at ${v.i('soc')}% → ${app.user?.m('prefs').i('dailyTargetSoc', 80) ?? 80}%. Simple ranking on cost, time, reliability, battery wear and green energy (equal weights).', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
                      const Phase2Note('Personal priority weights, learned preferences and ML wait-time prediction come in Phase 2.'),
                    ]);
                  }
                  final r = res[i - 1];
                  final s = r.m('station');
                  final e = r.m('estimate');
                  return Panel(
                    onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        ScoreRing(value: r.d('score') / 100, center: '${r.i('score')}', size: 52, color: i == 1 ? kBrand : kInfo),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Flexible(child: Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis)), if (i == 1) const Padding(padding: EdgeInsets.only(left: 6), child: Tag('Top pick', color: kBrand))]),
                          Text('${s.s('area')} · ${s.s('providerName')} · ${km(r.d('distanceKm'))}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                        ])),
                        Text(inr(e.d('total')), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        _seg('Drive', r.i('driveMin'), kInfo),
                        _seg('Wait', r.m('wait').i('minutes'), kWarn),
                        _seg('Charge', e.i('minutes'), kBrand),
                        const SizedBox(width: 8),
                        Text('= ${mins(r.i('totalMin'))}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        Tag('${r.m('charger').s('connector')} ${r.m('charger').d('powerKw')} kW', color: kInfo),
                        ReliabilityBadge(r.m('reliability')),
                        Tag('Wear ${inr(e.d('batteryWearCost'))}', color: e.d('batteryStress') > 1.2 ? kWarn : kBrand, icon: Icons.battery_std_rounded),
                      ]),
                      const SizedBox(height: 8),
                      for (final reason in r.ls('reasons')) Text('✓ $reason', style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: OutlinedButton(onPressed: () => openNavigation(s.d('lat'), s.d('lng')), child: const Text('Navigate'))),
                        const SizedBox(width: 8),
                        Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => push(context, StartChargingScreen(stationId: s.s('id'), chargerId: r.s('chargerId'))), child: const Text('Charge here'))),
                      ]),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _seg(String l, int m, Color c) => Expanded(
        flex: (m + 4).clamp(4, 120),
        child: Container(
          margin: const EdgeInsets.only(right: 2),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(6)),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(' $l ${m}m ', style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700))),
        ),
      );
}

// =====================================================================
// FR05 Charging cost comparison
// =====================================================================
class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});
  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  double start = 20, target = 80;
  String type = 'all';
  bool tonight = false;
  int version = 0;

  @override
  void initState() {
    super.initState();
    start = (context.read<AppState>().activeVehicle?.d('soc') ?? 20).clamp(1, 75);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final at = tonight ? DateTime.now().copyWith(hour: 22, minute: 30).toUtc().toIso8601String() : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Compare charging cost')),
      body: AsyncView<J>(
        key: ValueKey('$version$tonight'),
        load: () => app.api.get('/compare', {...app.loc, 'startSoc': start.round(), 'targetSoc': target.round(), 'at': at}),
        builder: (c, d, reload) {
          final rows = d.l('rows').where((r) => type == 'all' || r.s('chargerType') == type).toList();
          final cheap = d.mo('cheapest');
          final dear = d.mo('priciest');
          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(child: Column(children: [
              SocSlider(label: 'From', value: start, min: 1, max: 90, onChanged: (x) => setState(() { start = x; if (target <= x) target = x + 5; })),
              SocSlider(label: 'To', value: target, min: (start + 1).clamp(2, 100), max: 100, onChanged: (x) => setState(() => target = x)),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: tonight, onChanged: (v) => setState(() => tonight = v), title: const Text('Charge tonight at 10:30 PM'), subtitle: const Text('Shows off-peak pricing')),
              Align(alignment: Alignment.centerRight, child: FilledButton.tonal(onPressed: () => setState(() => version++), child: const Text('Compare'))),
            ])),
            if (cheap != null && dear != null) ...[
              const SizedBox(height: 12),
              Panel(
                color: kBrand.withValues(alpha: .09),
                child: Text('Cheapest: ${cheap.s('name')} at ${inr(cheap.d('total'))}. Costliest nearby: ${inr(dear.d('total'))}. You save ${inr(dear.d('total') - cheap.d('total'))} by choosing well.', style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
            const SectionHeader('Cheapest per network (unified view)'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in d.l('byProvider'))
                  Container(
                    width: 150,
                    margin: const EdgeInsets.only(right: 8),
                    child: Panel(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.s('providerName'), style: TextStyle(fontWeight: FontWeight.w800, color: hexColor(p.s('providerColor')))),
                      Text(inr(p.d('total')), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Text('${p.s('chargerType')} · ₹${p.d('ratePerKwh')}/kWh', style: const TextStyle(fontSize: 11)),
                    ])),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            SegmentedButton<String>(segments: const [ButtonSegment(value: 'all', label: Text('All')), ButtonSegment(value: 'DC', label: Text('DC fast')), ButtonSegment(value: 'AC', label: Text('AC'))], selected: {type}, onSelectionChanged: (s) => setState(() => type = s.first)),
            const SizedBox(height: 10),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  onTap: () => push(context, StationDetailScreen(stationId: r.s('stationId'))),
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.s('name'), style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('${r.s('providerName')} · ${r.s('chargerType')} ${r.d('powerKw')} kW · ${km(r.d('distanceKm'))}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                      Text('${r.d('energyKwh')} kWh × ₹${r.d('ratePerKwh')} + fees ${inr(r.d('serviceFee') + r.d('parkingFee'))} + GST ${inr(r.d('gst'))} · ${mins(r.i('minutes'))}', style: const TextStyle(fontSize: 11.5)),
                    ])),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(inr(r.d('total')), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: r == rows.first ? kBrand : null)),
                      if (r.b('offPeak')) const Tag('Off-peak', color: kAccent),
                    ]),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// =====================================================================
// FR10 Smart queue
// =====================================================================
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Smart queue')),
      body: AsyncView<J>(
        load: () => app.api.get('/queue'),
        poll: const Duration(seconds: 5),
        builder: (c, d, reload) {
          final list = d.l('entries');
          if (list.isEmpty) return const EmptyBox(icon: Icons.groups_2_outlined, title: 'You are not in any queue', subtitle: 'Join from a busy station; we\'ll predict your wait and notify you when a charger frees up.');
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final q in list)
              Panel(child: Column(children: [
                Text(q.s('stationName'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                if (q.s('status') == 'ready') ...[
                  const Icon(Icons.check_circle_rounded, color: kBrand, size: 64),
                  const Text('Your charger is free!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const Text('Held for you for 10 minutes'),
                  const SizedBox(height: 14),
                  FilledButton.icon(onPressed: () => push(context, StartChargingScreen(stationId: q.s('stationId'), chargerId: q['heldChargerId'] as String?)), icon: const Icon(Icons.bolt_rounded), label: const Text('Start charging')),
                ] else ...[
                  ScoreRing(value: 1 / (q.i('position') + 1), center: '#${q.i('position')}', sub: 'in queue', size: 110, color: kWarn),
                  const SizedBox(height: 14),
                  Text('Estimated wait ~${q.i('estWaitMin')} min', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text('${q.s('connector')} · ${q.i('freeChargers')} free right now · joined ${ago(q.s('joinedAt'))}', style: TextStyle(color: Theme.of(context).hintColor)),
                  const SizedBox(height: 6),
                  Text('Prediction uses live charger status, queue length and average session time.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                ],
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => push(context, StationDetailScreen(stationId: q.s('stationId'))), child: const Text('Station'))),
                  const SizedBox(width: 8),
                  Expanded(child: BusyButton('Leave queue', outlined: true, onPressed: () async { await app.api.delete('/queue/${q.s('id')}'); await reload(); })),
                ]),
              ])),
          ]);
        },
      ),
    );
  }
}

// =====================================================================
// FR11 Battery-friendly charging + battery lifetime cost
// =====================================================================
class BatteryScreen extends StatefulWidget {
  const BatteryScreen({super.key});
  @override
  State<BatteryScreen> createState() => _BatteryScreenState();
}

class _BatteryScreenState extends State<BatteryScreen> {
  double start = 25, target = 100, power = 60;
  bool trip = false;
  int version = 0;

  @override
  void initState() {
    super.initState();
    final v = context.read<AppState>().activeVehicle;
    start = (v?.d('soc') ?? 25).clamp(1, 95);
    power = (v?.d('maxDcKw') ?? 0) > 0 ? v!.d('maxDcKw').clamp(3.3, 150) : (v?.d('maxAcKw') ?? 7.2);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final v = app.activeVehicle;
    if (v == null) return Scaffold(appBar: AppBar(title: const Text('Battery care')), body: const EmptyBox(icon: Icons.directions_car_outlined, title: 'Add your EV first'));
    final maxP = (v.d('maxDcKw') > 0 ? v.d('maxDcKw') : v.d('maxAcKw')).clamp(3.3, 250).toDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('Battery care')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(child: Column(children: [
          SocSlider(label: 'Battery now', value: start, min: 1, max: 95, onChanged: (x) => setState(() => start = x)),
          SocSlider(label: 'I want to charge to', value: target, min: (start + 1).clamp(2, 100), max: 100, onChanged: (x) => setState(() => target = x)),
          Row(children: [const Text('Charger power', style: TextStyle(fontWeight: FontWeight.w600)), Expanded(child: Slider(value: power.clamp(3.3, maxP), min: 3.3, max: maxP, onChanged: (x) => setState(() => power = x))), Text('${power.round()} kW', style: const TextStyle(fontWeight: FontWeight.w800))]),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: trip, onChanged: (x) => setState(() => trip = x), title: const Text('Long trip tomorrow')),
          Align(alignment: Alignment.centerRight, child: FilledButton.tonal(onPressed: () => setState(() => version++), child: const Text('Get advice'))),
        ])),
        AsyncView<J>(
          key: ValueKey(version),
          load: () async => (await app.api.post('/battery/advice', {...app.loc, 'startSoc': start.round(), 'targetSoc': target.round(), 'chargerPowerKw': power, 'tripTomorrow': trip})).m('advice'),
          builder: (c, a, reload) {
            final rec = a.m('recommended');
            final req = a.m('requested');
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 14),
              const SectionHeader('Recommended for this session'),
              Row(children: [
                Expanded(child: _plan('Battery-friendly', rec, kBrand, true)),
                const SizedBox(width: 10),
                Expanded(child: _plan('Your plan', req, kWarn, false)),
              ]),
              const SizedBox(height: 12),
              Panel(
                color: kBrand.withValues(alpha: .09),
                child: Row(children: [
                  const Icon(Icons.savings_rounded, color: kBrand, size: 32),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Following this saves about ${inr(a.d('perSessionSaving'))} of battery wear this session.', style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
              const SectionHeader('Tips'),
              for (final t in a.ls('tips')) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.tips_and_updates_outlined, size: 18, color: kAccent), const SizedBox(width: 8), Expanded(child: Text(t))])),
              const SizedBox(height: 6),
              Text('Simple estimate: share of a full cycle × pack value ÷ cycle life × stress (charging speed, high SOC and heat).', style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
              const Phase2Note('Live battery health (SOH) from your car, charging-history analysis and an OEM-validated lifetime-cost model come in Phase 2.'),
            ]);
          },
        ),
      ]),
    );
  }

  Widget _plan(String title, J p, Color c, bool good) => Panel(
        color: c.withValues(alpha: .07),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(good ? Icons.thumb_up_alt_rounded : Icons.person_rounded, size: 16, color: c), const SizedBox(width: 6), Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: c))]),
          const SizedBox(height: 8),
          Text('${p.i('targetSoc')}%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          Text('at ≤ ${p.d('powerKw')} kW', style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(p.has('minutes') ? mins(p.i('minutes')) : '—', style: TextStyle(color: Theme.of(context).hintColor)),
          const Divider(),
          Text('Wear ${inr(p.d('wearCost'))}', style: TextStyle(fontWeight: FontWeight.w800, color: c)),
        ]),
      );
}

// =====================================================================
// FR12 Climate-aware charging
// =====================================================================
class ClimateScreen extends StatelessWidget {
  const ClimateScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Climate-aware charging')),
      body: AsyncView<J>(
        load: () => app.api.get('/climate', app.loc),
        builder: (c, d, reload) {
          final now = d.m('now');
          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(child: Row(children: [
              Icon(now.d('rainMm') > 1 ? Icons.thunderstorm_rounded : now.d('tempC') >= 33 ? Icons.wb_sunny_rounded : Icons.cloud_rounded, size: 54, color: kAccent),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${now.d('tempC')}°C', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                Text('${now.s('condition')} · feels ${now.d('feelsLikeC')}°C · humidity ${now.i('humidity')}%', style: TextStyle(color: Theme.of(context).hintColor)),
              ])),
            ])),
            const SizedBox(height: 4),
            const SectionHeader('Recommendations'),
            for (final t in d.ls('tips')) Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [const Icon(Icons.thermostat_rounded, color: kAccent), const SizedBox(width: 10), Expanded(child: Text(t))]))),
            const Phase2Note('Hourly forecast, live weather API and automatic charging-speed limits for heat come in Phase 2.'),
            if (d.b('preferCovered')) ...[
              const SectionHeader('Covered / shaded stations near you'),
              for (final s in d.l('coveredStations')) Padding(padding: const EdgeInsets.only(bottom: 8), child: StationTile(s, onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))))),
            ],
          ]);
        },
      ),
    );
  }
}

// =====================================================================
// FR14 Budget optimisation
// =====================================================================
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Charging budget')),
      body: AsyncView<J>(
        load: () => app.api.get('/budget'),
        builder: (c, b, reload) {
          Widget bar(String label, String key, String limitKey) {
            final spent = b.m('spent').d(key);
            final lim = b.m('budget').d(limitKey);
            final st = b.m('status').s(key);
            final col = st == 'over' ? kDanger : st == 'warning' ? kWarn : kBrand;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Text(label, style: const TextStyle(fontWeight: FontWeight.w700)), const Spacer(), Text('${inr(spent)} / ${lim == 0 ? 'no limit' : inr(lim)}', style: TextStyle(fontWeight: FontWeight.w800, color: col))]),
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: lim == 0 ? 0 : (spent / lim).clamp(0, 1), minHeight: 10, color: col, backgroundColor: col.withValues(alpha: .14))),
              ]),
            );
          }

          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(child: Column(children: [
              bar('Today', 'today', 'daily'),
              bar('This week', 'week', 'weekly'),
              bar('This month', 'month', 'monthly'),
              KV('Alert me at', '${b.m('budget').i('alertPct')}% of limit'),
              const SizedBox(height: 6),
              OutlinedButton.icon(onPressed: () => _edit(context, b.m('budget'), reload), icon: const Icon(Icons.edit_rounded), label: const Text('Edit budget')),
            ])),
            const SectionHeader('Ways to save'),
            for (final t in b.ls('tips')) Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [const Icon(Icons.lightbulb_outline_rounded, color: kAccent), const SizedBox(width: 10), Expanded(child: Text(t))]))),
            OutlinedButton.icon(onPressed: () => push(context, const CompareScreen()), icon: const Icon(Icons.compare_arrows_rounded), label: const Text('Find cheaper charging')),
            const Phase2Note('Spend forecasts, daily trends, category breakdown and hard spending caps on payments come in Phase 2.'),
          ]);
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, J b, Future<void> Function() reload) async {
    final d = TextEditingController(text: b.i('daily').toString());
    final w = TextEditingController(text: b.i('weekly').toString());
    final m = TextEditingController(text: b.i('monthly').toString());
    double alert = b.d('alertPct', 80);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Set your budget', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: d, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Daily limit', prefixText: '₹ ')),
            const SizedBox(height: 10),
            TextField(controller: w, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Weekly limit', prefixText: '₹ ')),
            const SizedBox(height: 10),
            TextField(controller: m, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly limit', prefixText: '₹ ')),
            const SizedBox(height: 10),
            Text('Alert at ${alert.round()}% of a limit'),
            Slider(value: alert, min: 50, max: 100, divisions: 10, onChanged: (x) => set(() => alert = x)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
          ]),
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await guard(context, () async {
        await context.read<AppState>().api.put('/budget', {'daily': int.tryParse(d.text) ?? 0, 'weekly': int.tryParse(w.text) ?? 0, 'monthly': int.tryParse(m.text) ?? 0, 'alertPct': alert.round()});
        await reload();
      });
    }
  }
}
