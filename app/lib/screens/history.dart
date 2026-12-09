import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'charging.dart';

/// FR08 charging history: energy, duration and expenditure.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String period = 'month';
  bool showEnergy = false;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Charging history')),
      body: AsyncView<List<J>>(
        key: ValueKey(period),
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
                  StatTile('Sessions', '${st.i('sessions')}', Icons.ev_station_rounded),
                  StatTile('Energy', '${st.d('energyKwh').round()} kWh', Icons.electric_bolt_rounded, color: kInfo),
                  StatTile('Spent', inr(st.d('spend')), Icons.currency_rupee_rounded, color: kPurple),
                  StatTile('Avg ₹/kWh', '₹${st.d('avgCostPerKwh')}', Icons.speed_rounded, color: kAccent),
                ],
              ),
              const SizedBox(height: 14),
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(showEnergy ? 'Energy (kWh)' : 'Spend (₹)', style: const TextStyle(fontWeight: FontWeight.w800)),
                    const Spacer(),
                    TextButton(onPressed: () => setState(() => showEnergy = !showEnergy), child: Text(showEnergy ? 'Show spend' : 'Show energy')),
                  ]),
                  MiniBars(values: buckets.map((b) => showEnergy ? b.d('energy') : b.d('spend')).toList(), labels: buckets.map((b) => b.s('label')).toList(), color: showEnergy ? kInfo : kPurple),
                ]),
              ),
              const Phase2Note('CO₂ and petrol savings, monthly reports, PDF/CSV export and station insights come in Phase 2.'),
              const SectionHeader('All sessions'),
              if (sessions.isEmpty) const EmptyBox(icon: Icons.history_toggle_off_rounded, title: 'No charging sessions yet'),
              for (final s in sessions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    onTap: () => push(context, SessionSummaryScreen(session: s)),
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      IconCircle(s.s('chargerType') == 'DC' ? Icons.flash_on_rounded : Icons.power_rounded, s.s('chargerType') == 'DC' ? kInfo : kBrand),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.s('stationName'), style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text('${fmtDate(s.s('endedAt'))} · ${s.d('energyKwh')} kWh · ${mins(s.i('minutes'))}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                        Text('${s.i('startSoc')}% → ${s.i('endSoc')}%', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                      ])),
                      Text(inr(s.d('total')), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}
