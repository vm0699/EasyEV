import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// Novelty: Drive-Window Weather Risk Forecast — "can I drive there later today?"
class WeatherRiskScreen extends StatefulWidget {
  final String? area;
  const WeatherRiskScreen({super.key, this.area});
  @override
  State<WeatherRiskScreen> createState() => _WeatherRiskScreenState();
}

class _WeatherRiskScreenState extends State<WeatherRiskScreen> {
  List<J> places = [];
  String dest = 'Velachery';
  int departIn = 0; // hours from now
  J? result;
  bool loading = false;
  String? error;
  static const areas = ['Velachery', 'Pallikaranai', 'T. Nagar', 'Medavakkam', 'Tambaram', 'Adyar', 'Sholinganallur', 'Guindy', 'Anna Nagar', 'Porur'];

  @override
  void initState() {
    super.initState();
    dest = widget.area ?? 'Velachery';
    context.read<AppState>().api.get('/places').then((r) => setState(() => places = r.l('places'))).catchError((_) {});
    _check();
  }

  Future<void> _check() async {
    final app = context.read<AppState>();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final place = places.where((p) => p.s('name') == dest).firstOrNull;
      final body = <String, dynamic>{...app.loc, 'departAt': DateTime.now().add(Duration(hours: departIn)).toUtc().toIso8601String()};
      if (areas.contains(dest) || place == null) {
        body['area'] = dest;
      } else {
        body['destination'] = {'name': place.s('name'), 'lat': place.d('lat'), 'lng': place.d('lng')};
      }
      final r = await app.api.post('/weather/drive-risk', body);
      setState(() {
        result = r;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = '$e';
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = {...areas, ...places.where((p) => p.s('region') != 'Chennai').map((p) => p.s('name'))}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Drive-window weather risk')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Where are you driving?', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: options.contains(dest) ? dest : null,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.place_rounded)),
          items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
          onChanged: (v) => setState(() => dest = v!),
        ),
        const SizedBox(height: 12),
        const Text('When do you leave?', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in [0, 1, 2, 3, 5, 8, 10, 12])
            ChoiceChip(label: Text(h == 0 ? 'Now' : 'In $h h (${fmtTime(DateTime.now().add(Duration(hours: h)).toIso8601String())})'), selected: departIn == h, onSelected: (_) => setState(() => departIn = h)),
        ]),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: loading ? null : _check, icon: const Icon(Icons.radar_rounded), label: Text(loading ? 'Checking…' : 'Check drive risk')),
        if (error != null) ErrorBox(message: error!, onRetry: _check),
        if (result != null) ..._result(result!),
      ]),
    );
  }

  List<Widget> _result(J r) {
    final c = threatColor(r.s('level'));
    return [
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(r.b('canDrive') ? Icons.check_circle_rounded : Icons.warning_rounded, color: Colors.white, size: 30),
            const SizedBox(width: 10),
            Expanded(child: Text('${r.s('level')} risk · ${r.s('destination')}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
            Text('${r.i('score')}/100', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          Text(r.s('verdict'), style: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.35)),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: StatTile('Range impact', '−${r.i('rangeImpactPct')}%', Icons.battery_alert_rounded, color: kWarn)),
        const SizedBox(width: 8),
        Expanded(child: StatTile('Your range', r.has('estimatedRangeKm') ? '${r.i('estimatedRangeKm')} km' : '—', Icons.route_rounded, color: kInfo)),
        const SizedBox(width: 8),
        Expanded(child: StatTile('Flood risk', '${(r.d('floodRisk') * 100).round()}%', Icons.water_rounded, color: const Color(0xFF0891B2))),
      ]),
      for (final a in r.l('alerts')) ...[
        const SizedBox(height: 12),
        Panel(color: const Color(0xFFEA580C).withValues(alpha: .1), child: Row(children: [const Icon(Icons.campaign_rounded, color: Color(0xFFEA580C)), const SizedBox(width: 10), Expanded(child: Text('${a.s('title')}\n${a.s('body')}', style: const TextStyle(fontWeight: FontWeight.w600)))])),
      ],
      const SectionHeader('Safe windows (next 24 h)'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final w in r.l('safeWindows')) Chip(avatar: const Icon(Icons.check_circle, color: kBrand, size: 18), label: Text(w.s('label'))),
        if (r.l('safeWindows').isEmpty) const Text('No low-risk window in the next 24 hours.'),
      ]),
      const Phase2Note('Hour-by-hour threat timeline, live weather API, flood-zone alerts and push warnings before you leave come in Phase 2.'),
      const SizedBox(height: 10),
      Text(r.s('source'), style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
    ];
  }
}
