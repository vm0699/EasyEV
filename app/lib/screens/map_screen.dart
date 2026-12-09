import 'dart:async';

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
import 'smart.dart';
import 'station.dart';

/// FR03 locator + FR04 live availability + filters (FR17 activity, FR18 renewable, FR21 networks).
class MapTab extends StatefulWidget {
  const MapTab({super.key});
  @override
  State<MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<MapTab> {
  final mapCtrl = MapController();
  final search = TextEditingController();
  List<J> stations = [];
  bool loading = true;
  String? error;
  bool listView = false;
  J? selected;
  Timer? poll;
  DateTime? updated;
  // filters
  bool onlyAvailable = false, onlyCompatible = true, fast = false, green = false, covered = false, linked = false;
  String? connector, amenity, provider;
  String sort = 'distance';
  String kind = 'city';

  @override
  void initState() {
    super.initState();
    _load();
    poll = Timer.periodic(const Duration(seconds: 20), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final app = context.read<AppState>();
    if (!quiet) setState(() => loading = true);
    try {
      final r = await app.api.get('/stations', {
        ...app.loc,
        'compatible': onlyCompatible ? '1' : '0',
        'available': onlyAvailable ? '1' : null,
        'minPower': fast ? 50 : null,
        'renewable': green ? '1' : null,
        'covered': covered ? '1' : null,
        'linked': linked ? '1' : null,
        'connector': connector,
        'amenity': amenity,
        'provider': provider,
        'q': search.text.trim(),
        'sort': sort,
        'kind': kind == 'all' ? null : kind,
      });
      if (!mounted) return;
      setState(() {
        stations = r.l('stations');
        loading = false;
        error = null;
        updated = DateTime.now();
        if (selected != null) selected = stations.where((s) => s.s('id') == selected!.s('id')).firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  Color _pinColor(J s) {
    if (s.i('compatibleCount') == 0) return Colors.grey;
    if (s.i('freeCount') > 0) return const Color(0xFF16A34A);
    if (s.m('reliability').i('faultyChargers') == s.i('totalCount')) return kDanger;
    return kWarn;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Search area or station',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () { search.clear(); _load(); }),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(onPressed: _filters, icon: const Icon(Icons.tune_rounded)),
              IconButton.filledTonal(onPressed: () => setState(() => listView = !listView), icon: Icon(listView ? Icons.map_rounded : Icons.view_list_rounded)),
            ]),
          ),
          SizedBox(
            height: 46,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), children: [
              _chip('Available now', onlyAvailable, (v) => onlyAvailable = v),
              _chip('Fits my EV', onlyCompatible, (v) => onlyCompatible = v),
              _chip('Fast ≥50 kW', fast, (v) => fast = v),
              _chip('Renewable', green, (v) => green = v),
              _chip('Covered', covered, (v) => covered = v),
              _chip('My networks', linked, (v) => linked = v),
              _chip('Highways', kind == 'highway', (v) => kind = v ? 'highway' : 'city'),
            ]),
          ),
          Expanded(
            child: error != null && stations.isEmpty
                ? ErrorBox(message: error!, onRetry: _load)
                : listView
                    ? _list()
                    : Stack(children: [
                        EvMap(
                          controller: mapCtrl,
                          zoom: kind == 'highway' ? 7.5 : 12.3,
                          center: kind == 'highway' ? const LatLng(12.6, 79.3) : null,
                          onTap: (_) => setState(() => selected = null),
                          markers: [
                            for (final s in stations)
                              Marker(
                                point: LatLng(s.d('lat'), s.d('lng')),
                                width: 44,
                                height: 52,
                                alignment: Alignment.topCenter,
                                child: GestureDetector(
                                  onTap: () => setState(() => selected = s),
                                  child: PinMarker(color: _pinColor(s), selected: selected?.s('id') == s.s('id'), label: s.i('compatibleCount') > 0 ? '${s.i('freeCount')}/${s.i('compatibleCount')}' : null),
                                ),
                              ),
                          ],
                        ),
                        Positioned(
                          right: 12,
                          top: 10,
                          child: Column(children: [
                            FloatingActionButton.small(heroTag: 'loc', onPressed: () async { await app.refreshLocation(); mapCtrl.move(app.location, 13.5); }, child: const Icon(Icons.my_location_rounded)),
                            const SizedBox(height: 8),
                            FloatingActionButton.small(heroTag: 'smart', onPressed: () => push(context, const RecommendScreen()), child: const Icon(Icons.auto_awesome_rounded)),
                          ]),
                        ),
                        Positioned(
                          left: 12,
                          top: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black12)]),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (loading) const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)) else const Icon(Icons.circle, size: 10, color: Color(0xFF16A34A)),
                              const SizedBox(width: 6),
                              Text('${stations.length} stations · sample data', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        ),
                        if (selected != null)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: StationTile(selected!, onTap: () => push(context, StationDetailScreen(stationId: selected!.s('id'))).then((_) => _load(quiet: true)), trailing: const Icon(Icons.chevron_right_rounded)),
                          ),
                        Positioned(left: 12, bottom: selected == null ? 14 : 150, child: _legend()),
                      ]),
          ),
        ]),
      ),
    );
  }

  Widget _legend() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(color: Theme.of(context).cardColor.withValues(alpha: .92), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final e in [('Free', const Color(0xFF16A34A)), ('Busy', kWarn), ('Down', kDanger), ('Other EVs', Colors.grey)]) ...[
            Icon(Icons.circle, size: 9, color: e.$2),
            const SizedBox(width: 3),
            Text(e.$1, style: const TextStyle(fontSize: 10.5)),
            const SizedBox(width: 8),
          ],
        ]),
      );

  Widget _chip(String label, bool on, void Function(bool) set) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: FilterChip(
          label: Text(label),
          selected: on,
          visualDensity: VisualDensity.compact,
          onSelected: (v) {
            setState(() => set(v));
            _load();
          },
        ),
      );

  Widget _list() {
    if (loading && stations.isEmpty) return const Center(child: CircularProgressIndicator());
    if (stations.isEmpty) return const EmptyBox(icon: Icons.ev_station_outlined, title: 'No stations match your filters');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        itemCount: stations.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (c, i) {
          if (i == 0) {
            return Row(children: [
              Text('${stations.length} stations', style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(updated == null ? '' : 'Updated ${fmtTime(updated!.toIso8601String())}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ]);
          }
          final s = stations[i - 1];
          return StationTile(s, onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))).then((_) => _load(quiet: true)));
        },
      ),
    );
  }

  Future<void> _filters() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void upd(VoidCallback f) {
            set(f);
            setState(() {});
          }

          Widget group(String title, List<(String?, String)> opts, String? value, void Function(String?) onSel) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final o in opts) ChoiceChip(label: Text(o.$2), selected: value == o.$1, onSelected: (_) => upd(() => onSel(o.$1)))]),
              ]);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Filters', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                group('Connector', [(null, 'Any'), ('CCS2', 'CCS2'), ('Type 2', 'Type 2 AC'), ('CHAdeMO', 'CHAdeMO'), ('Bharat DC-001', 'Bharat DC-001')], connector, (v) => connector = v),
                group('Charge while you…', [(null, 'Any'), ('mall', 'Shop'), ('restaurant', 'Dine'), ('cafe', 'Café'), ('workplace', 'Work'), ('hotel', 'Stay'), ('park', 'Park')], amenity, (v) => amenity = v),
                group('Network', [(null, 'All'), ('zapgrid', 'ZapGrid'), ('amphub', 'AmpHub'), ('voltway', 'VoltWay'), ('greencharge', 'GreenCharge'), ('plugpoint', 'PlugPoint')], provider, (v) => provider = v),
                group('Sort by', [('distance', 'Nearest'), ('price', 'Cheapest'), ('reliability', 'Most reliable'), ('power', 'Fastest'), ('rating', 'Top rated')], sort, (v) => sort = v ?? 'distance'),
                group('Region', [('city', 'Chennai city'), ('highway', 'Highways'), ('all', 'All')], kind, (v) => kind = v ?? 'city'),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => upd(() { connector = amenity = provider = null; sort = 'distance'; kind = 'city'; onlyAvailable = fast = green = covered = linked = false; onlyCompatible = true; }), child: const Text('Reset'))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Show stations'))),
                ]),
              ]),
            ),
          );
        },
      ),
    );
    _load();
  }
}
