import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'charge_log.dart';
import 'smart.dart';

/// FR08 history + FR14 budget in one place: what you charged and what you spent.
class SpendingScreen extends StatelessWidget {
  final int tab;
  const SpendingScreen({super.key, this.tab = 0});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: tab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Spending'),
            actions: [IconButton(tooltip: 'Log a charge', onPressed: () => push(context, const LogChargeScreen()), icon: const Icon(Icons.add_rounded))],
            bottom: const TabBar(tabs: [Tab(text: 'History'), Tab(text: 'Budget')]),
          ),
          body: const TabBarView(children: [_HistoryView(), _BudgetView()]),
        ),
      );
}

/// Kept for links from notifications and older routes.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});
  @override
  Widget build(BuildContext context) => const SpendingScreen();
}

class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});
  @override
  Widget build(BuildContext context) => const SpendingScreen(tab: 1);
}

class _HistoryView extends StatefulWidget {
  const _HistoryView();
  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  String period = 'month';
  bool showEnergy = false;
  int version = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return AsyncView<List<J>>(
      key: ValueKey('$period$version'),
      load: () async => Future.wait([app.api.get('/history/stats', {'period': period}), app.api.get('/sessions')]),
      builder: (c, d, reload) {
        final st = d[0];
        final sessions = d[1].l('sessions');
        final buckets = st.l('buckets');
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'week', label: Text('Week')), ButtonSegment(value: 'month', label: Text('Month')), ButtonSegment(value: 'year', label: Text('Year'))],
              selected: {period},
              onSelectionChanged: (s) => setState(() => period = s.first),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.5,
              children: [
                StatTile('Charges', '${st.i('sessions')}', Icons.ev_station_rounded),
                StatTile('Energy', '${st.d('energyKwh').round()} kWh', Icons.electric_bolt_rounded, color: kInfo),
                StatTile('Spent', inr(st.d('spend')), Icons.currency_rupee_rounded, color: kBrand),
                StatTile('Avg ₹/kWh', '₹${st.d('avgCostPerKwh')}', Icons.speed_rounded, color: kAccent),
              ],
            ),
            const SizedBox(height: 12),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(showEnergy ? 'Energy (kWh)' : 'Spend (₹)', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => showEnergy = !showEnergy), child: Text(showEnergy ? 'Show spend' : 'Show energy')),
                ]),
                MiniBars(values: buckets.map((b) => showEnergy ? b.d('energy') : b.d('spend')).toList(), labels: buckets.map((b) => b.s('label')).toList(), color: showEnergy ? kInfo : kBrand),
              ]),
            ),
            SectionHeader('All charges', action: 'Log a charge', onAction: () => push(context, const LogChargeScreen()).then((_) => setState(() => version++))),
            if (sessions.isEmpty) const EmptyBox(icon: Icons.history_toggle_off_rounded, title: 'No charges yet', subtitle: 'After charging at a station, tap Log a charge.'),
            for (final s in sessions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  onTap: () => push(context, ChargeDetailScreen(session: s)),
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    IconCircle(s.s('chargerType') == 'DC' ? Icons.flash_on_rounded : Icons.power_rounded, s.s('chargerType') == 'DC' ? kInfo : kBrand),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.s('stationName', 'Charger'), style: const TextStyle(fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('${fmtDate(s.s('endedAt'))} · ${s.d('energyKwh')} kWh · ${s.i('startSoc')}% → ${s.i('endSoc')}%', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                    ])),
                    Text(inr(s.d('total')), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            const Phase2Note('Automatic charge records from operators, CO₂ and petrol savings, monthly reports and PDF/CSV export come in Phase 2.'),
          ]),
        );
      },
    );
  }
}

class _BudgetView extends StatelessWidget {
  const _BudgetView();
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return AsyncView<J>(
      load: () => app.api.get('/budget'),
      builder: (c, b, reload) {
        final set = b.m('budget').d('daily') + b.m('budget').d('weekly') + b.m('budget').d('monthly') > 0;
        Widget bar(String label, String key, String limitKey) {
          final spent = b.m('spent').d(key);
          final lim = b.m('budget').d(limitKey);
          final st = b.m('status').s(key);
          final col = st == 'over' ? kDanger : st == 'warning' ? kWarn : kBrand;
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Text(label, style: const TextStyle(fontWeight: FontWeight.w500)), const Spacer(), Text('${inr(spent)} / ${lim == 0 ? 'no limit' : inr(lim)}', style: TextStyle(fontWeight: FontWeight.w600, color: lim == 0 ? null : col))]),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: lim == 0 ? 0 : (spent / lim).clamp(0, 1), minHeight: 8, color: col, backgroundColor: col.withValues(alpha: .14))),
            ]),
          );
        }

        return ListView(padding: const EdgeInsets.all(16), children: [
          if (!set)
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Set a charging budget', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Enter how much you want to spend on charging each day, week or month. EasyEV alerts you before you cross it.', style: TextStyle(color: Theme.of(context).hintColor)),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: () => _edit(context, b.m('budget'), reload), icon: const Icon(Icons.edit_rounded), label: const Text('Enter my budget')),
            ]))
          else
            Panel(child: Column(children: [
              bar('Today', 'today', 'daily'),
              bar('This week', 'week', 'weekly'),
              bar('This month', 'month', 'monthly'),
              KV('Alert me at', '${b.m('budget').i('alertPct')}% of a limit'),
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => _edit(context, b.m('budget'), reload), icon: const Icon(Icons.edit_rounded), label: const Text('Change budget'))),
            ])),
          const SectionHeader('Ways to save'),
          for (final t in b.ls('tips')) Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [const Icon(Icons.lightbulb_outline_rounded, color: kAccent), const SizedBox(width: 10), Expanded(child: Text(t))]))),
          OutlinedButton.icon(onPressed: () => push(context, const CompareScreen()), icon: const Icon(Icons.compare_arrows_rounded), label: const Text('Compare cost per 10%')),
          const Phase2Note('Spend forecasts, trends and hard spending caps on payments come in Phase 2.'),
        ]);
      },
    );
  }

  Future<void> _edit(BuildContext context, J b, Future<void> Function() reload) async {
    String t(String k) => b.i(k) == 0 ? '' : b.i(k).toString();
    final d = TextEditingController(text: t('daily'));
    final w = TextEditingController(text: t('weekly'));
    final m = TextEditingController(text: t('monthly'));
    double alert = b.d('alertPct', 80);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Your charging budget', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Leave a box empty for no limit.', style: TextStyle(color: Theme.of(c).hintColor)),
            const SizedBox(height: 12),
            TextField(controller: m, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly budget', prefixText: '₹ ')),
            const SizedBox(height: 10),
            TextField(controller: w, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Weekly budget', prefixText: '₹ ')),
            const SizedBox(height: 10),
            TextField(controller: d, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Daily budget', prefixText: '₹ ')),
            const SizedBox(height: 10),
            Text('Alert me at ${alert.round()}% of a limit'),
            Slider(value: alert, min: 50, max: 100, divisions: 10, onChanged: (x) => set(() => alert = x)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save budget')),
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
