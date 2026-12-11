import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'station.dart';

/// Cost and time for each [step]% of battery, derived from a session estimate.
(double cost, int minutes) perStep(J est, [int step = 10]) {
  final span = (est.i('targetSoc') - est.i('startSoc')).clamp(1, 100);
  return (est.d('energyCost') * 1.18 / span * step, (est.d('minutes') / span * step).round());
}

// =====================================================================
// FR09 Smart charger selection + FR05 cost comparison + FR18 green charging
// =====================================================================
class RecommendScreen extends StatelessWidget {
  final String? sortBy;
  final int tab;
  const RecommendScreen({super.key, this.sortBy, this.tab = 0});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: tab,
        child: Scaffold(
          appBar: AppBar(title: const Text('Smart pick'), bottom: const TabBar(tabs: [Tab(text: 'Best charger'), Tab(text: 'Cost per 10%')])),
          body: TabBarView(children: [_BestPick(sortBy: sortBy), const _CostPerStep()]),
        ),
      );
}

/// Opens Smart pick on the cost comparison tab.
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});
  @override
  Widget build(BuildContext context) => const RecommendScreen(tab: 1);
}

class _BestPick extends StatefulWidget {
  final String? sortBy;
  const _BestPick({this.sortBy});
  @override
  State<_BestPick> createState() => _BestPickState();
}

class _BestPickState extends State<_BestPick> {
  String? sortBy;

  @override
  void initState() {
    super.initState();
    sortBy = widget.sortBy;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Column(children: [
      SizedBox(
        height: 56,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 10, 16, 4), children: [
          for (final s in [(null, 'Best match', Icons.auto_awesome_rounded), ('cost', 'Cheapest', Icons.currency_rupee_rounded), ('time', 'Fastest', Icons.bolt_rounded), ('green', 'Greenest', Icons.eco_rounded), ('distance', 'Nearest', Icons.near_me_rounded)])
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(avatar: Icon(s.$3, size: 17), showCheckmark: false, label: Text(s.$2), selected: sortBy == s.$1, onSelected: (_) => setState(() => sortBy = s.$1))),
        ]),
      ),
      Expanded(
        child: AsyncView<J>(
          key: ValueKey(sortBy),
          load: () => app.api.post('/recommendations', {...app.loc, 'radiusKm': 15, 'sortBy': sortBy}),
          builder: (c, d, reload) {
            final res = d.l('results');
            if (res.isEmpty) return const EmptyBox(icon: Icons.search_off_rounded, title: 'No compatible chargers nearby');
            final v = d.m('vehicle');
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: res.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (c, i) {
                if (i == 0) {
                  return Text(sortBy == 'green'
                      ? 'Stations powered by solar or wind come first.'
                      : 'For your ${v.s('model')} at ${v.i('soc')}%. Ranked on cost, time, reliability, battery wear and green energy.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5));
                }
                return _card(context, res[i - 1], i == 1);
              },
            );
          },
        ),
      ),
    ]);
  }

  Widget _card(BuildContext context, J r, bool top) {
    final s = r.m('station');
    final (cost, minutes) = perStep(r.m('estimate'));
    final green = s.mo('renewable');
    return Panel(
      onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (top) const Padding(padding: EdgeInsets.only(bottom: 6), child: LimeBadge('Top pick')),
            Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${s.s('area')} · ${s.s('providerName')} · ${km(r.d('distanceKm'))}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(inr(cost), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text('per 10%', style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
          ]),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          _stat(context, 'Drive', mins(r.i('driveMin'))),
          _stat(context, 'Wait', r.m('wait').i('minutes') == 0 ? 'None' : mins(r.m('wait').i('minutes'))),
          _stat(context, '10% in', mins(minutes)),
          _stat(context, 'Score', '${r.i('score')}'),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Tag('${r.m('charger').s('connector')} ${r.m('charger').d('powerKw')} kW', color: kInfo),
          ReliabilityBadge(r.m('reliability')),
          if (green != null) Tag('${green.i('solarPct')}% green', color: kBrand, icon: Icons.eco_rounded),
        ]),
        const SizedBox(height: 8),
        for (final reason in r.ls('reasons').take(2)) Text('✓ $reason', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => openNavigation(s.d('lat'), s.d('lng')), icon: const Icon(Icons.navigation_rounded, size: 18), label: const Text('Navigate'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => push(context, BookingCreateScreen(stationId: s.s('id'), chargerId: r.s('chargerId'))), icon: const Icon(Icons.event_available_rounded, size: 18), label: const Text('Reserve'))),
        ]),
      ]),
    );
  }

  Widget _stat(BuildContext context, String l, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

/// FR05: cost and time for every 10% of *your* battery at each station.
/// Drivers rarely know whether they will stop at 70% or 90%, so we compare per unit of battery instead of a fixed range.
class _CostPerStep extends StatefulWidget {
  const _CostPerStep();
  @override
  State<_CostPerStep> createState() => _CostPerStepState();
}

class _CostPerStepState extends State<_CostPerStep> {
  int step = 10;
  String type = 'all';
  bool tonight = false;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final at = tonight ? DateTime.now().copyWith(hour: 22, minute: 30).toUtc().toIso8601String() : null;
    return AsyncView<J>(
      key: ValueKey('$step$tonight'),
      load: () => app.api.get('/compare', {...app.loc, 'stepPct': step, 'at': at}),
      builder: (c, d, reload) {
        final rows = d.l('rows').where((r) => type == 'all' || r.s('chargerType') == type).toList();
        final cheap = rows.isEmpty ? null : rows.first;
        final dear = rows.isEmpty ? null : rows.last;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${d.m('vehicle').s('model')} · ${d.m('vehicle').d('batteryKwh')} kWh battery', style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 4),
            Text(perStepLabel(step, d.d('stepKwh')), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.4)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, children: [
              for (final x in [10, 20, 30, 50]) ChoiceChip(label: Text('$x%'), selected: step == x, onSelected: (_) => setState(() => step = x)),
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: tonight, onChanged: (v) => setState(() => tonight = v), title: const Text('Charging tonight at 10:30 PM'), subtitle: const Text('Shows off-peak prices')),
          ])),
          if (cheap != null && dear != null && cheap != dear) ...[
            const SizedBox(height: 10),
            Panel(color: kLime.withValues(alpha: .18), child: Text('Cheapest: ${cheap.s('name')} at ${inr(cheap.d('stepCost'))} for $step%. You save ${inr(dear.d('stepCost') - cheap.d('stepCost'))} over the costliest nearby.', style: const TextStyle(fontWeight: FontWeight.w600))),
          ],
          const SizedBox(height: 12),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'all', label: Text('All')), ButtonSegment(value: 'DC', label: Text('DC fast')), ButtonSegment(value: 'AC', label: Text('AC'))], selected: {type}, onSelectionChanged: (s) => setState(() => type = s.first)),
          const SizedBox(height: 10),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                onTap: () => push(context, StationDetailScreen(stationId: r.s('stationId'))),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.s('name'), style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${r.s('providerName')} · ${r.s('chargerType')} ${r.d('powerKw')} kW · ${km(r.d('distanceKm'))}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                    const SizedBox(height: 2),
                    Text('₹${r.d('ratePerKwh')}/kWh + GST${r.d('sessionFee') > 0 ? ' · + ${inr(r.d('sessionFee'))} per visit' : ''}${r.b('offPeak') ? ' · off-peak' : ''}', style: const TextStyle(fontSize: 11.5)),
                  ])),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(inr(r.d('stepCost')), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: r == rows.first ? kBrand : null)),
                    Text(mins(r.i('stepMinutes')), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                  ]),
                ]),
              ),
            ),
          Text('Energy price includes 18% GST. The per-visit service or parking fee is shown separately because it is paid once, however much you charge.', style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
        ]);
      },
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
                  FilledButton.icon(onPressed: () => push(context, StationDetailScreen(stationId: q.s('stationId'))), icon: const Icon(Icons.navigation_rounded), label: const Text('Go to the station')),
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
