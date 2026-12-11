import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'shell.dart';

/// FR02 EV registration + vehicle verification (RC upload, admin review).
class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('My EVs')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => push(context, const AddVehicleScreen()), icon: const Icon(Icons.add), label: const Text('Add EV')),
      body: RefreshIndicator(
        onRefresh: app.loadMe,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
          if (app.vehicles.isEmpty) const EmptyBox(icon: Icons.directions_car_outlined, title: 'No vehicles yet'),
          for (final v in app.vehicles) Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(context, app, v)),
        ]),
      ),
    );
  }

  Widget _card(BuildContext context, AppState app, J v) {
    final active = v.s('id') == app.activeVehicle?.s('id');
    final ver = v.m('verification').s('status', 'not_submitted');
    return Panel(
      color: active ? Theme.of(context).colorScheme.primary.withValues(alpha: .07) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconCircle(Icons.directions_car_filled_rounded, kBrand, size: 46),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${v.s('make')} ${v.s('model')}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(v.s('regNo', 'Registration not added'), style: TextStyle(color: Theme.of(context).hintColor)),
          ])),
          if (active) const Tag('Active', color: kBrand),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Tag('${v.d('batteryKwh')} kWh', color: kInfo),
          Tag(v.ls('connectors').join(' / '), color: kPurple),
          Tag(v.d('maxDcKw') > 0 ? 'DC ${v.d('maxDcKw').round()} kW' : 'AC only', color: kAccent),
          Tag('${v.i('soc')}% now', color: kBrand),
          if (v.b('v2l')) const Tag('V2L capable', color: Colors.teal),
          Tag(ver == 'verified' ? 'Verified' : ver == 'pending' ? 'Under review' : ver == 'rejected' ? 'Rejected' : 'Not verified', color: statusColor(ver == 'not_submitted' ? 'x' : ver)),
        ]),
        if (ver == 'rejected' && v.m('verification').s('note').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Reason: ${v.m('verification').s('note')}', style: const TextStyle(color: kDanger, fontSize: 12.5))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          if (!active) TextButton.icon(onPressed: () => guard(context, () async { await app.api.post('/vehicles/${v.s('id')}/activate'); await app.loadMe(); }), icon: const Icon(Icons.check_circle_outline), label: const Text('Use this EV')),
          if (ver != 'verified' && ver != 'pending') TextButton.icon(onPressed: () => push(context, VerificationScreen(vehicle: v)).then((_) => app.loadMe()), icon: const Icon(Icons.verified_user_outlined), label: const Text('Verify')),
          TextButton.icon(
            onPressed: () async {
              if (!await confirm(context, 'Remove ${v.s('model')}?', 'This removes the vehicle from your account.', ok: 'Remove', danger: true)) return;
              if (context.mounted) await guard(context, () async { await app.api.delete('/vehicles/${v.s('id')}'); await app.loadMe(); });
            },
            icon: const Icon(Icons.delete_outline, color: kDanger),
            label: const Text('Remove', style: TextStyle(color: kDanger)),
          ),
        ]),
      ]),
    );
  }
}

class AddVehicleScreen extends StatefulWidget {
  final bool onboarding;
  const AddVehicleScreen({super.key, this.onboarding = false});
  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  List<J> catalog = [];
  String? make;
  J? model;
  final reg = TextEditingController();
  final battery = TextEditingController();
  final dc = TextEditingController();
  final ac = TextEditingController();
  double soc = 60;
  final connectors = <String>{};
  int year = DateTime.now().year;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.get('/catalog/vehicles').then((r) => setState(() => catalog = r.l('catalog'))).catchError((e) {
      if (mounted) snack(context, '$e', error: true);
    });
  }

  void _pickModel(J m) {
    setState(() {
      model = m;
      battery.text = m.d('batteryKwh').toString();
      dc.text = m.d('maxDcKw').toString();
      ac.text = m.d('maxAcKw').toString();
      connectors
        ..clear()
        ..addAll(m.ls('connectors'));
    });
  }

  Future<void> _save() async {
    if (make == null || model == null) throw ApiException('Choose manufacturer and model');
    final app = context.read<AppState>();
    final r = await app.api.post('/vehicles', {
      'make': make,
      'model': model!.s('model'),
      'regNo': reg.text.trim().isEmpty ? null : reg.text.trim(),
      'soc': soc.round(),
      'purchaseYear': year,
      'batteryKwh': double.tryParse(battery.text),
      'maxDcKw': double.tryParse(dc.text),
      'maxAcKw': double.tryParse(ac.text),
      'connectors': connectors.toList(),
    });
    await app.loadMe();
    if (!mounted) return;
    final v = r.m('vehicle');
    final verify = await confirm(context, 'Verify your EV now?', 'Upload your RC to get a verified badge. Verified EVs can join the Rescue Circle and community charging.', ok: 'Verify now');
    if (!mounted) return;
    if (verify) {
      await push(context, VerificationScreen(vehicle: v));
    }
    if (!mounted) return;
    if (widget.onboarding) {
      resetTo(context, const HomeShell());
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final makes = catalog.map((c) => c.s('make')).toSet().toList();
    final models = catalog.where((c) => c.s('make') == make).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.onboarding ? 'Add your EV' : 'Add EV'), automaticallyImplyLeading: !widget.onboarding),
      body: catalog.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (widget.onboarding) Text('We use your EV\'s battery, connectors and charging speed to match chargers and protect battery health.', style: TextStyle(color: Theme.of(context).hintColor)),
              const SectionHeader('Manufacturer'),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final m in makes) ChoiceChip(label: Text(m), selected: make == m, onSelected: (_) => setState(() { make = m; model = null; }))]),
              if (make != null) ...[
                const SectionHeader('Model'),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final m in models) ChoiceChip(label: Text(m.s('model')), selected: model?.s('model') == m.s('model'), onSelected: (_) => _pickModel(m))]),
              ],
              if (model != null) ...[
                const SectionHeader('Specifications (edit if your variant differs)'),
                Row(children: [
                  Expanded(child: TextField(controller: battery, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Battery kWh'))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: dc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max DC kW'))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: ac, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max AC kW'))),
                ]),
                const SizedBox(height: 10),
                const Text('Connector types', style: TextStyle(fontWeight: FontWeight.w700)),
                Wrap(spacing: 8, children: [
                  for (final c in ['CCS2', 'Type 2', 'CHAdeMO', 'Bharat DC-001'])
                    FilterChip(label: Text(c), selected: connectors.contains(c), onSelected: (v) => setState(() => v ? connectors.add(c) : connectors.remove(c))),
                ]),
                const SectionHeader('Registration'),
                TextField(controller: reg, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Registration number (e.g. TN 09 EV 4521)', prefixIcon: Icon(Icons.pin_outlined))),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(value: year, decoration: const InputDecoration(labelText: 'Year of purchase'), items: [for (var y = DateTime.now().year; y >= 2018; y--) DropdownMenuItem(value: y, child: Text('$y'))], onChanged: (v) => setState(() => year = v!)),
                const SizedBox(height: 10),
                SocSlider(label: 'Current battery level', value: soc, min: 1, max: 100, onChanged: (x) => setState(() => soc = x)),
              ],
            ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            if (widget.onboarding) Expanded(child: TextButton(onPressed: () => resetTo(context, const HomeShell()), child: const Text('Skip for now'))),
            Expanded(flex: 2, child: BusyButton('Save EV', icon: Icons.check_rounded, onPressed: model == null ? null : _save)),
          ]),
        ),
      ),
    );
  }
}

class VerificationScreen extends StatefulWidget {
  final J vehicle;
  const VerificationScreen({super.key, required this.vehicle});
  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final reg = TextEditingController();
  final owner = TextEditingController();
  final vin = TextEditingController();
  String? doc;
  J? result;

  @override
  void initState() {
    super.initState();
    reg.text = widget.vehicle.s('regNo');
    owner.text = context.read<AppState>().user?.s('name') ?? '';
  }

  Future<void> _pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1400, imageQuality: 65);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() => doc = 'data:image/jpeg;base64,${base64Encode(b)}');
  }

  Future<void> _submit() async {
    if (doc == null) throw ApiException('Add a photo of your RC (front side)');
    final app = context.read<AppState>();
    final r = await app.api.post('/vehicles/${widget.vehicle.s('id')}/verification', {'regNo': reg.text.trim(), 'ownerName': owner.text.trim(), 'vin': vin.text.trim(), 'docImage': doc});
    await app.loadMe();
    setState(() => result = r.m('vehicle').m('verification'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Verify your EV')),
        body: result != null
            ? ListView(padding: const EdgeInsets.all(20), children: [
                const Icon(Icons.hourglass_top_rounded, size: 70, color: kInfo),
                const SizedBox(height: 10),
                const Text('Submitted for review', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('An EasyEV admin reviews your RC, usually within 24 hours. You will get a notification.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
                const SizedBox(height: 10),
                const Phase2Note('Instant verification through the VAHAN registry, OCR of the RC and VIN decoding come in Phase 2.'),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
              ])
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('${widget.vehicle.s('make')} ${widget.vehicle.s('model')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Why we check your RC', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 8),
                  for (final t in const [
                    ('What', 'That this EV is registered, matches the number plate, and is in your name (or you drive it).'),
                    ('Why', 'Other people meet you in person: Rescue Circle helpers, C2C battery-swap partners and community charger hosts only deal with verified owners. It also confirms the battery and connector so cost and range estimates are right.'),
                    ('How', 'Upload a photo of the RC front. An EasyEV admin compares the registration number, owner name and vehicle model, usually within 24 hours.'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 46, child: Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w800))),
                        Expanded(child: Text(t.$2, style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor))),
                      ]),
                    ),
                  Text('Without verification you can still find, compare and reserve chargers.', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                ])),
                const SizedBox(height: 16),
                TextField(controller: reg, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Registration number', prefixIcon: Icon(Icons.pin_outlined))),
                const SizedBox(height: 10),
                TextField(controller: owner, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Owner name as on RC', prefixIcon: Icon(Icons.badge_outlined))),
                const SizedBox(height: 10),
                TextField(controller: vin, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Chassis / VIN (optional)', prefixIcon: Icon(Icons.qr_code_rounded))),
                const SectionHeader('RC document'),
                Panel(
                  child: doc == null
                      ? Column(children: [
                          const Icon(Icons.document_scanner_outlined, size: 52),
                          const SizedBox(height: 8),
                          const Text('Photo of the front of your RC'),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(child: OutlinedButton.icon(onPressed: () => guard(context, () => _pick(ImageSource.camera)), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Camera'))),
                            const SizedBox(width: 8),
                            Expanded(child: OutlinedButton.icon(onPressed: () => guard(context, () => _pick(ImageSource.gallery)), icon: const Icon(Icons.photo_library_outlined), label: const Text('Gallery'))),
                          ]),
                        ])
                      : Column(children: [
                          ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(base64Decode(doc!.split(',').last), height: 180, fit: BoxFit.cover)),
                          TextButton(onPressed: () => setState(() => doc = null), child: const Text('Retake')),
                        ]),
                ),
                const SizedBox(height: 8),
                Text('Your document is only used for verification.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              ]),
        bottomNavigationBar: result != null ? null : SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: BusyButton('Submit for verification', icon: Icons.verified_user_rounded, onPressed: _submit))),
      );
}
