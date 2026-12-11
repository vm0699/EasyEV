import 'dart:async';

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
import 'booking.dart';
import 'station.dart';
import 'wallet.dart';

const kSwap = kBrand;

/// C2C Battery Swap Circle — removable-battery 2-wheelers / 3-wheelers.
/// "Swap & swap back": take a neighbour's charged pack, leave yours as collateral, swap back within 24 h.
class SwapScreen extends StatelessWidget {
  const SwapScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('C2C Battery Swap'),
            actions: [IconButton(tooltip: 'How it works', onPressed: () => _howItWorks(context), icon: const Icon(Icons.info_outline_rounded))],
            bottom: const TabBar(tabs: [Tab(text: 'Find a charged pack'), Tab(text: 'My swaps & packs')]),
          ),
          body: const TabBarView(children: [_FindPacks(), _MySwaps()]),
        ),
      );

  static void _howItWorks(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('How C2C battery swap works', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              for (final t in [
                '1. Pick your removable pack model. Only identical models can be swapped.',
                '2. Find a neighbour with a charged spare pack nearby and request a swap.',
                '3. They accept. Meet and show your 4-digit swap code.',
                '4. Take their charged pack and leave your empty pack with them. Pay the small swap fee.',
                '5. They charge your pack. Swap back within 24 hours, so everyone keeps their own battery.',
              ])
                Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t)),
              const SizedBox(height: 6),
              const Text('Cars cannot swap packs (300–600 kg, high-voltage, fixed to the car). A car with an empty battery is towed to the nearest charger through the Rescue Circle.', style: TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

String? _savedModel(AppState app) {
  final m = app.user?.m('prefs').s('swapModel') ?? '';
  return m.isEmpty ? null : m;
}

Future<void> _saveModel(AppState app, String id) async {
  await app.api.put('/me', {'prefs': {'swapModel': id}});
  await app.refreshQuiet();
}

class _FindPacks extends StatefulWidget {
  const _FindPacks();
  @override
  State<_FindPacks> createState() => _FindPacksState();
}

class _FindPacksState extends State<_FindPacks> {
  List<J> models = [];
  String? model;
  int version = 0;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    model = _savedModel(app);
    app.api.get('/swap/models').then((r) => setState(() => models = r.l('models'))).catchError((e) {
      if (mounted) snack(context, '$e', error: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    if (models.isEmpty) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Panel(
        color: kSwap.withValues(alpha: .08),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Your battery pack', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: model,
            isExpanded: true,
            hint: const Text('Choose your removable pack model'),
            items: [for (final m in models) DropdownMenuItem(value: m.s('id'), child: Text('${m.s('name')} · ${m.s('kind')}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) {
              setState(() {
                model = v;
                version++;
              });
              _saveModel(app, v!);
            },
          ),
          if (model != null) ...[
            const SizedBox(height: 6),
            Builder(builder: (_) {
              final m = models.firstWhere((x) => x.s('id') == model);
              return Text('${m.s('vehicle')} · ${m.d('packKwh')} kWh · ~${m.d('weightKg').round()} kg', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor));
            }),
          ],
        ]),
      ),
      if (model == null) ...[
        const SizedBox(height: 20),
        const EmptyBox(icon: Icons.battery_charging_full_rounded, title: 'Choose your pack model', subtitle: 'C2C swap works for scooters and e-rickshaws with removable batteries. Drive a car? Use the Rescue Circle: a flat-bed tow takes it to the nearest charger.'),
      ] else
        AsyncView<J>(
          key: ValueKey('$model$version'),
          load: () => app.api.get('/swap/packs', {...app.loc, 'model': model}),
          builder: (c, d, reload) {
            final packs = d.l('packs');
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 12),
              SizedBox(
                height: 190,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: EvMap(zoom: 12, interactive: false, markers: [
                    for (final p in packs) Marker(point: LatLng(p.d('lat'), p.d('lng')), width: 36, height: 36, child: const PinMarker(color: kSwap, icon: Icons.battery_charging_full_rounded)),
                  ]),
                ),
              ),
              SectionHeader('${packs.length} charged pack${packs.length == 1 ? '' : 's'} within 20 km'),
              if (packs.isEmpty) Text('No matching packs nearby right now. List your spare pack to help others.', style: TextStyle(color: Theme.of(context).hintColor)),
              for (final p in packs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    onTap: () => push(context, SwapRequestScreen(pack: p)).then((_) => reload()),
                    child: Row(children: [
                      ScoreRing(value: p.d('chargePct') / 100, center: '${p.i('chargePct')}%', size: 52, color: kSwap),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.s('ownerName'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('${p.s('area')} · ${km(p.d('distanceKm'))} · ★ ${p.d('rating')} · ${p.i('swaps')} swaps', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, children: [Tag('Health ${p.i('sohPct')}% (declared)', color: kInfo), Tag(inr(p.d('fee')), color: kPurple)]),
                      ])),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ),
                ),
              const Phase2Note('Verified battery health read from the pack over Bluetooth, owner KYC, deposit escrow, damage insurance and partner swap stations come in Phase 2.'),
            ]);
          },
        ),
    ]);
  }
}

class SwapRequestScreen extends StatefulWidget {
  final J pack;
  const SwapRequestScreen({super.key, required this.pack});
  @override
  State<SwapRequestScreen> createState() => _SwapRequestScreenState();
}

class _SwapRequestScreenState extends State<SwapRequestScreen> {
  double myPct = 10;

  @override
  Widget build(BuildContext context) {
    final p = widget.pack;
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Request a swap')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(p.s('modelName'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        Text('${p.s('ownerName')} · ${p.s('area')}', style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: StatTile('Their pack', '${p.i('chargePct')}%', Icons.battery_full_rounded, color: kSwap)),
          const SizedBox(width: 8),
          Expanded(child: StatTile('Health', '${p.i('sohPct')}%', Icons.health_and_safety_rounded, color: kInfo)),
          const SizedBox(width: 8),
          Expanded(child: StatTile('Swap fee', inr(p.d('fee')), Icons.currency_rupee_rounded, color: kPurple)),
        ]),
        if (p.s('notes').isNotEmpty) ...[const SizedBox(height: 10), Panel(child: Text('“${p.s('notes')}”'))],
        const SectionHeader('Your pack'),
        SocSlider(label: 'Charge left in your pack', value: myPct, min: 0, max: 60, onChanged: (x) => setState(() => myPct = x)),
        Panel(
          color: kAccent.withValues(alpha: .1),
          child: const Text('You leave your pack with the owner as collateral and get it back fully charged when you swap back within 24 hours. No deposit is charged in Phase 1.', style: TextStyle(fontSize: 12.5)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => openNavigation(p.d('lat'), p.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Directions to pickup point')),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('Request swap', icon: Icons.swap_horiz_rounded, color: kSwap, onPressed: () async {
            final r = await app.api.post('/swap/requests', {'packId': p.s('id'), 'model': p.s('model'), 'myPackPct': myPct.round()});
            if (!mounted) return;
            replace(context, SwapTrackScreen(requestId: r.m('request').s('id')));
          }),
        ),
      ),
    );
  }
}

class SwapTrackScreen extends StatefulWidget {
  final String requestId;
  const SwapTrackScreen({super.key, required this.requestId});
  @override
  State<SwapTrackScreen> createState() => _SwapTrackScreenState();
}

class _SwapTrackScreenState extends State<SwapTrackScreen> {
  J? data;
  Timer? t;

  @override
  void initState() {
    super.initState();
    _poll();
    t = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final r = await context.read<AppState>().api.get('/swap/requests/${widget.requestId}');
      if (mounted) setState(() => data = r);
    } catch (_) {}
  }

  Future<void> _swapped(J q) async {
    final app = context.read<AppState>();
    final r = await push<J>(context, CheckoutScreen(title: 'Swap fee', amount: q.d('fee'), lines: [('C2C battery swap', q.d('fee'))], note: 'Pay after you have exchanged packs.', onPay: (p) => app.api.post('/swap/requests/${widget.requestId}/swapped', p)));
    if (r != null) {
      await app.refreshQuiet();
      _poll();
    }
  }

  Future<void> _return() async {
    int rating = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Swapped back?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Confirm you have your own pack back. Rate the owner:'),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) IconButton(onPressed: () => set(() => rating = i), icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: kAccent, size: 30))]),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm'))],
        ),
      ),
    );
    if (ok == true && mounted) {
      await guard(context, () async {
        await context.read<AppState>().api.post('/swap/requests/${widget.requestId}/return', {'rating': rating});
        await _poll();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final q = data!.m('request');
    final p = q.m('pack');
    final owner = data!.b('isOwner');
    final st = q.s('status');
    final steps = ['requested', 'accepted', 'swapped', 'completed'];
    final idx = steps.indexOf(st);
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Battery swap')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          for (var i = 0; i < steps.length; i++) ...[
            Column(children: [
              CircleAvatar(radius: 14, backgroundColor: idx >= 0 && i <= idx ? kSwap : Colors.grey.shade300, child: Icon(i < idx || st == 'completed' ? Icons.check : Icons.circle, size: 14, color: Colors.white)),
              const SizedBox(height: 4),
              Text(const ['Requested', 'Accepted', 'Swapped', 'Returned'][i], style: TextStyle(fontSize: 10.5, fontWeight: i == idx ? FontWeight.w800 : FontWeight.w500)),
            ]),
            if (i < steps.length - 1) Expanded(child: Container(height: 3, margin: const EdgeInsets.only(bottom: 16), color: idx >= 0 && i < idx ? kSwap : Colors.grey.shade300)),
          ],
        ]),
        const SizedBox(height: 16),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(q.s('modelName'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 4),
          Text(owner ? 'Requested by ${q.s('requesterName')} · their pack at ${q.i('myPackPct')}%' : '${p.s('ownerName')} · ${p.s('area')} · pack at ${p.i('chargePct')}%', style: TextStyle(color: Theme.of(context).hintColor)),
          const Divider(height: 22),
          KV('Swap fee', inr(q.d('fee'))),
          if (q.has('returnBy')) KV('Swap back by', fmtFull(q.s('returnBy')), bold: true),
        ])),
        const SizedBox(height: 12),
        if (st == 'requested' && !owner) const Row(children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)), SizedBox(width: 12), Expanded(child: Text('Waiting for the owner to accept…', style: TextStyle(fontWeight: FontWeight.w700)))]),
        if (st == 'requested' && owner)
          Row(children: [
            Expanded(child: BusyButton('Decline', outlined: true, onPressed: () async { await app.api.post('/swap/requests/${widget.requestId}/decline'); _poll(); })),
            const SizedBox(width: 8),
            Expanded(child: BusyButton('Accept', color: kSwap, onPressed: () async { await app.api.post('/swap/requests/${widget.requestId}/accept'); _poll(); })),
          ]),
        if (st == 'accepted' || st == 'swapped')
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              const Text('Swap code', style: TextStyle(color: Colors.white70)),
              Text(q.s('code'), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: 8)),
              Text(owner ? 'Ask the rider for this code before handing over your pack' : 'Show this code to ${p.s('ownerName')} at the pickup point', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            ]),
          ),
        const SizedBox(height: 12),
        if (st == 'accepted' && !owner) ...[
          OutlinedButton.icon(onPressed: () => openNavigation(p.d('lat'), p.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Directions')),
          const SizedBox(height: 8),
          BusyButton('Packs exchanged · pay ${inr(q.d('fee'))}', icon: Icons.swap_horiz_rounded, color: kSwap, onPressed: () => _swapped(q)),
        ],
        if (st == 'swapped' && !owner) BusyButton('I swapped back', icon: Icons.task_alt_rounded, color: kSwap, onPressed: _return),
        if (st == 'completed') Panel(color: kSwap.withValues(alpha: .1), child: Text('Completed. Both riders have their own packs back${q.has('rating') ? ' · you rated ${q.i('rating')}★' : ''}.', style: const TextStyle(fontWeight: FontWeight.w700))),
        if (st == 'declined' || st == 'cancelled') Panel(child: Text('This swap was ${st == 'declined' ? 'declined by the owner' : 'cancelled'}.')),
        if (q.has('invoiceId') && !owner) TextButton.icon(onPressed: () => push(context, InvoiceDetailScreen(invoiceId: q.s('invoiceId'))), icon: const Icon(Icons.receipt_long_rounded), label: const Text('View invoice')),
        if ((st == 'requested' || st == 'accepted') && !owner) ...[
          const SizedBox(height: 8),
          BusyButton('Cancel swap', outlined: true, onPressed: () async {
            if (!await confirm(context, 'Cancel this swap?', 'The owner will be told.', ok: 'Cancel swap', danger: true)) return;
            await app.api.post('/swap/requests/${widget.requestId}/cancel');
            _poll();
          }),
        ],
        const SectionHeader('Timeline'),
        for (final e in q.l('timeline').reversed) ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.circle, size: 10, color: statusColor(e.s('status'))), title: Text(e.s('text')), trailing: Text(fmtTime(e.s('at')))),
      ]),
    );
  }
}

class _MySwaps extends StatelessWidget {
  const _MySwaps();
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return AsyncView<J>(
      load: () => app.api.get('/swap/mine'),
      poll: const Duration(seconds: 6),
      builder: (c, d, reload) => ListView(padding: const EdgeInsets.all(16), children: [
        Panel(
          color: kSwap.withValues(alpha: .08),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Have a spare charged pack?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('List it and earn a swap fee when a nearby rider runs low.'),
            const SizedBox(height: 10),
            FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: kSwap, foregroundColor: Colors.white), onPressed: () => push(context, const ListPackScreen()).then((_) => reload()), icon: const Icon(Icons.add_rounded), label: const Text('List a spare pack')),
          ]),
        ),
        const SectionHeader('My swaps'),
        if (d.l('requests').isEmpty) Text('No swaps yet.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final q in d.l('requests')) _reqTile(context, q, reload),
        const SectionHeader('Requests for my packs'),
        if (d.l('incoming').isEmpty) Text('No requests yet.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final q in d.l('incoming')) _reqTile(context, q, reload, incoming: true),
        const SectionHeader('My listed packs'),
        if (d.l('listings').isEmpty) Text('No packs listed.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final p in d.l('listings'))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconCircle(Icons.battery_charging_full_rounded, kSwap),
            title: Text(p.s('modelName')),
            subtitle: Text('${p.i('chargePct')}% · health ${p.i('sohPct')}% · ${inr(p.d('fee'))} · ${p.s('area')}'),
            trailing: Switch(value: p.b('available'), onChanged: (v) => guard(context, () async { await app.api.put('/swap/packs/${p.s('id')}', {'available': v}); await reload(); })),
          ),
      ]),
    );
  }

  Widget _reqTile(BuildContext context, J q, Future<void> Function() reload, {bool incoming = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
          padding: const EdgeInsets.all(12),
          onTap: () => push(context, SwapTrackScreen(requestId: q.s('id'))).then((_) => reload()),
          child: Row(children: [
            const IconCircle(Icons.swap_horiz_rounded, kSwap),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(incoming ? q.s('requesterName') : q.m('pack').s('ownerName'), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${q.s('modelName')} · ${fmtDate(q.s('createdAt'))}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ])),
            StatusTag(q.s('status')),
          ]),
        ),
      );
}

class ListPackScreen extends StatefulWidget {
  const ListPackScreen({super.key});
  @override
  State<ListPackScreen> createState() => _ListPackScreenState();
}

class _ListPackScreenState extends State<ListPackScreen> {
  List<J> models = [];
  String? model;
  double charge = 100, soh = 90, fee = 49;
  final area = TextEditingController();
  final notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    model = _savedModel(app);
    app.api.get('/swap/models').then((r) => setState(() => models = r.l('models'))).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('List a spare pack')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          value: models.any((m) => m.s('id') == model) ? model : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Pack model'),
          items: [for (final m in models) DropdownMenuItem(value: m.s('id'), child: Text(m.s('name'), overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => model = v),
        ),
        const SizedBox(height: 10),
        SocSlider(label: 'Charge now', value: charge, min: 50, max: 100, onChanged: (x) => setState(() => charge = x)),
        SocSlider(label: 'Battery health (as shown on your scooter app)', value: soh, min: 60, max: 100, onChanged: (x) => setState(() => soh = x)),
        Row(children: [const Text('Swap fee'), Expanded(child: Slider(value: fee, min: 20, max: 200, divisions: 18, onChanged: (x) => setState(() => fee = x))), Text(inr(fee), style: const TextStyle(fontWeight: FontWeight.w800))]),
        TextField(controller: area, decoration: const InputDecoration(labelText: 'Pickup area (e.g. Guindy bus stop)')),
        const SizedBox(height: 10),
        TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notes (timings, landmark)')),
        const Phase2Note('In Phase 2 the app reads the real charge and health from the pack over Bluetooth, and listings require KYC.'),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('List my pack', icon: Icons.check_rounded, color: kSwap, onPressed: () async {
            if (model == null) throw ApiException('Choose the pack model');
            await app.api.post('/swap/packs', {...app.loc, 'model': model, 'chargePct': charge.round(), 'sohPct': soh.round(), 'fee': fee.round(), 'area': area.text.trim(), 'notes': notes.text.trim()});
            if (!mounted) return;
            snack(context, 'Your pack is listed');
            Navigator.pop(context);
          }),
        ),
      ),
    );
  }
}
