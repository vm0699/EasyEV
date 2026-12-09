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

/// Novelty: On-Drive Charger Radar — chargers ahead of you while driving, with low-battery alerts.
class RadarScreen extends StatefulWidget {
  const RadarScreen({super.key});
  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> {
  final map = MapController();
  List<LatLng> route = [];
  LatLng? pos;
  double heading = 160;
  double soc = 35;
  int step = 0;
  double frac = 0;
  bool driving = false;
  bool realGps = false;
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
    soc = (context.read<AppState>().activeVehicle?.d('soc') ?? 35).clamp(5, 100);
    context.read<AppState>().api.get('/radar/demo-route').then((r) {
      setState(() {
        route = r.l('points').map((p) => LatLng(p.d('lat'), p.d('lng'))).toList();
        pos = route.first;
      });
      _scan();
    }).catchError((e) {
      if (mounted) snack(context, '$e', error: true);
    });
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
    setState(() {
      driving = true;
      realGps = false;
    });
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (step >= route.length - 1) {
        _stop();
        snack(context, 'Demo drive finished at Siruseri');
        return;
      }
      frac += .34;
      if (frac >= 1) {
        frac = 0;
        step++;
      }
      if (step >= route.length - 1) return;
      final a = route[step], b = route[step + 1];
      final p = LatLng(a.latitude + (b.latitude - a.latitude) * frac, a.longitude + (b.longitude - a.longitude) * frac);
      setState(() {
        pos = p;
        heading = _bearing(a, b);
        soc = math.max(3, soc - .35);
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
      final r = await context.read<AppState>().api.get('/radar', {'lat': pos!.latitude, 'lng': pos!.longitude, 'heading': heading.round(), 'soc': soc.round()});
      if (!mounted) return;
      setState(() => radar = r);
      final a = r.mo('alert');
      if (a != null && a.s('stationId') != lastAlertId && driving) {
        lastAlertId = a.s('stationId');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: a.s('level') == 'urgent' ? kDanger : kBrandDark,
          duration: const Duration(seconds: 4),
          persist: false,
          content: Text('⚡ ${a.s('title')}\n${a.s('body')}'),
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
      appBar: AppBar(title: const Text('On-drive Charger Radar')),
      body: pos == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Expanded(
                flex: 5,
                child: Stack(children: [
                  EvMap(
                    controller: map,
                    center: pos,
                    zoom: 13.4,
                    showUser: false,
                    circles: [CircleMarker(point: pos!, radius: 6000, useRadiusInMeter: true, color: kInfo.withValues(alpha: .06), borderColor: kInfo.withValues(alpha: .3), borderStrokeWidth: 1)],
                    polylines: realGps ? [] : [Polyline(points: route, strokeWidth: 5, color: kInfo.withValues(alpha: .45))],
                    markers: [
                      for (final s in stations)
                        Marker(point: LatLng(s.d('lat'), s.d('lng')), width: 40, height: 48, alignment: Alignment.topCenter, child: GestureDetector(onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))), child: PinMarker(color: s.i('free') > 0 ? const Color(0xFF16A34A) : kWarn, label: km(s.d('distanceKm'))))),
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
                              Expanded(child: Text('${alert.s('title')}\n${alert.s('body')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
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
                    ScoreRing(value: soc / 100, center: '${soc.round()}%', sub: '${radar?.i('rangeKm') ?? '—'} km', size: 70, color: soc <= 25 ? kDanger : kBrand),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(driving ? (realGps ? 'Live GPS drive' : 'Demo drive: Guindy → OMR → Siruseri') : 'Ready to drive', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('Scanning 6 km ahead in your direction of travel', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                      Slider(value: soc, min: 3, max: 100, onChanged: (x) => setState(() => soc = x), onChangeEnd: (_) => _scan()),
                    ])),
                  ]),
                  Row(children: [
                    Expanded(child: driving ? OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: const Text('Stop')) : FilledButton.icon(onPressed: _startDemo, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Demo drive'))),
                    const SizedBox(width: 8),
                    const Expanded(child: OutlinedButton(onPressed: null, child: Text('Live GPS · Phase 2'))),
                  ]),
                  const Phase2Note('Live GPS while driving, background alerts, voice prompts and the real battery level from your car come in Phase 2.'),
                  const SectionHeader('Chargers ahead'),
                  if (stations.isEmpty) Text('No compatible chargers in the next 6 km ahead.', style: TextStyle(color: Theme.of(context).hintColor)),
                  for (final s in stations)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
                      leading: IconCircle(Icons.ev_station_rounded, s.i('free') > 0 ? const Color(0xFF16A34A) : kWarn),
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
