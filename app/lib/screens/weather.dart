import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'station.dart';

/// Weather: current conditions, drive-window risk (novelty) and climate-aware charging tips (FR12) in one screen.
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
  J? climate;
  bool loading = false;
  String? error;
  static const areas = ['Velachery', 'Pallikaranai', 'T. Nagar', 'Medavakkam', 'Tambaram', 'Adyar', 'Sholinganallur', 'Guindy', 'Anna Nagar', 'Porur'];

  @override
  void initState() {
    super.initState();
    dest = widget.area ?? 'Velachery';
    final app = context.read<AppState>();
    app.api.get('/places').then((r) => setState(() => places = r.l('places'))).catchError((_) {});
    app.api.get('/climate', app.loc).then((r) { if (mounted) setState(() => climate = r); }).catchError((_) {});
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
      appBar: AppBar(title: const Text('Weather')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (climate != null) _now(climate!),
        const SectionHeader('Can I drive there?'),
        const Text('Where are you driving?', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: options.contains(dest) ? dest : null,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.place_rounded)),
          items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
          onChanged: (v) => setState(() => dest = v!),
        ),
        const SizedBox(height: 12),
        const Text('When do you leave?', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in [0, 1, 2, 3, 5, 8, 10, 12])
            ChoiceChip(label: Text(h == 0 ? 'Now' : 'In $h h (${fmtTime(DateTime.now().add(Duration(hours: h)).toIso8601String())})'), selected: departIn == h, onSelected: (_) => setState(() => departIn = h)),
        ]),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: loading ? null : _check, icon: const Icon(Icons.radar_rounded), label: Text(loading ? 'Checking…' : 'Check drive risk')),
        if (error != null) ErrorBox(message: error!, onRetry: _check),
        if (result != null) ..._result(result!),
        if (climate != null) ..._tips(climate!),
      ]),
    );
  }

  List<Widget> _result(J r) {
    final c = r.s('level') == 'Low' ? kLime : threatColor(r.s('level'));
    return [
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.withValues(alpha: .5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('DRIVE RISK · ${r.s('destination').toUpperCase()}', style: mono(size: 11, letterSpacing: 1.1, color: const Color(0xFF8A958E)))),
            Tag('${r.s('level')} risk', color: c, icon: r.b('canDrive') ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded, onDark: true),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${r.i('score')}', style: mono(size: 44, weight: FontWeight.w500, color: Colors.white, letterSpacing: -1.5, height: 1)),
            Padding(padding: const EdgeInsets.only(bottom: 5, left: 4), child: Text('/100', style: mono(size: 14, color: const Color(0xFF8A958E)))),
          ]),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: r.i('score') / 100, minHeight: 5, color: c, backgroundColor: Colors.white.withValues(alpha: .08))),
          const SizedBox(height: 12),
          Text(r.s('verdict'), style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.4)),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: StatTile('Range impact', '−${r.i('rangeImpactPct')}%', Icons.battery_alert_rounded, color: kWarn)),
        const SizedBox(width: 8),
        Expanded(child: StatTile('Your range', r.has('estimatedRangeKm') ? '${r.i('estimatedRangeKm')} km' : '—', Icons.route_rounded, color: kInfo)),
        const SizedBox(width: 8),
        Expanded(child: StatTile('Flood risk', '${(r.d('floodRisk') * 100).round()}%', Icons.water_rounded, color: kInfo)),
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

  Widget _now(J c) {
    final now = c.m('now');
    final app = context.read<AppState>();
    final icon = now.d('rainMm') > 1 ? Icons.thunderstorm_rounded : now.d('tempC') >= 33 ? Icons.wb_sunny_rounded : Icons.cloud_rounded;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(20), border: Border.all(color: kHeroLine)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.location_on_rounded, color: kLime, size: 16), const SizedBox(width: 4), Text(app.locationIsReal ? 'Your location' : 'Guindy, Chennai', style: const TextStyle(color: Colors.white70))]),
          const SizedBox(height: 6),
          Text('${now.d('tempC').round()}°C', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w600, letterSpacing: -1.5, height: 1)),
          const SizedBox(height: 6),
          Text('${now.s('condition')} · feels ${now.d('feelsLikeC').round()}° · humidity ${now.i('humidity')}%', style: const TextStyle(color: Colors.white70)),
        ])),
        Icon(icon, color: kLime, size: 56),
      ]),
    );
  }

  List<Widget> _tips(J c) => [
        const SectionHeader('Charging in this weather'),
        for (final t in c.ls('tips')) Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [const Icon(Icons.thermostat_rounded, color: kAccent), const SizedBox(width: 10), Expanded(child: Text(t))]))),
        if (c.b('preferCovered') && c.l('coveredStations').isNotEmpty) ...[
          const SectionHeader('Covered stations near you'),
          for (final s in c.l('coveredStations')) Padding(padding: const EdgeInsets.only(bottom: 8), child: StationTile(s, onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))))),
        ],
      ];
}
