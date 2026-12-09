import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';

/// Map widget with OpenStreetMap tiles by default and Mapbox tiles when a token is configured.
class EvMap extends StatelessWidget {
  final LatLng? center;
  final double zoom;
  final List<Marker> markers;
  final List<Polyline> polylines;
  final List<CircleMarker> circles;
  final MapController? controller;
  final bool showUser;
  /// false for small previews inside scrolling pages, so a swipe scrolls the page instead of panning the map.
  final bool interactive;
  final void Function(LatLng)? onTap;
  const EvMap({super.key, this.center, this.zoom = 13, this.markers = const [], this.polylines = const [], this.circles = const [], this.controller, this.showUser = true, this.onTap, this.interactive = true});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mapbox = app.mapProvider == 'mapbox' && AppConfig.mapboxToken.isNotEmpty;
    final url = mapbox
        ? 'https://api.mapbox.com/styles/v1/mapbox/${dark ? 'dark-v11' : 'streets-v12'}/tiles/256/{z}/{x}/{y}@2x?access_token=${AppConfig.mapboxToken}'
        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
    return Stack(children: [
      FlutterMap(
        mapController: controller,
        options: MapOptions(
          initialCenter: center ?? app.location,
          initialZoom: zoom,
          minZoom: 4,
          maxZoom: 18,
          onTap: onTap == null ? null : (_, ll) => onTap!(ll),
          interactionOptions: InteractionOptions(flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
        ),
        children: [
          TileLayer(urlTemplate: url, userAgentPackageName: 'com.easyev.easyev', maxZoom: 19, tileBuilder: dark && !mapbox ? darkModeTileBuilder : null),
          if (circles.isNotEmpty) CircleLayer(circles: circles),
          if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
          MarkerLayer(markers: [
            if (showUser) Marker(point: app.location, width: 26, height: 26, child: const UserDot()),
            ...markers,
          ]),
        ],
      ),
      Positioned(
        right: 6,
        bottom: 4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          color: Colors.white.withValues(alpha: .7),
          child: Text(mapbox ? '© Mapbox © OpenStreetMap' : '© OpenStreetMap contributors', style: const TextStyle(fontSize: 9, color: Colors.black87)),
        ),
      ),
    ]);
  }
}

class UserDot extends StatelessWidget {
  const UserDot({super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: kInfo.withValues(alpha: .25), shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Container(width: 14, height: 14, decoration: BoxDecoration(color: kInfo, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5))),
      );
}

class PinMarker extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? label;
  final bool selected;
  const PinMarker({super.key, required this.color, this.icon = Icons.ev_station_rounded, this.label, this.selected = false});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: EdgeInsets.all(selected ? 7 : 5),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: selected ? 3 : 2), boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)]),
          child: Icon(icon, color: Colors.white, size: selected ? 20 : 15),
        ),
        if (label != null)
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
            child: Text(label!, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.black87)),
          ),
      ]);
}
