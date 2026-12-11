import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'station.dart';

/// Novelty: On-Drive Charger Radar, now part of the trip planner.
/// Follows the planned route, shows chargers ahead in the direction of travel and alerts when the battery runs low.
class TripDriveScreen extends StatefulWidget {
  final List<LatLng> route;
  final List<J> stops;
  final String title;
  final double startSoc;
  final int limit;
  const TripDriveScreen({super.key, required this.route, required this.stops, required this.title, required this.startSoc, this.limit = 25});
  @override
  State<TripDriveScreen> createState() => _TripDriveScreenState();
}

class _TripDriveScreenState extends State<TripDriveScreen> {
  final charged = <String>{};
  double socPerKm = .25;
  final map = MapController();
  List<LatLng> route = [];
  LatLng? pos;
  double heading = 160;
  double soc = 35;
  int step = 0;
  bool driving = false;
  Timer? timer;
  J? radar;
  String? lastAlertId;
  ScaffoldMessengerState? messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    messenger = ScaffoldMessenger.of(context);
  }

  @override
  void initState() {
    super.initState();
    soc = widget.startSoc.clamp(3, 100);
    final v = context.read<AppState>().activeVehicle;
    if (v != null) socPerKm = v.d('effKwhPer100', 15) / 100 / v.d('batteryKwh', 40) * 100 * 1.08;
    // Densify the plan so the demo moves smoothly (about 2 km per step).
    const dist = Distance();
    for (var i = 0; i < widget.route.length - 1; i++) {
      final a = widget.route[i], b = widget.route[i + 1];
      final n = math.max(1, (dist.as(LengthUnit.Kilometer, a, b) / 2).round());
      for (var k = 0; k < n; k++) {
        route.add(LatLng(a.latitude + (b.latitude - a.latitude) * k / n, a.longitude + (b.longitude - a.longitude) * k / n));
      }
    }
    route.add(widget.route.last);
    pos = route.first;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    timer?.cancel();
    messenger?.clearSnackBars();
    super.dispose();
  }

  double _bearing(LatLng a, LatLng b) {
    final la1 = a.latitudeInRad, la2 = b.latitudeInRad, dl = b.longitudeInRad - a.longitudeInRad;
    final y = math.sin(dl) * math.cos(la2);
    final x = math.cos(la1) * math.sin(la2) - math.sin(la1) * math.cos(la2) * math.cos(dl);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  void _startDemo() {
    setState(() => driving = true);
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (step >= route.length - 1) {
        _stop();
        snack(context, 'You have arrived');
        return;
      }
      final a = route[step], b = route[step + 1];
      step++;
      final km = const Distance().as(LengthUnit.Meter, a, b) / 1000;
      final p = b;
      var newSoc = math.max(3.0, soc - km * socPerKm);
      for (final s in widget.stops) {
        final sp = LatLng(s.m('station').d('lat'), s.m('station').d('lng'));
        if (!charged.contains(s.m('station').s('id')) && const Distance().as(LengthUnit.Kilometer, p, sp) < 2.5) {
          charged.add(s.m('station').s('id'));
          newSoc = s.d('departSoc');
          snack(context, 'Planned stop: charged to ${s.i('departSoc')}% at ${s.m('station').s('name')}');
        }
      }
      setState(() {
        pos = p;
        heading = _bearing(a, b);
        soc = newSoc;
      });
      map.move(p, map.camera.zoom);
      _scan();
    });
  }

  void _stop() {
    timer?.cancel();
    setState(() => driving = false);
  }

  Future<void> _scan() async {
    if (pos == null) return;
    try {
      final r = await context.read<AppState>().api.get('/radar', {'lat': pos!.latitude, 'lng': pos!.longitude, 'heading': heading.round(), 'soc': soc.round(), 'limit': widget.limit});
      if (!mounted) return;
      setState(() => radar = r);
      final a = r.mo('alert');
      if (a != null && a.s('stationId') != lastAlertId && driving) {
        lastAlertId = a.s('stationId');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: a.s('level') == 'urgent' ? kDanger : kBrandDark,
          duration: const Duration(seconds: 4),
          persist: false,
          content: Text('${a.s('title')}\n${a.s('body')}'),
          action: SnackBarAction(label: 'Go', textColor: Colors.white, onPressed: () => push(context, StationDetailScreen(stationId: a.s('stationId')))),
        ));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final stations = radar?.l('stations') ?? [];
    final alert = radar?.mo('alert');
    final urgent = alert?.s('level') == 'urgent';
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: pos == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Expanded(
                flex: 5,
                child: Stack(children: [
                  EvMap(
                    controller: map,
                    center: pos,
                    zoom: 12.6,
                    showUser: false,
                    circles: [CircleMarker(point: pos!, radius: 6000, useRadiusInMeter: true, color: kInfo.withValues(alpha: .06), borderColor: kInfo.withValues(alpha: .3), borderStrokeWidth: 1)],
                    polylines: [Polyline(points: route, strokeWidth: 5, color: kInfo.withValues(alpha: .5))],
                    markers: [
                      for (final s in stations)
                        Marker(point: LatLng(s.d('lat'), s.d('lng')), width: 40, height: 48, alignment: Alignment.topCenter, child: GestureDetector(onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))), child: PinMarker(color: s.i('free') > 0 ? kLime : kWarn, label: km(s.d('distanceKm'))))),
                      Marker(
                        point: pos!,
                        width: 44,
                        height: 44,
                        child: Transform.rotate(angle: heading * math.pi / 180, child: Container(decoration: const BoxDecoration(color: kInfo, shape: BoxShape.circle, boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black26)]), child: const Icon(Icons.navigation_rounded, color: Colors.white))),
                      ),
                    ],
                  ),
                  if (alert != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 10,
                      child: Material(
                        color: urgent ? kDanger : kBrandDark,
                        borderRadius: BorderRadius.circular(16),
                        elevation: 4,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => push(context, StationDetailScreen(stationId: alert.s('stationId'))),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              Icon(urgent ? Icons.battery_alert_rounded : Icons.ev_station_rounded, color: Colors.white, size: 30),
                              const SizedBox(width: 10),
                              Expanded(child: Text('${alert.s('title')}\n${alert.s('body')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))),
                              IconButton(onPressed: () { final s = stations.firstWhere((x) => x.s('id') == alert.s('stationId'), orElse: () => {}); if (s.isNotEmpty) openNavigation(s.d('lat'), s.d('lng')); }, icon: const Icon(Icons.navigation_rounded, color: Colors.white)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              Expanded(
                flex: 4,
                child: ListView(padding: const EdgeInsets.all(14), children: [
                  Row(children: [
                    ScoreRing(value: soc / 100, center: '${soc.round()}%', sub: '${radar?.i('rangeKm') ?? '—'} km', size: 70, color: soc <= widget.limit ? kDanger : kBrand),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(driving ? 'Driving (demo along your route)' : step > 0 ? 'Paused' : 'Ready to drive', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('Chargers 6 km ahead in your direction of travel', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                      Slider(value: soc, min: 3, max: 100, onChanged: (x) => setState(() => soc = x), onChangeEnd: (_) => _scan()),
                    ])),
                  ]),
                  Row(children: [
                    Expanded(child: driving ? OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.pause_rounded), label: const Text('Pause')) : FilledButton.icon(onPressed: _startDemo, icon: const Icon(Icons.play_arrow_rounded), label: Text(step > 0 ? 'Continue' : 'Start drive'))),
                  ]),
                  const Phase2Note('This is a demo drive along the planned route. Live GPS, the real battery level from your car, background alerts and voice prompts come in Phase 2.'),
                  const SectionHeader('Chargers ahead'),
                  if (stations.isEmpty) Text('No compatible chargers in the next 6 km ahead.', style: TextStyle(color: Theme.of(context).hintColor)),
                  for (final s in stations)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
                      leading: IconCircle(Icons.ev_station_rounded, s.i('free') > 0 ? kLime : kWarn),
                      title: Text(s.s('name'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${km(s.d('distanceKm'))} ahead · ${s.i('free')} free · ${s.i('bestPowerKw')} kW · ₹${s.d('rate')}/kWh'),
                      trailing: s.b('renewable') ? const Icon(Icons.solar_power_rounded, color: kBrand) : null,
                    ),
                ]),
              ),
            ]),
    );
  }
}
