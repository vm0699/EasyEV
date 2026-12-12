import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'radar.dart';
import 'station.dart';

/// FR19 EV trip planner with intermediate charging stops (weather-aware).
class TripPlannerScreen extends StatefulWidget {
  final String? to;
  const TripPlannerScreen({super.key, this.to});
  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  List<J> places = [];
  String from = 'Current location';
  String? to;
  double startSoc = 80, maxCharge = 80;
  bool weatherAware = false;
  J? plan;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    to = widget.to;
    startSoc = (context.read<AppState>().activeVehicle?.d('soc') ?? 80).clamp(10, 100);
    context.read<AppState>().api.get('/places').then((r) {
      setState(() => places = r.l('places'));
      if (to != null) _plan();
    }).catchError((e) {
      if (mounted) snack(context, '$e', error: true);
    });
  }

  Future<void> _plan() async {
    if (to == null) throw ApiException('Choose a destination');
    final app = context.read<AppState>();
    setState(() => loading = true);
    try {
      final r = await app.api.post('/trips/plan', {
        ...app.loc,
        'from': from == 'Current location' ? {'lat': app.location.latitude, 'lng': app.location.longitude, 'name': 'Current location'} : from,
        'to': to,
        'startSoc': startSoc.round(),
        'limitPct': app.lowLimit,
        'targetPct': maxCharge.round(),
        'weatherAware': weatherAware,
      });
      setState(() => plan = r.m('plan'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = places.map((p) => p.s('name')).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Trip planner')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(child: Column(children: [
          DropdownButtonFormField<String>(value: from, decoration: const InputDecoration(labelText: 'From', prefixIcon: Icon(Icons.trip_origin_rounded)), items: [for (final n in ['Current location', ...names]) DropdownMenuItem(value: n, child: Text(n))], onChanged: (v) => setState(() => from = v!)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: to, decoration: const InputDecoration(labelText: 'To', prefixIcon: Icon(Icons.flag_rounded)), items: [for (final n in names) DropdownMenuItem(value: n, child: Text(n))], onChanged: (v) => setState(() => to = v)),
          const SizedBox(height: 8),
          SocSlider(label: 'Battery at start', value: startSoc, min: 10, max: 100, onChanged: (x) => setState(() => startSoc = x)),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text('Alert me at', style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('${context.watch<AppState>().lowLimit}%', style: mono(size: 16, weight: FontWeight.w500)),
          ]),
          Slider(value: context.watch<AppState>().lowLimit.toDouble(), min: 10, max: 50, onChanged: (x) => context.read<AppState>().setLowLimit(x.round())),
          Text('When the battery drops to this level, the app shows how many km that is and the chargers near that point on your route. Stops are planned so you stay above it.', style: TextStyle(fontSize: 12, height: 1.35, color: Theme.of(context).hintColor)),
          const SizedBox(height: 10),
          BusyButton(loading ? 'Planning…' : 'Plan my trip', icon: Icons.alt_route_rounded, onPressed: _plan),
        ])),
        if (plan != null) ..._result(plan!),
      ]),
    );
  }

  List<Widget> _result(J p) {
    final pts = p.l('polyline').map((x) => LatLng(x.d('lat'), x.d('lng'))).toList();
    final stops = p.l('stops');
    final mid = LatLng((pts.first.latitude + pts.last.latitude) / 2, (pts.first.longitude + pts.last.longitude) / 2);
    final span = (pts.first.latitude - pts.last.latitude).abs() + (pts.first.longitude - pts.last.longitude).abs();
    final zoom = span > 3 ? 5.6 : span > 1.5 ? 6.5 : span > .6 ? 7.6 : span > .25 ? 9.0 : 10.5;
    return [
      const SizedBox(height: 14),
      SizedBox(
        height: 240,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: EvMap(
            key: ValueKey(pts.toString()),
            center: mid,
            zoom: zoom,
            showUser: false,
            interactive: false,
            polylines: [Polyline(points: pts, strokeWidth: 5, color: kInfo)],
            markers: [
              Marker(point: pts.first, width: 34, height: 34, child: const PinMarker(color: kBrand, icon: Icons.trip_origin_rounded)),
              for (final s in stops) Marker(point: LatLng(s.m('station').d('lat'), s.m('station').d('lng')), width: 34, height: 34, child: const PinMarker(color: kAccent, icon: Icons.ev_station_rounded)),
              for (final s in (p.mo('alert')?.l('stations') ?? <J>[])) Marker(point: LatLng(s.m('station').d('lat'), s.m('station').d('lng')), width: 28, height: 28, child: const PinMarker(color: kLime, icon: Icons.ev_station_rounded)),
              if (p.mo('alert')?.mo('point') != null) Marker(point: LatLng(p.m('alert').m('point').d('lat'), p.m('alert').m('point').d('lng')), width: 34, height: 34, child: const PinMarker(color: kWarn, icon: Icons.battery_alert_rounded)),
              Marker(point: pts.last, width: 34, height: 34, child: const PinMarker(color: kDanger, icon: Icons.flag_rounded)),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: () => push(context, TripDriveScreen(route: pts, stops: stops, title: 'Drive to ${p.s('toName')}', startSoc: p.d('startSoc'), limit: context.read<AppState>().lowLimit)),
        icon: const Icon(Icons.navigation_rounded),
        label: const Text('Start drive · chargers ahead'),
      ),
      const SizedBox(height: 4),
      Text('Shows chargers ahead on the way and warns you when the battery runs low.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      const SizedBox(height: 12),
      ..._alert(p),
      const SizedBox(height: 12),
      if (!p.b('feasible'))
        Panel(
          color: kDanger.withValues(alpha: .1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.warning_amber_rounded, color: kDanger), const SizedBox(width: 8), Text('Trip not safe to start', style: mono(size: 13, weight: FontWeight.w500, color: kDanger))]),
            const SizedBox(height: 8),
            Text(p.s('warning'), style: const TextStyle(fontWeight: FontWeight.w500, height: 1.35)),
            Text('Planned only up to km ${p.i('reachedKm')}. Cost, time and charging below cover those stops, not the whole trip.', style: TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).hintColor)),
            for (final x in p.l('excluded')) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Skipped: ${x.s('name')} (km ${x.i('atKm')}). ${x.s('reason')}', style: TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).hintColor))),
          ]),
        ),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.9,
        children: [
          StatTile('Distance', '${p.d('distanceKm').round()} km', Icons.straighten_rounded),
          StatTile('Total time', mins(p.i('totalMin')), Icons.schedule_rounded, color: kInfo),
          StatTile(stops.isEmpty ? 'No charging stop' : 'Charging · ${mins(p.i('chargeMin'))}', stops.isEmpty ? '0 stops' : '${stops.length} stop${stops.length == 1 ? '' : 's'}', Icons.ev_station_rounded, color: kAccent),
          StatTile('Charging cost', inr(p.d('chargingCost')), Icons.currency_rupee_rounded, color: kPurple),
          StatTile('Arrive with', p.has('arriveSoc') ? '${p.i('arriveSoc')}%' : 'Not reachable', Icons.battery_5_bar_rounded, color: kBrand),
          StatTile('Energy used', '${p.d('energyKwh').round()} kWh', Icons.electric_bolt_rounded, color: kWarn),
        ],
      ),
      const SectionHeader('Your route'),
      _stopTile(Icons.trip_origin_rounded, kBrand, p.s('fromName'), 'Start with ${p.i('startSoc')}%'),
      for (final s in stops)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconCircle(Icons.ev_station_rounded, kAccent),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.m('station').s('name'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('at km ${s.i('atKm')} · ${s.s('chargerLabel')} · detour ${s.d('detourKm')} km', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              ])),
            ]),
            const SizedBox(height: 8),
            Text('Arrive ${s.i('arriveSoc')}% → charge to ${s.i('departSoc')}% · ${mins(s.i('chargeMin'))} · ${inr(s.d('cost'))}', style: const TextStyle(fontWeight: FontWeight.w500)),
            Wrap(spacing: 6, children: [for (final a in s.m('station').ls('amenities')) Icon(amenityIcon(a), size: 16)]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => push(context, StationDetailScreen(stationId: s.m('station').s('id'))), child: const Text('Details'))),
            ]),
          ])),
        ),
      _stopTile(Icons.flag_rounded, kDanger, p.s('toName'), p.has('arriveSoc') ? 'Arrive with ~${p.i('arriveSoc')}%' : 'Not reachable with the chargers on this route'),
      const SizedBox(height: 8),
      Text(p.s('note'), style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
      const Phase2Note('Battery level read live from your car, road routing with turn-by-turn navigation, weather-adjusted range and one-tap booking of every stop come in Phase 2. Today, enter your battery % at the start.'),
    ];
  }


  /// Where the battery first drops to the driver's own limit, and the chargers around that point on the route.
  List<Widget> _alert(J p) {
    final a = p.mo('alert');
    if (a == null) return [];
    final hint = Theme.of(context).hintColor;
    final limit = a.i('limitPct');
    final list = a.l('stations');
    final String headline, sub;
    if (a.b('alreadyBelow')) {
      headline = 'Charge first';
      sub = 'Your battery is already at or below your $limit% limit. Charge before you set off.';
    } else if (!a.b('reaches')) {
      headline = 'No stop needed';
      sub = 'You reach ${p.s('toName')} without dropping to $limit%. Heading ${a.s('heading')}.';
    } else {
      headline = 'After ${a.i('atKm')} km';
      sub = 'Your battery reaches $limit% about ${a.i('atKm')} km from the start, heading ${a.s('heading')}. Charge at one of these.';
    }
    return [
      const SizedBox(height: 14),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('BATTERY LIMIT · $limit%', style: eyebrow(context))),
            const Tag('Alert', color: kWarn, icon: Icons.battery_alert_rounded),
          ]),
          const SizedBox(height: 10),
          Text(headline, style: mono(size: 28, weight: FontWeight.w500, letterSpacing: -1)),
          const SizedBox(height: 4),
          Text(sub, style: TextStyle(color: hint, fontSize: 13.5, height: 1.35)),
          if (list.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            for (final s in list)
              InkWell(
                onTap: () => push(context, StationDetailScreen(stationId: s.m('station').s('id'))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(children: [
                    const IconCircle(Icons.ev_station_outlined, kLime, size: 38),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.m('station').s('name'), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('At km ${s.i('atKm')} · ${_gap(s.d('kmFromLimit'))}', style: mono(size: 11.5, color: hint)),
                      Text('${s.s('chargerLabel')} · ${s.d('offRouteKm')} km off route · ~${s.i('socThere').clamp(0, 100)}% on arrival', style: mono(size: 11.5, color: hint), maxLines: 2),
                      if (s['usable'] == false) Text('Slow AC: not used for highway stops', style: mono(size: 11.5, color: kWarn)),
                    ])),
                    CircleIconButton(Icons.near_me_outlined, size: 38, onTap: () => openNavigation(s.m('station').d('lat'), s.m('station').d('lng'))),
                  ]),
                ),
              ),
          ],
        ]),
      ),
    ];
  }

  String _gap(double g) => g.abs() < 1 ? 'at the limit point' : g < 0 ? '${(-g).round()} km before limit' : '${g.round()} km after limit';

  Widget _stopTile(IconData i, Color c, String t, String s) => ListTile(contentPadding: EdgeInsets.zero, leading: IconCircle(i, c), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(s));
}
