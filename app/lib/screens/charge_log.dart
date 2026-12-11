import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// Log a charge done at a station. Charging itself is started and stopped on the charger
/// (or the operator's app); EasyEV records it so history, budget and battery care stay accurate.
class LogChargeScreen extends StatefulWidget {
  final String? stationId;
  final String? stationName;
  final String? bookingId;
  const LogChargeScreen({super.key, this.stationId, this.stationName, this.bookingId});
  @override
  State<LogChargeScreen> createState() => _LogChargeScreenState();
}

class _LogChargeScreenState extends State<LogChargeScreen> {
  static const other = '__other';
  List<J> stations = [];
  String? stationId;
  final otherName = TextEditingController();
  final kwh = TextEditingController();
  final amount = TextEditingController();
  final minutes = TextEditingController();
  String type = 'DC';
  double endSoc = 80;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    stationId = widget.stationId;
    endSoc = ((app.activeVehicle?.d('soc') ?? 40) + 30).clamp(5, 100).toDouble();
    if (widget.stationId == null) {
      app.api.get('/stations', app.loc).then((r) {
        if (mounted) setState(() => stations = r.l('stations').take(25).toList());
      }).catchError((_) {});
    }
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final e = double.tryParse(kwh.text.trim());
    final a = double.tryParse(amount.text.trim());
    if (stationId == null) throw ApiException('Choose where you charged');
    if (e == null || e <= 0) throw ApiException('Enter the kWh charged');
    if (a == null) throw ApiException('Enter the amount you paid');
    await app.api.post('/charges/log', {
      if (stationId != other) 'stationId': stationId,
      if (stationId == other) 'stationName': otherName.text.trim().isEmpty ? 'Home / other charger' : otherName.text.trim(),
      'energyKwh': e,
      'amount': a,
      'minutes': int.tryParse(minutes.text.trim()) ?? 0,
      'endSoc': endSoc.round(),
      'chargerType': type,
      'bookingId': widget.bookingId,
    });
    await app.loadMe();
    if (!mounted) return;
    snack(context, 'Charge saved to your history');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.read<AppState>().activeVehicle;
    final e = double.tryParse(kwh.text.trim()) ?? 0;
    final a = double.tryParse(amount.text.trim()) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Log a charge')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Text('Start and stop charging on the charger or the operator app. Then note it here so your history, budget and battery care stay accurate.', style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 16),
        if (widget.stationId != null)
          Panel(padding: const EdgeInsets.all(14), child: Row(children: [const Icon(Icons.ev_station_rounded), const SizedBox(width: 10), Expanded(child: Text(widget.stationName ?? 'This station', style: const TextStyle(fontWeight: FontWeight.w500)))]))
        else ...[
          DropdownButtonFormField<String>(
            value: stationId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Where did you charge?', prefixIcon: Icon(Icons.ev_station_rounded)),
            items: [
              for (final s in stations) DropdownMenuItem(value: s.s('id'), child: Text('${s.s('name')} · ${km(s.d('distanceKm'))}', overflow: TextOverflow.ellipsis)),
              const DropdownMenuItem(value: other, child: Text('Home / other charger')),
            ],
            onChanged: (x) => setState(() => stationId = x),
          ),
          if (stationId == other) ...[
            const SizedBox(height: 10),
            TextField(controller: otherName, decoration: const InputDecoration(labelText: 'Charger name (optional)')),
          ],
        ],
        const SizedBox(height: 14),
        SegmentedButton<String>(segments: const [ButtonSegment(value: 'DC', label: Text('DC fast')), ButtonSegment(value: 'AC', label: Text('AC'))], selected: {type}, onSelectionChanged: (x) => setState(() => type = x.first)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: TextField(controller: kwh, onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Energy', suffixText: 'kWh'))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: amount, onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount paid', prefixText: '₹ '))),
        ]),
        const SizedBox(height: 10),
        TextField(controller: minutes, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Time on the charger (optional)', suffixText: 'min')),
        const SizedBox(height: 12),
        SocSlider(label: 'Battery after charging', value: endSoc, min: 1, max: 100, onChanged: (x) => setState(() => endSoc = x)),
        if (e > 0 && a > 0)
          Panel(padding: const EdgeInsets.all(14), child: Row(children: [
            const Icon(Icons.calculate_outlined),
            const SizedBox(width: 10),
            Expanded(child: Text('₹${(a / e).toStringAsFixed(1)} per kWh${v != null ? ' · about ${(e * .92 / v.d('batteryKwh') * 100).round()}% of your battery' : ''}', style: const TextStyle(fontWeight: FontWeight.w500))),
          ])),
        const Phase2Note('Starting and stopping a charge from the app needs the charger operator (OCPP/OCPI) or a car connection. Phase 2 adds this, so charges are recorded automatically.'),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: BusyButton('Save charge', icon: Icons.check_rounded, onPressed: _save))),
    );
  }
}

/// Details of one charge in the history.
class ChargeDetailScreen extends StatelessWidget {
  final J session;
  const ChargeDetailScreen({super.key, required this.session});
  @override
  Widget build(BuildContext context) {
    final s = session;
    final manual = s.s('source') == 'manual';
    return Scaffold(
      appBar: AppBar(title: const Text('Charge details')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(s.s('stationName', 'Charger'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
        const SizedBox(height: 4),
        Row(children: [Text(fmtFull(s.s('endedAt')), style: TextStyle(color: Theme.of(context).hintColor)), const SizedBox(width: 8), if (manual) const LimeBadge('Logged by you')]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: StatTile('Energy', '${s.d('energyKwh')} kWh', Icons.electric_bolt_rounded, color: kInfo)),
          const SizedBox(width: 8),
          Expanded(child: StatTile('Paid', inr(s.d('total')), Icons.currency_rupee_rounded, color: kBrand)),
        ]),
        const SizedBox(height: 12),
        Panel(child: Column(children: [
          KV('Charger', s.s('chargerType')),
          KV('Battery', '${s.i('startSoc')}% → ${s.i('endSoc')}%'),
          if (s.i('minutes') > 0) KV('Time', mins(s.i('minutes'))),
          KV('Price per kWh', '₹${s.d('ratePerKwh')}'),
          if (s.d('gst') > 0) KV('GST included', inr(s.d('gst'))),
        ])),
      ]),
    );
  }
}
