import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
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

/// FR16 Community charging: private charger listing, reservation and payment.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(title: const Text('Community charging'), bottom: const TabBar(tabs: [Tab(text: 'Find a home charger'), Tab(text: 'Share my charger')])),
          body: const TabBarView(children: [_Find(), _Mine()]),
        ),
      );
}

class _Find extends StatelessWidget {
  const _Find();
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return AsyncView<J>(
      load: () => app.api.get('/community/chargers', app.loc),
      builder: (c, d, reload) {
        final list = d.l('chargers');
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: EvMap(zoom: 11.5, interactive: false, markers: [
                  for (final ch in list) Marker(point: LatLng(ch.d('lat'), ch.d('lng')), width: 36, height: 36, child: GestureDetector(onTap: () => push(context, CommunityDetailScreen(charger: ch)), child: const PinMarker(color: Color(0xFF0D9488), icon: Icons.home_rounded))),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Text('Private chargers shared by verified EV owners. Book a slot, pay in-app, host gets paid.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
            const SizedBox(height: 10),
            for (final ch in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  onTap: () => push(context, CommunityDetailScreen(charger: ch)),
                  child: Row(children: [
                    const IconCircle(Icons.home_rounded, Color(0xFF0D9488), size: 46),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ch.s('name'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${ch.s('area')} · ${km(ch.d('distanceKm'))} · ${ch.s('hours')}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, children: [
                        Tag('${ch.d('powerKw')} kW ${ch.s('connector')}', color: kInfo),
                        Tag('₹${ch.d('perKwh')}/kWh', color: kPurple),
                        Tag('★ ${ch.d('rating')}', color: kAccent),
                        if (ch.b('solar')) const Tag('Solar', color: kBrand, icon: Icons.solar_power_rounded),
                      ]),
                    ])),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _Mine extends StatelessWidget {
  const _Mine();
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return AsyncView<J>(
      load: () => app.api.get('/community/mine'),
      builder: (c, d, reload) => ListView(padding: const EdgeInsets.all(16), children: [
        Panel(
          color: const Color(0xFF0D9488).withValues(alpha: .1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Earn from your home charger', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('List your charger, set your price and hours. EasyEV handles bookings, payments and invoices.'),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => push(context, const ListChargerScreen()).then((_) => reload()), icon: const Icon(Icons.add_home_rounded), label: const Text('List my charger')),
          ]),
        ),
        const SectionHeader('My listings'),
        if (d.l('listings').isEmpty) Text('No listings yet.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final l in d.l('listings'))
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.home_rounded), title: Text(l.s('name')), subtitle: Text('${l.d('powerKw')} kW · ₹${l.d('perKwh')}/kWh · ${l.s('hours')}'), trailing: Tag(l.b('approved') ? 'Live' : 'Under review', color: l.b('approved') ? kBrand : kWarn)),
        const SectionHeader('Bookings on my chargers'),
        if (d.l('bookingsReceived').isEmpty) Text('No bookings yet.', style: TextStyle(color: Theme.of(context).hintColor)),
        for (final b in d.l('bookingsReceived')) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_rounded), title: Text(b.s('userName')), subtitle: Text('${fmtDate(b.s('startAt'))} · ${mins(b.i('durationMin'))}'), trailing: Text(inr(b.d('total')))),
      ]),
    );
  }
}

class CommunityDetailScreen extends StatefulWidget {
  final J charger;
  const CommunityDetailScreen({super.key, required this.charger});
  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  DateTime start = DateTime.now().add(const Duration(hours: 2)).copyWith(minute: 0, second: 0);
  int duration = 120;

  @override
  Widget build(BuildContext context) {
    final c = widget.charger;
    final app = context.watch<AppState>();
    final v = app.activeVehicle;
    final soc = v?.d('soc') ?? 50;
    final need = v == null ? 0.0 : v.d('batteryKwh') * (80 - soc.clamp(0, 79)) / 100 / 0.9;
    final power = v == null ? c.d('powerKw') : (c.d('powerKw') < v.d('maxAcKw') ? c.d('powerKw') : v.d('maxAcKw'));
    final energy = (power * duration / 60).clamp(0, need).toDouble();
    final total = ((energy * c.d('perKwh') + c.d('bookingFee')) * 1.18);
    return Scaffold(
      appBar: AppBar(title: const Text('Home charger')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(c.s('name'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        Text('${c.s('area')} · hosted by ${c.s('hostName')}', style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Tag('${c.d('powerKw')} kW ${c.s('connector')}', color: kInfo),
          Tag('₹${c.d('perKwh')}/kWh + ₹${c.d('bookingFee').round()} booking', color: kPurple),
          Tag('★ ${c.d('rating')} (${c.i('reviewCount')})', color: kAccent),
          Tag(c.s('hours'), color: Colors.blueGrey, icon: Icons.schedule_rounded),
        ]),
        const SizedBox(height: 10),
        Panel(child: Text(c.s('notes'))),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => openNavigation(c.d('lat'), c.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Directions')),
        const SectionHeader('Book a slot'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_rounded),
          title: Text(DateFormat('EEE d MMM, h:mm a').format(start)),
          trailing: const Icon(Icons.edit_calendar_rounded),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: start, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 7)));
            if (d == null || !context.mounted) return;
            final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
            if (t == null) return;
            setState(() => start = DateTime(d.year, d.month, d.day, t.hour, t.minute));
          },
        ),
        Wrap(spacing: 8, children: [for (final m in [60, 120, 180, 240]) ChoiceChip(label: Text(mins(m)), selected: duration == m, onSelected: (_) => setState(() => duration = m))]),
        const SizedBox(height: 12),
        Panel(child: Column(children: [
          KV('Estimated energy', '${energy.toStringAsFixed(1)} kWh (to ~80%)'),
          KV('Energy cost', inr(energy * c.d('perKwh'), paise: true)),
          KV('Booking fee', inr(c.d('bookingFee'))),
          KV('Total incl. GST', inr(total, paise: true), bold: true),
        ])),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('Book & pay ${inr(total)}', icon: Icons.lock_rounded, onPressed: () async {
            if (start.isBefore(DateTime.now())) throw ApiException('Choose a future time');
            final r = await push<J>(context, CheckoutScreen(title: 'Community charger', amount: double.parse(total.toStringAsFixed(2)), lines: [('${c.s('name')} · ${energy.toStringAsFixed(1)} kWh', total)], onPay: (p) => app.api.post('/community/chargers/${c.s('id')}/book', {'startAt': start.toUtc().toIso8601String(), 'durationMin': duration, ...p})));
            if (r != null && context.mounted) {
              await app.refreshQuiet();
              if (context.mounted) {
                snack(context, 'Booked! The host has been notified.');
                Navigator.pop(context);
              }
            }
          }),
        ),
      ),
    );
  }
}

class ListChargerScreen extends StatefulWidget {
  const ListChargerScreen({super.key});
  @override
  State<ListChargerScreen> createState() => _ListChargerScreenState();
}

class _ListChargerScreenState extends State<ListChargerScreen> {
  final name = TextEditingController();
  final area = TextEditingController();
  final notes = TextEditingController();
  double power = 7.4, rate = 14, fee = 20;
  String from = '08:00', to = '20:00';
  bool solar = false;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('List my charger')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Listing name (e.g. Arun\'s home charger)')),
        const SizedBox(height: 10),
        TextField(controller: area, decoration: const InputDecoration(labelText: 'Area (e.g. Guindy)')),
        const SectionHeader('Charger power'),
        Wrap(spacing: 8, children: [for (final p in [3.3, 7.4, 11.0, 22.0]) ChoiceChip(label: Text('$p kW'), selected: power == p, onSelected: (_) => setState(() => power = p))]),
        const SectionHeader('Pricing'),
        Row(children: [const Text('Per kWh'), Expanded(child: Slider(value: rate, min: 5, max: 30, divisions: 25, onChanged: (x) => setState(() => rate = x))), Text('₹${rate.round()}', style: const TextStyle(fontWeight: FontWeight.w800))]),
        Row(children: [const Text('Booking fee'), Expanded(child: Slider(value: fee, min: 0, max: 100, divisions: 20, onChanged: (x) => setState(() => fee = x))), Text('₹${fee.round()}', style: const TextStyle(fontWeight: FontWeight.w800))]),
        const SectionHeader('Available hours'),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(value: from, decoration: const InputDecoration(labelText: 'From'), items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: '${h.toString().padLeft(2, '0')}:00', child: Text('${h.toString().padLeft(2, '0')}:00'))], onChanged: (v) => setState(() => from = v!))),
          const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(value: to, decoration: const InputDecoration(labelText: 'To'), items: [for (var h = 1; h <= 24; h++) DropdownMenuItem(value: '${(h % 24).toString().padLeft(2, '0')}:${h == 24 ? '59' : '00'}', child: Text('${(h % 24).toString().padLeft(2, '0')}:${h == 24 ? '59' : '00'}'))], onChanged: (v) => setState(() => to = v!))),
        ]),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: solar, onChanged: (v) => setState(() => solar = v), title: const Text('Powered by rooftop solar')),
        TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Directions / parking notes')),
        const SizedBox(height: 8),
        Text('Location: your current position (${app.location.latitude.toStringAsFixed(4)}, ${app.location.longitude.toStringAsFixed(4)})', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('Submit listing', icon: Icons.send_rounded, onPressed: () async {
            await app.api.post('/community/chargers', {...app.loc, 'name': name.text.trim(), 'area': area.text.trim(), 'powerKw': power, 'perKwh': rate.round(), 'bookingFee': fee.round(), 'hours': '$from–$to', 'solar': solar, 'notes': notes.text});
            if (!mounted) return;
            snack(context, 'Submitted. It goes live after a quick admin check.');
            Navigator.pop(context);
          }),
        ),
      ),
    );
  }
}
