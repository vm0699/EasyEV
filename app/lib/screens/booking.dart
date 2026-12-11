import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'charge_log.dart';
import 'shell.dart';
import 'smart.dart';
import 'station.dart';

// =====================================================================
// Checkout (FR07) — wallet, UPI, card, net banking (simulated gateway)
// =====================================================================
class CheckoutScreen extends StatefulWidget {
  final String title;
  final double amount;
  final List<(String, double)> lines;
  final Future<J> Function(J payment) onPay;
  final bool allowWallet;
  final String? note;
  const CheckoutScreen({super.key, required this.title, required this.amount, required this.onPay, this.lines = const [], this.allowWallet = true, this.note});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late String method;
  final upi = TextEditingController(text: 'demo@okaxis');
  final card = TextEditingController(text: '4111 1111 1111 1111');
  final exp = TextEditingController(text: '12/29');
  final cvv = TextEditingController(text: '123');
  String bank = 'State Bank of India';

  @override
  void initState() {
    super.initState();
    method = widget.allowWallet ? 'wallet' : 'upi';
  }

  Future<void> _pay() async {
    final p = <String, dynamic>{'payMethod': method};
    if (method == 'upi') p['upiId'] = upi.text.trim();
    if (method == 'card') {
      if (cvv.text.length < 3) throw ApiException('Enter CVV');
      p['cardNumber'] = card.text.replaceAll(' ', '');
    }
    if (method == 'netbanking') p['bank'] = bank;
    final r = await widget.onPay(p);
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded, color: kBrand, size: 64),
        title: const Text('Payment successful'),
        content: Text('${inr(widget.amount, paise: true)} paid via ${method == 'netbanking' ? 'net banking' : method.toUpperCase()}.', textAlign: TextAlign.center),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Continue'))],
      ),
    );
    if (mounted) Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) {
    final bal = context.watch<AppState>().user?.d('wallet') ?? 0;
    Widget opt(String id, IconData icon, String title, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            color: method == id ? Theme.of(context).colorScheme.primary.withValues(alpha: .08) : null,
            onTap: () => setState(() => method = id),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(icon),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w500)), Text(sub, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))])),
              Radio<String>(value: id, groupValue: method, onChanged: (v) => setState(() => method = v!)),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(
          child: Column(children: [
            for (final l in widget.lines) KV(l.$1, inr(l.$2, paise: true)),
            if (widget.lines.isNotEmpty) const Divider(),
            KV('Amount payable', inr(widget.amount, paise: true), bold: true),
            if (widget.note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.note!, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))),
          ]),
        ),
        const SectionHeader('Pay with'),
        if (widget.allowWallet) opt('wallet', Icons.account_balance_wallet_rounded, 'EasyEV wallet', 'Balance ${inr(bal)}${bal < widget.amount ? ' · insufficient' : ''}'),
        opt('upi', Icons.qr_code_2_rounded, 'UPI', 'Google Pay, PhonePe, Paytm, BHIM'),
        opt('card', Icons.credit_card_rounded, 'Debit / credit card', 'Visa, Mastercard, Mada, RuPay'),
        opt('applepay', Icons.phone_iphone_rounded, 'Apple Pay', 'Pay with Face ID or Touch ID (simulated)'),
        opt('netbanking', Icons.account_balance_rounded, 'Net banking', 'All major banks'),
        const SizedBox(height: 6),
        if (method == 'upi') TextField(controller: upi, decoration: const InputDecoration(labelText: 'UPI ID', prefixIcon: Icon(Icons.alternate_email))),
        if (method == 'card') ...[
          TextField(controller: card, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d ]'))], decoration: const InputDecoration(labelText: 'Card number', prefixIcon: Icon(Icons.credit_card))),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: exp, decoration: const InputDecoration(labelText: 'Expiry MM/YY'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: cvv, obscureText: true, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'CVV', counterText: ''))),
          ]),
          const SizedBox(height: 6),
          Text('Test cards: 4111 1111 1111 1111 succeeds · 4000 0000 0000 0002 is declined', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        ],
        if (method == 'netbanking')
          DropdownButtonFormField<String>(
            value: bank,
            decoration: const InputDecoration(labelText: 'Bank'),
            items: [for (final b in ['State Bank of India', 'HDFC Bank', 'ICICI Bank', 'Axis Bank', 'Indian Bank', 'Kotak Mahindra Bank']) DropdownMenuItem(value: b, child: Text(b))],
            onChanged: (v) => setState(() => bank = v!),
          ),
        const SizedBox(height: 16),
        Row(children: [
          const Icon(Icons.lock_rounded, size: 16, color: kBrand),
          const SizedBox(width: 6),
          Expanded(child: Text('Phase 1 uses a simulated payment gateway. Razorpay goes live in Phase 2.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))),
        ]),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: BusyButton('Pay ${inr(widget.amount, paise: true)}', icon: Icons.lock_rounded, onPressed: _pay))),
    );
  }
}

// =====================================================================
// Reservation create / modify (FR06)
// =====================================================================
class BookingCreateScreen extends StatefulWidget {
  final String stationId;
  final String? chargerId;
  final J? existing;
  const BookingCreateScreen({super.key, required this.stationId, this.chargerId, this.existing});
  @override
  State<BookingCreateScreen> createState() => _BookingCreateScreenState();
}

class _BookingCreateScreenState extends State<BookingCreateScreen> {
  J? station;
  J? vehicle;
  String? chargerId;
  DateTime day = DateTime.now();
  int duration = 60;
  double targetSoc = 80;
  List<J> slots = [];
  String? slot;
  J? estimate;
  bool loadingSlots = false;
  String? error;

  bool get modify => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      chargerId = e.s('chargerId');
      day = parseDt(e.s('startAt')) ?? DateTime.now();
      duration = e.i('durationMin', 60);
      targetSoc = e.d('targetSoc', 80);
      slot = e.s('startAt');
    } else {
      chargerId = widget.chargerId;
    }
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      final r = await app.api.get('/stations/${widget.stationId}', app.loc);
      vehicle = r.mo('vehicle');
      final comp = vehicle?.ls('connectors') ?? [];
      final chargers = r.m('station').l('chargers').where((c) => comp.contains(c.s('connector')) && c.s('status') != 'faulty').toList();
      chargerId ??= chargers.firstOrNull?.s('id');
      setState(() => station = r.m('station'));
      await _slots();
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  Future<void> _slots() async {
    if (chargerId == null) return;
    setState(() => loadingSlots = true);
    final app = context.read<AppState>();
    try {
      final r = await app.api.get('/stations/${widget.stationId}/slots', {'chargerId': chargerId, 'date': DateFormat('yyyy-MM-dd').format(day), 'durationMin': duration});
      setState(() {
        slots = r.l('slots');
        if (!modify) slot = null;
        loadingSlots = false;
      });
      if (slot != null) _estimate();
    } catch (e) {
      setState(() => loadingSlots = false);
      if (mounted) snack(context, '$e', error: true);
    }
  }

  Future<void> _estimate() async {
    final app = context.read<AppState>();
    try {
      final r = await app.api.get('/stations/${widget.stationId}/estimate', {'chargerId': chargerId, 'targetSoc': targetSoc.round(), 'at': slot});
      setState(() => estimate = r.m('estimate'));
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (slot == null) throw ApiException('Pick a time slot');
    final app = context.read<AppState>();
    if (modify) {
      await app.api.put('/bookings/${widget.existing!.s('id')}', {'chargerId': chargerId, 'startAt': slot, 'durationMin': duration, 'targetSoc': targetSoc.round()});
      if (!mounted) return;
      snack(context, 'Booking updated');
      Navigator.pop(context, true);
      return;
    }
    final res = await push<J>(
      context,
      CheckoutScreen(
        title: 'Confirm reservation',
        amount: 50,
        lines: const [('Reservation fee (incl. GST)', 50)],
        note: 'The ₹50 is adjusted against your charging bill. Free cancellation up to 30 minutes before start.',
        onPay: (p) => app.api.post('/bookings', {'stationId': widget.stationId, 'chargerId': chargerId, 'startAt': slot, 'durationMin': duration, 'targetSoc': targetSoc.round(), ...p}),
      ),
    );
    if (res != null && mounted) {
      await app.refreshQuiet();
      if (!mounted) return;
      replace(context, BookingDetailScreen(bookingId: res.m('booking').s('id')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (station == null) return Scaffold(appBar: AppBar(), body: error != null ? ErrorBox(message: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    final comp = vehicle?.ls('connectors') ?? [];
    final chargers = station!.l('chargers').where((c) => comp.contains(c.s('connector'))).toList();
    final days = List.generate(7, (i) => DateTime.now().add(Duration(days: i)));
    return Scaffold(
      appBar: AppBar(title: Text(modify ? 'Modify booking' : 'Reserve a charger')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(station!.s('name'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        Text(station!.s('address'), style: TextStyle(color: Theme.of(context).hintColor)),
        const SectionHeader('Charger'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in chargers)
            ChoiceChip(
              label: Text('${c.s('label')} · ${c.s('connector')} ${c.d('powerKw')} kW'),
              selected: chargerId == c.s('id'),
              onSelected: c.s('status') == 'faulty' ? null : (_) { setState(() => chargerId = c.s('id')); _slots(); },
              avatar: Icon(Icons.circle, size: 10, color: statusColor(c.s('status'))),
            ),
        ]),
        const SectionHeader('Date'),
        SizedBox(
          height: 66,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final d in days)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Column(mainAxisSize: MainAxisSize.min, children: [Text(DateFormat('EEE').format(d)), Text(DateFormat('d MMM').format(d), style: const TextStyle(fontWeight: FontWeight.w600))]),
                  selected: DateUtils.isSameDay(d, day),
                  onSelected: (_) { setState(() => day = d); _slots(); },
                ),
              ),
          ]),
        ),
        const SectionHeader('Duration'),
        Wrap(spacing: 8, children: [
          for (final m in [30, 60, 90, 120, 180]) ChoiceChip(label: Text(mins(m)), selected: duration == m, onSelected: (_) { setState(() => duration = m); _slots(); }),
        ]),
        SectionHeader('Start time', action: loadingSlots ? null : 'Refresh', onAction: _slots),
        if (loadingSlots) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
        if (!loadingSlots && slots.where((s) => !s.b('past')).isEmpty) const Text('No more slots today. Pick another date.'),
        if (!loadingSlots)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in slots.where((s) => !s.b('past')))
              ChoiceChip(
                label: Text(fmtTime(s.s('startAt'))),
                selected: slot == s.s('startAt'),
                onSelected: s.b('available') || slot == s.s('startAt') ? (_) { setState(() => slot = s.s('startAt')); _estimate(); } : null,
              ),
          ]),
        const SizedBox(height: 8),
        SocSlider(label: 'Charge to', value: targetSoc, min: 40, max: 100, onChanged: (x) { setState(() => targetSoc = x); }),
        if (targetSoc > 90) Text('Tip: charging above 90% adds battery wear. Keep it for long trips.', style: TextStyle(fontSize: 12, color: kWarn.withValues(alpha: .9))),
        if (estimate != null) ...[
          const SectionHeader('Estimate'),
          Panel(child: Column(children: [
            KV('Energy', '${estimate!.d('energyKwh')} kWh × ₹${estimate!.d('ratePerKwh')}${estimate!.b('offPeak') ? ' (off-peak)' : ''}'),
            KV('Estimated charging bill', inr(estimate!.d('total')), bold: true),
            KV('Time to ${estimate!.i('targetSoc')}%', mins(estimate!.i('minutes'))),
            KV('Reservation fee now', '₹50 (adjusted in bill)'),
          ])),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _estimate, child: const Text('Update estimate'))),
        ],
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: BusyButton(modify ? 'Save changes' : 'Continue to pay ₹50', icon: Icons.event_available_rounded, onPressed: slot == null ? null : _submit))),
    );
  }
}

// =====================================================================
// Bookings tab + detail
// =====================================================================
class BookingsTab extends StatefulWidget {
  const BookingsTab({super.key});
  @override
  State<BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<BookingsTab> {
  int seg = 0;
  final key = GlobalKey<AsyncViewState<List<J>>>();

  Future<List<J>> _load() async {
    final app = context.read<AppState>();
    final r = await Future.wait([app.api.get('/bookings'), app.api.get('/queue'), app.api.get('/community/mine')]);
    return [r[0], r[1], r[2]];
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: AsyncView<List<J>>(
          key: key,
          load: _load,
          poll: const Duration(seconds: 15),
          builder: (c, d, reload) {
            final all = d[0].l('bookings');
            final upcoming = all.where((b) => ['confirmed', 'active'].contains(b.s('status'))).toList()..sort((a, b) => a.s('startAt').compareTo(b.s('startAt')));
            final past = all.where((b) => !['confirmed', 'active'].contains(b.s('status'))).toList();
            final queue = d[1].l('entries');
            final community = d[2].l('myBookings');
            final list = seg == 0 ? upcoming : past;
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
                const Text('Bookings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                SegmentedButton<int>(segments: [ButtonSegment(value: 0, label: Text('Upcoming (${upcoming.length})')), ButtonSegment(value: 1, label: Text('Past (${past.length})'))], selected: {seg}, onSelectionChanged: (s) => setState(() => seg = s.first)),
                if (seg == 0 && queue.isNotEmpty) ...[
                  const SectionHeader('Smart queue'),
                  for (final q in queue)
                    Panel(
                      onTap: () => push(context, const QueueScreen()).then((_) => reload()),
                      child: Row(children: [
                        IconCircle(q.s('status') == 'ready' ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, q.s('status') == 'ready' ? kBrand : kWarn),
                        const SizedBox(width: 12),
                        Expanded(child: Text(q.s('status') == 'ready' ? '${q.s('stationName')}\nYour charger is free — held for 10 min' : '${q.s('stationName')}\n#${q.i('position')} in queue · ~${q.i('estWaitMin')} min', style: const TextStyle(fontWeight: FontWeight.w600))),
                        const Icon(Icons.chevron_right_rounded),
                      ]),
                    ),
                ],
                const SizedBox(height: 8),
                if (list.isEmpty)
                  EmptyBox(icon: Icons.event_busy_rounded, title: seg == 0 ? 'No upcoming bookings' : 'No past bookings', subtitle: 'Reserve a charger so it\'s ready when you arrive.', action: seg == 0 ? FilledButton(onPressed: () => shellTab.value = 1, child: const Text('Find a charger')) : null),
                for (final b in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: _bookingCard(b, reload)),
                if (seg == 0 && community.isNotEmpty) ...[
                  const SectionHeader('Community charger bookings'),
                  for (final b in community)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(child: Row(children: [
                        const IconCircle(Icons.home_rounded, kBrand),
                        const SizedBox(width: 12),
                        Expanded(child: Text('${b.s('chargerName')}\n${fmtDate(b.s('startAt'))} · ${mins(b.i('durationMin'))}', style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text(inr(b.d('total')), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ])),
                    ),
                ],
              ]),
            );
          },
        ),
      );

  Widget _bookingCard(J b, Future<void> Function() reload) => Panel(
        onTap: () => push(context, BookingDetailScreen(bookingId: b.s('id'))).then((_) => reload()),
        child: Row(children: [
          Container(
            width: 58,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .1), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(DateFormat('d').format(parseDt(b.s('startAt'))!), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              Text(DateFormat('MMM').format(parseDt(b.s('startAt'))!), style: const TextStyle(fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.s('stationName'), style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${fmtTime(b.s('startAt'))} · ${mins(b.i('durationMin'))} · ${b.m('charger').s('label')} ${b.s('connector')}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
            const SizedBox(height: 6),
            Row(children: [StatusTag(b.s('status')), const SizedBox(width: 6), Tag(b.s('code'))]),
          ])),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
}

class BookingDetailScreen extends StatelessWidget {
  final String bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Booking')),
      body: AsyncView<J>(
        load: () async => (await app.api.get('/bookings/$bookingId')).m('booking'),
        builder: (c, b, reload) {
          final est = b.m('estimate');
          return ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(20), border: Border.all(color: kHeroLine)),
              child: Column(children: [
                const Text('Show this code at the charger', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                SelectableText(b.s('code'), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: 3)),
                const SizedBox(height: 10),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Text(titleCase(b.s('status')), style: TextStyle(color: statusColor(b.s('status')), fontWeight: FontWeight.w600))),
              ]),
            ),
            const SizedBox(height: 14),
            Panel(child: Column(children: [
              KV('Station', b.s('stationName')),
              KV('Charger', '${b.m('charger').s('label')} · ${b.s('connector')} ${b.m('charger').d('powerKw')} kW'),
              KV('Date', fmtDay(b.s('startAt'))),
              KV('Time', '${fmtTime(b.s('startAt'))} · ${mins(b.i('durationMin'))}'),
              KV('Charge to', '${b.i('targetSoc')}%'),
              KV('Reservation fee', '${inr(b.d('reservationFee'))} (adjusted)'),
              if (est.isNotEmpty) KV('Estimated bill', inr(est.d('total')), bold: true),
            ])),
            const SizedBox(height: 10),
            Text(b.b('freeCancel') ? 'Free cancellation until 30 minutes before start.' : b.s('status') == 'confirmed' ? 'Starts within 30 minutes: cancelling now forfeits the ₹50 fee.' : '', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
            const SizedBox(height: 14),
            if (b.b('canStart')) ...[
              FilledButton.icon(onPressed: () => push(context, LogChargeScreen(stationId: b.s('stationId'), stationName: b.s('stationName'), bookingId: bookingId)).then((_) => reload()), icon: const Icon(Icons.edit_note_rounded), label: const Text('Charged? Log this charge')),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(onPressed: () => openNavigation(b.d('lat'), b.d('lng')), icon: const Icon(Icons.navigation_rounded), label: const Text('Navigate to station')),
            const SizedBox(height: 10),
            if (b.b('canModify'))
              OutlinedButton.icon(
                onPressed: () => push(context, BookingCreateScreen(stationId: b.s('stationId'), existing: b)).then((_) => reload()),
                icon: const Icon(Icons.edit_calendar_rounded),
                label: const Text('Modify time / charger'),
              ),
            if (b.b('canCancel')) ...[
              const SizedBox(height: 10),
              BusyButton('Cancel booking', icon: Icons.cancel_outlined, outlined: true, onPressed: () async {
                if (!await confirm(context, 'Cancel booking?', b.b('freeCancel') ? 'Your ₹50 will be refunded to the wallet.' : 'The ₹50 reservation fee will not be refunded.', ok: 'Cancel booking', danger: true)) return;
                final r = await app.api.post('/bookings/$bookingId/cancel');
                if (context.mounted) snack(context, r.d('refunded') > 0 ? '₹${r.i('refunded')} refunded to your wallet' : 'Booking cancelled');
                await reload();
              }),
            ],
            const SectionHeader('Timeline'),
            for (final h in b.l('history')) ListTile(dense: true, leading: const Icon(Icons.radio_button_checked, size: 16), title: Text(titleCase(h.s('action'))), trailing: Text(fmtDate(h.s('at')))),
          ]);
        },
      ),
    );
  }
}
