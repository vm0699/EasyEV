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
          TileLayer(urlTemplate: url, userAgentPackageName: 'com.easyev.easyev', maxZoom: 19, tileBuilder: dark && !mapbox ? _voltraDarkTiles : null),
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

/// Map marker in the Figma "Find a charger" style: a dark pill with a status dot and a mono count.
/// Without a label it is a small dark circle with a coloured icon.
class PinMarker extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? label;
  final bool selected;
  const PinMarker({super.key, required this.color, this.icon = Icons.ev_station_rounded, this.label, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final bg = selected ? kLime : kHero;
    final fg = selected ? kInk : Colors.white;
    if (label == null) {
      return Container(
        width: selected ? 34 : 28,
        height: selected ? 34 : 28,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: selected ? kInk : color, width: 1.5), boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)]),
        child: Icon(icon, color: selected ? kInk : color, size: selected ? 18 : 15),
      );
    }
    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: selected ? 10 : 8, vertical: selected ? 6 : 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: selected ? kInk : kHeroLine), boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: selected ? kInk : color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label!, style: mono(size: selected ? 12 : 11, weight: FontWeight.w500, color: fg)),
        ]),
      ),
    );
  }
}


/// Quiet, desaturated dark map like the Voltra "Find a charger" screen: inverted greyscale with a faint green tint.
Widget _voltraDarkTiles(BuildContext context, Widget tile, TileImage image) {
  const k = -0.20;
  return ColorFiltered(
    colorFilter: const ColorFilter.matrix([
      k * 0.2126, k * 0.7152, k * 0.0722, 0, 64, //
      k * 0.2126, k * 0.7152, k * 0.0722, 0, 72, //
      k * 0.2126, k * 0.7152, k * 0.0722, 0, 66, //
      0, 0, 0, 1, 0,
    ]),
    child: tile,
  );
}
