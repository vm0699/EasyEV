import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'profile.dart';
import 'smart.dart';
import 'station.dart';
import 'swap.dart';

const needTypes = {
  'low_battery': ('Battery empty', Icons.battery_alert_rounded),
  'flat_tyre': ('Flat tyre / puncture', Icons.tire_repair_rounded),
  'breakdown': ('Breakdown / won\'t start', Icons.car_crash_rounded),
  'accident': ('Accident', Icons.warning_rounded),
};
const capLabels = {'tow': 'Flat-bed tow for cars', 'bike_tow': 'Pickup for scooters / e-rickshaws', 'tyre': 'Tyre / puncture help', 'mechanic': 'Mechanic / 12 V jump-start'};
IconData capIcon(String c) => switch (c) {
      'tow' => Icons.rv_hookup_rounded,
      'bike_tow' => Icons.local_shipping_rounded,
      'tyre' => Icons.tire_repair_rounded,
      'mechanic' => Icons.build_rounded,
      _ => Icons.support_agent_rounded,
    };
const vehicleClasses = {'car': ('Car', Icons.directions_car_rounded), '2w': ('Scooter / bike', Icons.two_wheeler_rounded), '3w': ('E-rickshaw / auto', Icons.electric_rickshaw_rounded)};

/// Which helpers can solve a problem. An empty battery can't be fixed on the spot: the EV is towed to the nearest charger.
List<String> rescueNeeds(String type, String cls) {
  final tow = cls == 'car' ? 'tow' : 'bike_tow';
  return [...{'low_battery': [tow], 'flat_tyre': ['tyre'], 'breakdown': ['mechanic', tow], 'accident': [tow]}[type]!, 'van'];
}

/// Novelty: EV Rescue Circle (C2C) — nearby EV owners and partner vans help stranded drivers.
class RescueScreen extends StatefulWidget {
  final int tab;
  const RescueScreen({super.key, this.tab = 0});
  @override
  State<RescueScreen> createState() => _RescueScreenState();
}

class _RescueScreenState extends State<RescueScreen> {
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: widget.tab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('EV Rescue Circle'),
            actions: [IconButton(tooltip: 'Emergency SOS', onPressed: () => push(context, const SosScreen()), icon: const Icon(Icons.sos_rounded, color: kDanger, size: 30))],
            bottom: const TabBar(tabs: [Tab(text: 'Get help'), Tab(text: 'Be a helper')]),
          ),
          body: const TabBarView(children: [_GetHelp(), HelperModeView()]),
        ),
      );
}

class _GetHelp extends StatefulWidget {
  const _GetHelp();
  @override
  State<_GetHelp> createState() => _GetHelpState();
}

class _GetHelpState extends State<_GetHelp> {
  List<J> helpers = [];
  J? active;
  String type = 'low_battery';
  String cls = 'car';
  String? preferred;
  final note = TextEditingController();
  double soc = 5;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    soc = (context.read<AppState>().activeVehicle?.d('soc') ?? 5).clamp(0, 30).toDouble();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      final r = await Future.wait([app.api.get('/rescue/helpers', app.loc), app.api.get('/rescue/active')]);
      if (mounted) setState(() {
        helpers = r[0].l('helpers');
        active = r[1].mo('request');
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        snack(context, '$e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (loading) return const Center(child: CircularProgressIndicator());
    final needs = rescueNeeds(type, cls);
    final matching = helpers.where((h) => h.ls('capabilities').any(needs.contains)).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (active != null)
          Panel(
            color: kInfo.withValues(alpha: .1),
            onTap: () => push(context, RescueTrackScreen(requestId: active!.s('id'))).then((_) => _load()),
            child: Row(children: [
              const Icon(Icons.support_agent_rounded, color: kInfo, size: 34),
              const SizedBox(width: 12),
              Expanded(child: Text('Your rescue request is ${titleCase(active!.s('status'))}\nTap to track', style: const TextStyle(fontWeight: FontWeight.w700))),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        if (active != null) const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: EvMap(zoom: 12.2, interactive: false, markers: [
              for (final h in helpers)
                Marker(point: LatLng(h.d('lat'), h.d('lng')), width: 36, height: 36, child: PinMarker(color: h.b('partner') ? kPurple : (matching.contains(h) ? const Color(0xFF16A34A) : Colors.grey), icon: h.b('partner') ? Icons.local_shipping_rounded : Icons.volunteer_activism_rounded)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text('${helpers.length} helpers within 25 km · ${matching.length} can help with this', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
        const SectionHeader('Your vehicle'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in vehicleClasses.entries) ChoiceChip(avatar: Icon(e.value.$2, size: 18), showCheckmark: false, label: Text(e.value.$1), selected: cls == e.key, onSelected: (_) => setState(() { cls = e.key; preferred = null; })),
        ]),
        const SectionHeader('What happened?'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in needTypes.entries) ChoiceChip(avatar: Icon(e.value.$2, size: 18), label: Text(e.value.$1), selected: type == e.key, onSelected: (_) => setState(() { type = e.key; preferred = null; })),
        ]),
        if (type == 'low_battery') ...[
          const SizedBox(height: 10),
          Panel(padding: const EdgeInsets.all(12), child: Text(cls == 'car' ? 'An empty battery cannot be charged on the spot. A flat-bed tow takes your car to the nearest working charger.' : 'A pickup carries your ${cls == '2w' ? 'scooter' : 'e-rickshaw'} to the nearest charger.${cls == '2w' ? ' If your pack is removable, a C2C battery swap may be faster.' : ''}', style: const TextStyle(fontSize: 12.5))),
        ],
        const SizedBox(height: 8),
        TextField(controller: note, maxLines: 2, decoration: const InputDecoration(hintText: 'Landmark or note for the helper (optional)')),
        SectionHeader('Nearby helpers', action: preferred != null ? 'Any helper' : null, onAction: () => setState(() => preferred = null)),
        if (matching.isEmpty) Text('No matching helpers nearby. Partner vans will be dispatched.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final h in matching.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              color: preferred == h.s('id') ? kBrand.withValues(alpha: .09) : null,
              onTap: () => setState(() => preferred = preferred == h.s('id') ? null : h.s('id')),
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                IconCircle(h.b('partner') ? Icons.local_shipping_rounded : Icons.person_rounded, h.b('partner') ? kPurple : kBrand),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h.s('name'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${h.s('vehicle')} · ★ ${h.d('rating')} · ${h.i('rescues')} rescues', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                  Wrap(spacing: 4, children: [for (final c in h.ls('capabilities')) Icon(capIcon(c), size: 16, color: kInfo)]),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(km(h.d('distanceKm')), style: const TextStyle(fontWeight: FontWeight.w800)), Text(inr(h.d('fee')), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))]),
                if (preferred == h.s('id')) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.check_circle, color: kBrand)),
              ]),
            ),
          ),
        const SizedBox(height: 10),
        Text('How it works: your request goes to verified helpers and partner tow vans nearby. The first to accept comes to you, and you pay only when the job is done.', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
        const SizedBox(height: 8),
        if (cls == '2w') Panel(
          onTap: () => push(context, const SwapScreen()),
          padding: const EdgeInsets.all(12),
          child: const Row(children: [Icon(Icons.swap_horiz_rounded, color: kBrand), SizedBox(width: 10), Expanded(child: Text('Riding a scooter or e-rickshaw with a removable battery? Try C2C Battery Swap.', style: TextStyle(fontWeight: FontWeight.w600))), Icon(Icons.chevron_right_rounded)]),
        ),
        const SizedBox(height: 14),
        if (active == null)
          BusyButton('Request help now', icon: Icons.campaign_rounded, color: kDanger, onPressed: () async {
            final r = await app.api.post('/rescue/requests', {...app.loc, 'type': type, 'vehicleClass': cls, 'soc': soc.round(), 'note': note.text, 'helperId': preferred});
            if (!mounted) return;
            snack(context, 'Sent to ${r.i('notified')} nearby helpers');
            await push(context, RescueTrackScreen(requestId: r.m('request').s('id')));
            _load();
          }),
      ]),
    );
  }
}

class RescueTrackScreen extends StatefulWidget {
  final String requestId;
  const RescueTrackScreen({super.key, required this.requestId});
  @override
  State<RescueTrackScreen> createState() => _RescueTrackScreenState();
}

class _RescueTrackScreenState extends State<RescueTrackScreen> {
  J? rq;
  Timer? t;
  final map = MapController();

  @override
  void initState() {
    super.initState();
    _poll();
    t = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final r = await context.read<AppState>().api.get('/rescue/requests/${widget.requestId}');
      if (mounted) setState(() => rq = r.m('request'));
    } catch (_) {}
  }

  Future<void> _complete() async {
    final app = context.read<AppState>();
    int rating = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Rate ${rq!.m('helper').s('name')}'),
          content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) IconButton(onPressed: () => set(() => rating = i), icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: kAccent, size: 32))]),
          actions: [FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue to pay'))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final fee = rq!.d('fee', 199);
    final r = await push<J>(context, CheckoutScreen(title: 'Pay helper', amount: fee, lines: [('Rescue by ${rq!.m('helper').s('name')}', fee)], note: '85% goes directly to the helper.', onPay: (p) => app.api.post('/rescue/requests/${widget.requestId}/complete', {...p, 'rating': rating})));
    if (r != null) {
      await app.refreshQuiet();
      _poll();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (rq == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final r = rq!;
    final h = r.mo('helper');
    final st = r.s('status');
    final me = LatLng(r.d('lat'), r.d('lng'));
    final steps = ['searching', 'accepted', 'arrived', 'completed'];
    final idx = steps.indexOf(st);
    return Scaffold(
      appBar: AppBar(title: const Text('Rescue tracking')),
      body: Column(children: [
        Expanded(
          flex: 5,
          child: EvMap(
            controller: map,
            center: me,
            zoom: 13.6,
            showUser: false,
            polylines: h != null && st != 'completed' ? [Polyline(points: [LatLng(h.d('lat'), h.d('lng')), me], strokeWidth: 4, color: kInfo, pattern: StrokePattern.dashed(segments: const [10, 8]))] : [],
            markers: [
              Marker(point: me, width: 44, height: 44, child: const PinMarker(color: kDanger, icon: Icons.car_crash_rounded)),
              if (h != null) Marker(point: LatLng(h.d('lat'), h.d('lng')), width: 44, height: 44, child: PinMarker(color: h.b('partner') ? kPurple : kBrand, icon: h.b('partner') ? Icons.local_shipping_rounded : Icons.electric_car_rounded, selected: true)),
            ],
          ),
        ),
        Expanded(
          flex: 5,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              for (var i = 0; i < steps.length; i++) ...[
                Column(children: [
                  CircleAvatar(radius: 14, backgroundColor: i <= idx ? kBrand : Colors.grey.shade300, child: Icon(i < idx || st == 'completed' ? Icons.check : Icons.circle, size: 14, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(titleCase(steps[i]), style: TextStyle(fontSize: 10.5, fontWeight: i == idx ? FontWeight.w800 : FontWeight.w500)),
                ]),
                if (i < steps.length - 1) Expanded(child: Container(height: 3, margin: const EdgeInsets.only(bottom: 16), color: i < idx ? kBrand : Colors.grey.shade300)),
              ],
            ]),
            const SizedBox(height: 14),
            if (st == 'cancelled') const Text('This request was cancelled.', style: TextStyle(fontWeight: FontWeight.w700)),
            if (st == 'searching') const Row(children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)), SizedBox(width: 12), Expanded(child: Text('Alerting nearby EV owners and partner vans…', style: TextStyle(fontWeight: FontWeight.w700)))]),
            if (h != null)
              Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconCircle(h.b('partner') ? Icons.local_shipping_rounded : Icons.person_rounded, h.b('partner') ? kPurple : kBrand, size: 48),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('${h.s('vehicle')} · ★ ${h.d('rating')}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
                  ])),
                  if (st == 'accepted') Column(children: [Text('${r.i('etaMin')} min', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)), Text(r.has('distanceKm') ? km(r.d('distanceKm')) : '', style: const TextStyle(fontSize: 12))]),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final c in h.ls('capabilityLabels')) Tag(c, color: kInfo)]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:+910000000000')), icon: const Icon(Icons.call_rounded), label: const Text('Call (masked)'))),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: 'EasyEV rescue: ${h.s('name')} is coming to help me. Track: https://maps.google.com/?q=${r.d('lat')},${r.d('lng')}')), icon: const Icon(Icons.share_location_rounded), label: const Text('Share'))),
                ]),
              ])),
            const SizedBox(height: 12),
            if (st == 'arrived') BusyButton('Job done · pay ${inr(r.d('fee', 199))}', icon: Icons.task_alt_rounded, onPressed: _complete),
            if (st == 'completed') Panel(color: kBrand.withValues(alpha: .1), child: Text('Completed. Thank you for using the Rescue Circle${r.has('rating') ? ' · you rated ${r.i('rating')}★' : ''}.', style: const TextStyle(fontWeight: FontWeight.w700))),
            if (st == 'searching' || st == 'accepted') ...[
              const SizedBox(height: 8),
              BusyButton('Cancel request', outlined: true, onPressed: () async {
                if (!await confirm(context, 'Cancel rescue?', 'The helper will be told you no longer need help.', ok: 'Cancel request', danger: true)) return;
                await context.read<AppState>().api.post('/rescue/requests/${widget.requestId}/cancel');
                _poll();
              }),
            ],
            const Phase2Note('Automatic helper matching, live helper location on the map, masked calls/chat, payment held in escrow and helper KYC/insurance come in Phase 2.'),
            const SectionHeader('Timeline'),
            for (final e in r.l('timeline').reversed) ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.circle, size: 10, color: statusColor(e.s('status'))), title: Text(e.s('text')), trailing: Text(fmtTime(e.s('at')))),
          ]),
        ),
      ]),
    );
  }
}

/// Helper side of the Rescue Circle.
class HelperModeView extends StatefulWidget {
  const HelperModeView({super.key});
  @override
  State<HelperModeView> createState() => _HelperModeViewState();
}

class _HelperModeViewState extends State<HelperModeView> {
  bool enabled = false;
  final caps = <String>{};
  List<J> incoming = [];
  Timer? t;

  @override
  void initState() {
    super.initState();
    final h = context.read<AppState>().user?.m('helper') ?? {};
    enabled = h.b('enabled');
    caps.addAll(h.ls('capabilities').where(capLabels.containsKey));
    if (caps.isEmpty) caps.add('tyre');
    _poll();
    t = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (!enabled) return;
    try {
      final r = await context.read<AppState>().api.get('/rescue/incoming');
      if (mounted) setState(() => incoming = r.l('requests'));
    } catch (_) {}
  }

  Future<void> _save(bool on) async {
    final app = context.read<AppState>();
    await app.api.put('/rescue/helper', {...app.loc, 'enabled': on, 'capabilities': caps.toList()});
    setState(() => enabled = on);
    await app.refreshQuiet();
    _poll();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: enabled,
          onChanged: (v) => guard(context, () => _save(v)),
          title: const Text('I can help stranded EV drivers', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('You get alerts for requests within 15 km and earn 85% of the fee.'),
        ),
        const Divider(),
        const Text('I can offer', style: TextStyle(fontWeight: FontWeight.w700)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in capLabels.entries) FilterChip(avatar: Icon(capIcon(e.key), size: 18), label: Text(e.value), selected: caps.contains(e.key), onSelected: (v) => setState(() => v ? caps.add(e.key) : caps.remove(e.key))),
        ]),
        if (enabled) Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => guard(context, () => _save(true)), child: const Text('Update'))),
      ])),
      const SizedBox(height: 10),
      Text('Safety: only verified EV owners can help. Never attempt high-voltage repairs. Cars are towed on a flat-bed so the drive motors are not damaged.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      const SectionHeader('Requests near you'),
      if (!enabled) Text('Turn on helper mode to see requests.', style: TextStyle(color: Theme.of(context).hintColor)),
      if (enabled && incoming.isEmpty) const EmptyBox(icon: Icons.notifications_paused_outlined, title: 'No requests right now', subtitle: 'Tip: sign in with a second phone and request help to test both sides.'),
      for (final r in incoming)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconCircle(needTypes[r.s('type')]?.$2 ?? Icons.help, kDanger),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(needTypes[r.s('type')]?.$1 ?? r.s('type'), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('${r.s('requesterName')} · ${r.s('vehicle')} · ${r.i('soc')}% · ${km(r.d('distanceKm'))} away', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
              ])),
              StatusTag(r.s('status')),
            ]),
            if (r.s('note').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${r.s('note')}”')),
            const SizedBox(height: 10),
            if (r.s('status') == 'searching')
              BusyButton('Accept & go', icon: Icons.directions_car_rounded, onPressed: () async { await app.api.post('/rescue/requests/${r.s('id')}/accept'); _poll(); }),
            if (r.s('status') == 'accepted')
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: () => openNavigation(r.d('lat'), r.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Navigate'))),
                const SizedBox(width: 8),
                Expanded(child: BusyButton('I\'ve arrived', onPressed: () async { await app.api.post('/rescue/requests/${r.s('id')}/arrived'); _poll(); })),
              ]),
            if (r.s('status') == 'arrived') Text('Waiting for ${r.s('requesterName')} to confirm and pay. Phone: ${r.s('requesterPhone')}', style: const TextStyle(fontWeight: FontWeight.w600)),
          ])),
        ),
    ]);
  }
}

/// FR15 Emergency assistance: SOS, location sharing, emergency charging.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  int countdown = 0;
  Timer? t;
  J? result;
  bool dispatchVan = true;

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _arm() {
    setState(() => countdown = 3);
    t = Timer.periodic(const Duration(seconds: 1), (tm) {
      setState(() => countdown--);
      if (countdown <= 0) {
        tm.cancel();
        _send();
      }
    });
  }

  Future<void> _send() async {
    final app = context.read<AppState>();
    await guard(context, () async {
      final r = await app.api.post('/sos', {...app.loc, 'dispatchVan': dispatchVan});
      setState(() => result = r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final contacts = app.user?.l('emergencyContacts') ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SOS')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (result == null) ...[
          const SizedBox(height: 10),
          Center(
            child: GestureDetector(
              onTap: countdown > 0 ? () { t?.cancel(); setState(() => countdown = 0); } : _arm,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(color: kDanger, shape: BoxShape.circle, boxShadow: [BoxShadow(color: kDanger.withValues(alpha: .4), blurRadius: 30, spreadRadius: 8)]),
                alignment: Alignment.center,
                child: Text(countdown > 0 ? '$countdown' : 'SOS', style: const TextStyle(color: Colors.white, fontSize: 56, fontWeight: FontWeight.w900)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(countdown > 0 ? 'Sending in $countdown… tap to cancel' : 'Tap to alert your emergency contacts with your live location', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          SwitchListTile(value: dispatchVan, onChanged: (v) => setState(() => dispatchVan = v), title: const Text('Also dispatch emergency charging van'), subtitle: const Text('Nearest partner van with 30 kW mobile DC charger · ₹499')),
          const SectionHeader('Emergency contacts'),
          if (contacts.isEmpty) const Text('No contacts yet.'),
          for (final c in contacts) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_pin_circle_rounded), title: Text(c.s('name')), subtitle: Text(c.s('phone'))),
          TextButton.icon(onPressed: () => push(context, const EmergencyContactsScreen()), icon: const Icon(Icons.edit_rounded), label: const Text('Manage contacts')),
        ] else ...[
          const Icon(Icons.check_circle_rounded, color: kBrand, size: 72),
          const SizedBox(height: 8),
          const Text('SOS sent', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          Text('Contacts notified: ${result!.m('sos').ls('contactsNotified').join(', ').isEmpty ? 'none' : result!.m('sos').ls('contactsNotified').join(', ')}', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (result!.mo('rescue') != null)
            FilledButton.icon(onPressed: () => replace(context, RescueTrackScreen(requestId: result!.m('rescue').s('id'))), icon: const Icon(Icons.local_shipping_rounded), label: Text('Track ${result!.m('rescue').m('helper').s('name', 'rescue')}')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: result!.s('shareText'))), icon: const Icon(Icons.share_location_rounded), label: const Text('Share my location')),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: kDanger), onPressed: () => launchUrl(Uri.parse('tel:112')), icon: const Icon(Icons.call_rounded), label: const Text('Call 112 (national emergency)')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => push(context, const RescueScreen()), icon: const Icon(Icons.health_and_safety_rounded), label: const Text('Ask the Rescue Circle instead')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => push(context, const RecommendScreen()), icon: const Icon(Icons.ev_station_rounded), label: const Text('Find the nearest charger')),
      ]),
    );
  }
}
