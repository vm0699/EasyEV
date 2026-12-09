import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'wallet.dart';

/// Plug in → scan / pick charger → set target → start.
class StartChargingScreen extends StatefulWidget {
  final String stationId;
  final String? chargerId;
  const StartChargingScreen({super.key, required this.stationId, this.chargerId});
  @override
  State<StartChargingScreen> createState() => _StartChargingScreenState();
}

class _StartChargingScreenState extends State<StartChargingScreen> {
  J? station;
  J? vehicle;
  String? chargerId;
  double startSoc = 30, targetSoc = 80;
  J? estimate;
  bool scanned = false;

  @override
  void initState() {
    super.initState();
    chargerId = widget.chargerId;
    scanned = widget.chargerId != null;
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final r = await app.api.get('/stations/${widget.stationId}', app.loc);
    vehicle = r.mo('vehicle');
    startSoc = (vehicle?.d('soc') ?? 30).clamp(1, 95);
    targetSoc = (app.user?.m('prefs').d('dailyTargetSoc', 80) ?? 80).clamp(startSoc + 1, 100);
    setState(() => station = r.m('station'));
    _estimate();
  }

  Future<void> _estimate() async {
    if (chargerId == null) return;
    try {
      final r = await context.read<AppState>().api.get('/stations/${widget.stationId}/estimate', {'chargerId': chargerId, 'startSoc': startSoc.round(), 'targetSoc': targetSoc.round()});
      setState(() => estimate = r.m('estimate'));
    } catch (_) {}
  }

  Future<void> _scan() async {
    final comp = vehicle?.ls('connectors') ?? [];
    final options = station!.l('chargers').where((c) => comp.contains(c.s('connector'))).toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Simulated QR scan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('Pick the charger whose QR you scanned. Phase 2 uses the camera + OCPP remote start.', style: TextStyle(color: Theme.of(context).hintColor)),
          const SizedBox(height: 10),
          for (final ch in options)
            ListTile(
              leading: Icon(Icons.qr_code_2_rounded, color: statusColor(ch.s('status'))),
              title: Text('${ch.s('label')} · ${ch.s('connector')} ${ch.d('powerKw')} kW'),
              subtitle: Text(titleCase(ch.s('status'))),
              onTap: () => Navigator.pop(c, ch.s('id')),
            ),
        ]),
      ),
    );
    if (picked != null) {
      setState(() {
        chargerId = picked;
        scanned = true;
      });
      _estimate();
    }
  }

  Future<void> _start() async {
    if (chargerId == null) throw ApiException('Scan or choose a charger first');
    final app = context.read<AppState>();
    await app.api.post('/sessions/start', {'stationId': widget.stationId, 'chargerId': chargerId, 'startSoc': startSoc.round(), 'targetSoc': targetSoc.round()});
    await app.refreshQuiet();
    if (mounted) replace(context, const LiveSessionScreen());
  }

  @override
  Widget build(BuildContext context) {
    if (station == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final ch = station!.l('chargers').where((c) => c.s('id') == chargerId).firstOrNull;
    final e = estimate;
    final cRate = e?.d('cRate') ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Start charging')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(station!.s('name'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        Panel(
          onTap: _scan,
          child: Row(children: [
            IconCircle(scanned ? Icons.check_rounded : Icons.qr_code_scanner_rounded, scanned ? kBrand : kInfo, size: 54),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ch == null ? 'Scan charger QR' : '${ch.s('label')} · ${ch.s('connector')} ${ch.d('powerKw')} kW', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(ch == null ? 'Plug in, then scan the code on the charger' : 'Status: ${titleCase(ch.s('status'))} · tap to change', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
            ])),
          ]),
        ),
        const SizedBox(height: 14),
        Panel(child: Column(children: [
          SocSlider(label: 'Battery now', value: startSoc, min: 1, max: 95, onChanged: (x) => setState(() { startSoc = x; if (targetSoc <= x) targetSoc = (x + 5).clamp(0, 100); })),
          SocSlider(label: 'Stop at', value: targetSoc, min: (startSoc + 1).clamp(2, 100), max: 100, onChanged: (x) => setState(() => targetSoc = x)),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _estimate, child: const Text('Update estimate'))),
        ])),
        if (e != null) ...[
          const SizedBox(height: 12),
          Panel(child: Column(children: [
            KV('Estimated cost', inr(e.d('total')), bold: true),
            KV('Time', mins(e.i('minutes'))),
            KV('Energy', '${e.d('energyKwh')} kWh at ₹${e.d('ratePerKwh')}'),
            KV('Range added', '~${e.i('rangeAddedKm')} km'),
            KV('Battery wear cost', inr(e.d('batteryWearCost')), color: e.d('batteryStress') > 1.2 ? kWarn : kBrand),
          ])),
          const SizedBox(height: 10),
          if (targetSoc > 85 || cRate > 0.8)
            Panel(
              color: kWarn.withValues(alpha: .1),
              child: Text(
                '${targetSoc > 85 ? 'Charging above 85% adds extra wear; 80% is best for daily use. ' : ''}${cRate > 0.8 ? 'This charger pushes ${cRate}C into your battery. Choose a slower charger if you have time.' : ''}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: BusyButton('Start charging', icon: Icons.bolt_rounded, onPressed: _start))),
    );
  }
}

/// Live session (simulated real-time; the backend accelerates charging ×60 for demos).
class LiveSessionScreen extends StatefulWidget {
  const LiveSessionScreen({super.key});
  @override
  State<LiveSessionScreen> createState() => _LiveSessionScreenState();
}

class _LiveSessionScreenState extends State<LiveSessionScreen> {
  J? session;
  bool loaded = false;
  Timer? t;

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
      final r = await context.read<AppState>().api.get('/sessions/active');
      if (mounted) setState(() {
        session = r.mo('session');
        loaded = true;
      });
    } catch (_) {}
  }

  Future<void> _stop() async {
    var s = session!;
    final app = context.read<AppState>();
    final before = s.m('live');
    if (!before.b('done') && !await confirm(context, 'Stop charging?', 'You are at ${before.d('soc').round()}%. Stop now and pay for ${before.d('energyKwh')} kWh?', ok: 'Stop')) return;
    t?.cancel();
    // Freeze the meter so the checkout amount is exactly what gets charged.
    try {
      s = (await app.api.post('/sessions/${s.s('id')}/halt')).m('session');
    } catch (e) {
      if (mounted) snack(context, '$e', error: true);
      t = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
      return;
    }
    final live = s.m('live');
    final credit = s.s('bookingId').isNotEmpty ? 50.0 : 0.0;
    final amount = (live.d('cost') - credit).clamp(1, 1e9).toDouble();
    if (!mounted) return;
    final res = await push<J>(
      context,
      CheckoutScreen(
        title: 'Pay for charging',
        amount: double.parse(amount.toStringAsFixed(2)),
        lines: [('Energy ${live.d('energyKwh')} kWh', live.d('energyCost')), ('Service fee', s.d('serviceFee')), ('GST 18%', live.d('cost') - live.d('energyCost') - s.d('serviceFee')), if (credit > 0) ('Reservation fee already paid', -credit)],
        note: 'Charging is paused. Go back to resume charging.',
        onPay: (p) => app.api.post('/sessions/${s.s('id')}/stop', p),
      ),
    );
    if (res == null) {
      await app.api.post('/sessions/${s.s('id')}/resume').catchError((_) => <String, dynamic>{});
      t = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
      return;
    }
    await app.refreshQuiet();
    if (mounted) replace(context, SessionSummaryScreen(session: res.m('session'), invoice: res.mo('invoice')));
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    if (session == null) {
      return Scaffold(appBar: AppBar(title: const Text('Charging')), body: const EmptyBox(icon: Icons.power_off_rounded, title: 'No active charging session', subtitle: 'Start a session from a station page.'));
    }
    final s = session!;
    final live = s.m('live');
    final done = live.b('done');
    final pct = ((live.d('soc') - s.d('startSoc')) / (s.d('targetSoc') - s.d('startSoc'))).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(title: const Text('Charging')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: Column(children: [
            Text(s.s('stationName'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
            Text('${s.s('connector')} · ${s.d('powerKw')} kW · ${s.s('vehicleName')}', style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 24),
            Stack(alignment: Alignment.center, children: [
              SizedBox(width: 220, height: 220, child: CircularProgressIndicator(value: live.d('soc') / 100, strokeWidth: 16, strokeCap: StrokeCap.round, color: done ? kBrand : kInfo, backgroundColor: kInfo.withValues(alpha: .12))),
              Column(children: [
                Icon(done ? Icons.check_circle_rounded : Icons.bolt_rounded, color: done ? kBrand : kAccent, size: 34),
                Text('${live.d('soc').round()}%', style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900)),
                Text(done ? 'Target reached' : '${live.d('powerNowKw')} kW now', style: TextStyle(color: Theme.of(context).hintColor)),
              ]),
            ]),
            const SizedBox(height: 10),
            Text('${s.i('startSoc')}% → ${s.i('targetSoc')}% · ${(pct * 100).round()}% of this session', style: TextStyle(color: Theme.of(context).hintColor)),
          ]),
        ),
        const SizedBox(height: 20),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.6,
          children: [
            StatTile('Energy delivered', '${live.d('energyKwh')} kWh', Icons.electric_bolt_rounded, color: kInfo),
            StatTile('Cost so far (incl. GST)', inr(live.d('cost'), paise: true), Icons.currency_rupee_rounded, color: kPurple),
            StatTile('Charging time', mins(live.i('minutes')), Icons.timer_outlined, color: kAccent),
            StatTile(done ? 'Done' : 'Time left', done ? 'Unplug now' : mins(live.i('remainingMin')), Icons.hourglass_bottom_rounded, color: kBrand),
          ],
        ),
        const SizedBox(height: 10),
        Panel(child: KV('Range added', '~${live.i('rangeAddedKm')} km')),
        const SizedBox(height: 10),
        Text('Demo mode: charging runs ×${s.i('demoSpeed')} faster than real time.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: BusyButton(done ? 'Finish & pay' : 'Stop charging', icon: done ? Icons.payments_rounded : Icons.stop_circle_rounded, color: done ? kBrand : kDanger, onPressed: _stop))),
    );
  }
}

class SessionSummaryScreen extends StatelessWidget {
  final J session;
  final J? invoice;
  const SessionSummaryScreen({super.key, required this.session, this.invoice});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final energy = s.d('energyKwh') > 0 ? s.d('energyKwh') : s.m('live').d('energyKwh');
    return Scaffold(
      appBar: AppBar(title: const Text('Session summary')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Center(child: Icon(Icons.verified_rounded, size: 72, color: kBrand)),
        const SizedBox(height: 8),
        Center(child: Text('${s.i('startSoc')}% → ${s.i('endSoc', s.i('targetSoc'))}%', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900))),
        Center(child: Text(s.s('stationName'), style: TextStyle(color: Theme.of(context).hintColor))),
        const SizedBox(height: 18),
        Panel(child: Column(children: [
          KV('Energy', '$energy kWh'),
          KV('Duration', mins(s.i('minutes'))),
          KV('Rate', '₹${s.d('ratePerKwh')}/kWh'),
          KV('Charger', '${s.s('connector')} · ${s.d('powerKw')} kW'),
          if (s.d('reservationCredit') > 0) KV('Reservation credit', '−${inr(s.d('reservationCredit'))}'),
          KV('Paid', inr(s.d('paid') > 0 ? s.d('paid') : s.d('total'), paise: true), bold: true),
          if (s.i('renewablePct') > 0) KV('Renewable energy', '${s.i('renewablePct')}%', color: kBrand),
          KV('Started', fmtFull(s.s('startedAt'))),
          KV('Ended', fmtFull(s.s('endedAt'))),
        ])),
        const SizedBox(height: 14),
        if (invoice != null || s.s('invoiceId').isNotEmpty)
          OutlinedButton.icon(onPressed: () => push(context, InvoiceDetailScreen(invoiceId: invoice?.s('id') ?? s.s('invoiceId'))), icon: const Icon(Icons.receipt_long_rounded), label: Text('View GST invoice ${invoice?.s('number') ?? ''}')),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: const Text('Done')),
      ]),
    );
  }
}
