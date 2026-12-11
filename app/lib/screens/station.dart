import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'charge_log.dart';

Future<void> openNavigation(double lat, double lng) async {
  final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class StationDetailScreen extends StatefulWidget {
  final String stationId;
  const StationDetailScreen({super.key, required this.stationId});
  @override
  State<StationDetailScreen> createState() => _StationDetailScreenState();
}

class _StationDetailScreenState extends State<StationDetailScreen> {
  J? data;
  String? error;
  int step = 10;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    // Cost is shown per step of battery: drivers rarely know where they will stop.
    final startSoc = (app.activeVehicle?.d('soc') ?? 30).clamp(10, 90 - step).round();
    final targetSoc = startSoc + step;
    try {
      final r = await app.api.get('/stations/${widget.stationId}', {...app.loc, 'startSoc': startSoc, 'targetSoc': targetSoc});
      if (mounted) setState(() {
        data = r;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data == null) {
      return Scaffold(appBar: AppBar(), body: error != null ? ErrorBox(message: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final s = data!.m('station');
    final v = data!.mo('vehicle');
    final rel = s.m('reliability');
    final wait = s.m('wait');
    final myQ = data!.mo('myQueue');
    // One row per charger type and power: identical chargers give identical estimates.
    final seen = <String>{};
    final estimates = data!.l('estimates').where((e) => seen.add('${e.s('chargerType')}${e.d('powerKw')}')).toList()
      ..sort((a, b) => a.d('powerKw').compareTo(b.d('powerKw')));
    final compatible = v == null ? <String>[] : v.ls('connectors');
    return Scaffold(
      appBar: AppBar(title: Text(s.s('providerName')), actions: [
        IconButton(onPressed: () => SharePlus.instance.share(ShareParams(text: '${s.s('name')}, ${s.s('address')}\nhttps://maps.google.com/?q=${s.d('lat')},${s.d('lng')}')), icon: const Icon(Icons.share_outlined)),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 110), children: [
          Text(s.s('name'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(s.s('address'), style: TextStyle(color: Theme.of(context).hintColor)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Tag('★ ${s.d('rating')} (${s.i('reviewCount')})', color: kAccent),
            if (s.has('distanceKm')) Tag(km(s.d('distanceKm')), color: kInfo, icon: Icons.near_me_rounded),
            Tag(s.s('openHours'), color: Colors.blueGrey, icon: Icons.schedule_rounded),
            ReliabilityBadge(rel),
            if (s.b('covered')) const Tag('Covered parking', color: Colors.teal, icon: Icons.roofing_rounded),
            if (s.mo('renewable') != null) Tag('${s.m('renewable').i('solarPct')}% ${s.m('renewable').s('source')}', color: const Color(0xFF059669), icon: Icons.solar_power_rounded),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => openNavigation(s.d('lat'), s.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Navigate'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:${s.s('phone').replaceAll(' ', '')}')), icon: const Icon(Icons.call_rounded), label: const Text('Call'))),
          ]),
          SectionHeader('Chargers · live', action: 'Refresh', onAction: _load),
          for (final c in s.l('chargers')) _chargerRow(c, compatible),
          const SectionHeader('Waiting time'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconCircle(Icons.hourglass_bottom_rounded, wait.i('minutes') == 0 ? const Color(0xFF16A34A) : kWarn),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(wait.s('label'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('${s.i('queue')} in queue · avg session ${s.i('avgSessionMin')} min · predicted from live status', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                ])),
              ]),
              const SizedBox(height: 12),
              if (myQ != null)
                Row(children: [
                  Expanded(child: Text(myQ.s('status') == 'ready' ? '✅ A charger is held for you!' : 'You are #${myQ.i('position')} · ~${myQ.i('estWaitMin')} min', style: const TextStyle(fontWeight: FontWeight.w700))),
                  TextButton(onPressed: () => guard(context, () async { await context.read<AppState>().api.delete('/queue/${myQ.s('id')}'); await _load(); }), child: const Text('Leave')),
                ])
              else
                BusyButton('Join smart queue · notify me', icon: Icons.notifications_active_outlined, outlined: true, onPressed: () async {
                  final r = await context.read<AppState>().api.post('/stations/${s.s('id')}/queue');
                  if (mounted) snack(context, 'You are #${r.m('entry').i('position')} in the queue. We\'ll notify you.');
                  await _load();
                }),
            ]),
          ),
          if (v != null) ...[
            const SectionHeader('Cost & time per charge'),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('How much of your ${v.d('batteryKwh')} kWh battery do you want to add?', style: TextStyle(color: Theme.of(context).hintColor)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, children: [
                  for (final x in [10, 20, 30, 50]) ChoiceChip(label: Text('+$x%'), selected: step == x, onSelected: (_) { setState(() => step = x); _load(); }),
                ]),
                for (final e in estimates) _estimateRow(e),
                if (estimates.isEmpty) const Text('No charger here supports your EV.'),
              ]),
            ),
          ],
          const SectionHeader('Tariff'),
          Panel(
            child: Column(children: [
              KV('DC fast charging', '₹${s.m('tariff').d('perKwhDc')}/kWh'),
              KV('AC charging', '₹${s.m('tariff').d('perKwhAc')}/kWh'),
              KV('Service fee', inr(s.m('tariff').d('serviceFee'))),
              KV('Parking', s.m('tariff').d('parkingFee') == 0 ? 'Free' : inr(s.m('tariff').d('parkingFee'))),
              KV('Idle fee after full', '₹${s.m('tariff').d('idleFeePerMin')}/min'),
              if (s.m('tariff').i('offPeakDiscountPct') > 0) KV('Off-peak (10 PM–6 AM)', '−${s.m('tariff').i('offPeakDiscountPct')}% energy', color: kBrand),
              const KV('GST', '18% on total'),
            ]),
          ),
          const SectionHeader('Reliability'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ScoreRing(value: rel.d('score') / 100, center: '${rel.i('score')}', sub: rel.s('label'), size: 76, color: rel.i('score') >= 75 ? kBrand : kWarn),
                const SizedBox(width: 16),
                Expanded(child: Column(children: [
                  KV('Uptime (30 days)', '${rel.d('uptime30d')}%'),
                  KV('Successful sessions', '${rel.d('successRate')}%'),
                  KV('Faults (30 days)', '${rel.i('faults30d')}'),
                  KV('Open reports', '${rel.i('openFaults')}', color: rel.i('openFaults') > 0 ? kDanger : null),
                ])),
              ]),
              const SizedBox(height: 10),
              const Phase2Note('Reliability trend charts and live operator status feeds (OCPI) come in Phase 2.'),
              OutlinedButton.icon(
                onPressed: () => push(context, ReportFaultScreen(station: s)).then((_) => _load()),
                icon: const Icon(Icons.report_problem_outlined),
                label: const Text('Report a fault'),
              ),
            ]),
          ),
          if (s.ls('amenities').isNotEmpty) ...[
            const SectionHeader('Nearby while you charge'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [for (final a in s.ls('amenities')) Chip(avatar: Icon(amenityIcon(a), size: 18), label: Text(amenityLabel(a)))]),
              if (estimates.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(_gainText(estimates.last), style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ])),
          ],
          SectionHeader('Reviews', action: 'Write a review', onAction: () => _review(s)),
          for (final r in data!.l('reviews'))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Text(r.s('name'), style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(width: 8), Text('★' * r.i('rating'), style: const TextStyle(color: kAccent)), const Spacer(), Text(ago(r.s('createdAt')), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))]),
                  if (r.s('text').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.s('text'))),
                ]),
              ),
            ),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: v == null ? null : () => push(context, LogChargeScreen(stationId: s.s('id'), stationName: s.s('name'))).then((_) => _load()), icon: const Icon(Icons.edit_note_rounded), label: const Text('Log a charge'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton.icon(onPressed: v == null ? null : () => push(context, BookingCreateScreen(stationId: s.s('id'))).then((_) => _load()), icon: const Icon(Icons.event_available_rounded), label: const Text('Reserve slot'))),
          ]),
        ),
      ),
    );
  }

  Widget _chargerRow(J c, List<String> compatible) {
    final ok = compatible.isEmpty || compatible.contains(c.s('connector'));
    final st = c.s('status');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          IconCircle(c.s('type') == 'DC' ? Icons.flash_on_rounded : Icons.power_rounded, statusColor(st)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c.s('label')} · ${c.s('connector')} · ${c.d('powerKw')} kW ${c.s('type')}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(ok ? (c.s('statusSource') == 'user' ? 'Reported faulty by a driver' : 'Fits your EV') : 'Not compatible with your EV', style: TextStyle(fontSize: 12, color: ok ? Theme.of(context).hintColor : kDanger)),
          ])),
          StatusTag(st),
        ]),
      ),
    );
  }

  String _gainText(J e) {
    final span = (e.i('targetSoc') - e.i('startSoc')).clamp(1, 100);
    final perMin = span / e.d('minutes', 1).clamp(1, 10000);
    final g30 = (perMin * 30).clamp(0, 100).round(), g60 = (perMin * 60).clamp(0, 100).round();
    return 'In 30 min here you add about $g30% · in 1 hour about $g60%.';
  }

  Widget _estimateRow(J e) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .06), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Row(children: [
            Text('${e.s('chargerType')} · ${e.d('powerKw')} kW', style: const TextStyle(fontWeight: FontWeight.w800)),
            if (e.b('offPeak')) const Padding(padding: EdgeInsets.only(left: 6), child: Tag('Off-peak', color: kAccent)),
            const Spacer(),
            Text(inr(e.d('energyCost') * 1.18), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ]),
          const SizedBox(height: 6),
          KV('Energy', '${e.d('energyKwh')} kWh × ₹${e.d('ratePerKwh')} + GST'),
          KV('Time on the charger', mins(e.i('minutes'))),
          KV('Range added', '~${e.i('rangeAddedKm')} km'),
          if (e.d('serviceFee') + e.d('parkingFee') > 0) KV('Per-visit fee (once)', inr((e.d('serviceFee') + e.d('parkingFee')) * 1.18)),
          KV('Battery wear cost', '${inr(e.d('batteryWearCost'))} · stress ×${e.d('batteryStress')}', color: e.d('batteryStress') > 1.2 ? kWarn : kBrand),
        ]),
      );

  Future<void> _review(J s) async {
    int rating = 5;
    final text = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Rate ${s.s('name')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) IconButton(onPressed: () => set(() => rating = i), icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: kAccent, size: 36))]),
            TextField(controller: text, maxLines: 3, decoration: const InputDecoration(hintText: 'How was your charging experience?')),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Submit')),
          ]),
        ),
      ),
    );
    if (ok == true && mounted) {
      await guard(context, () async {
        await context.read<AppState>().api.post('/stations/${s.s('id')}/reviews', {'rating': rating, 'text': text.text});
        await _load();
        if (mounted) snack(context, 'Thanks for your review!');
      });
    }
  }
}

/// FR13 fault reporting.
class ReportFaultScreen extends StatefulWidget {
  final J station;
  final String? chargerId;
  const ReportFaultScreen({super.key, required this.station, this.chargerId});
  @override
  State<ReportFaultScreen> createState() => _ReportFaultScreenState();
}

class _ReportFaultScreenState extends State<ReportFaultScreen> {
  String? charger;
  String category = 'not_starting';
  final note = TextEditingController();
  String? photo;
  static const cats = {'not_starting': 'Charger won\'t start', 'connector_damaged': 'Connector / cable damaged', 'slow_charging': 'Charging very slow', 'payment': 'Payment / app issue', 'blocked_bay': 'Bay blocked by a non-EV', 'display': 'Screen / display issue', 'other': 'Something else'};

  @override
  void initState() {
    super.initState();
    charger = widget.chargerId ?? widget.station.l('chargers').firstOrNull?.s('id');
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 60);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() => photo = 'data:image/jpeg;base64,${base64Encode(bytes)}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Report a fault')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.station.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 4),
          Text('Your report updates the station\'s reliability score live and alerts the operator.', style: TextStyle(color: Theme.of(context).hintColor)),
          const SectionHeader('Which charger?'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final c in widget.station.l('chargers')) ChoiceChip(label: Text('${c.s('label')} · ${c.s('connector')}'), selected: charger == c.s('id'), onSelected: (_) => setState(() => charger = c.s('id')))]),
          const SectionHeader('What\'s wrong?'),
          for (final e in cats.entries) RadioListTile<String>(value: e.key, groupValue: category, onChanged: (v) => setState(() => category = v!), title: Text(e.value), dense: true, contentPadding: EdgeInsets.zero),
          TextField(controller: note, maxLines: 3, decoration: const InputDecoration(hintText: 'Add details (optional)')),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => guard(context, _pick), icon: Icon(photo == null ? Icons.photo_camera_outlined : Icons.check_circle, color: photo == null ? null : kBrand), label: Text(photo == null ? 'Add a photo (optional)' : 'Photo attached')),
          const SizedBox(height: 20),
          BusyButton('Submit report', icon: Icons.send_rounded, onPressed: () async {
            final r = await context.read<AppState>().api.post('/faults', {'stationId': widget.station.s('id'), 'chargerId': charger, 'category': category, 'note': note.text, 'photo': photo});
            if (!mounted) return;
            snack(context, 'Reported. Reliability is now ${r.m('reliability').i('score')}/100.');
            Navigator.pop(context);
          }),
        ]),
      );
}
