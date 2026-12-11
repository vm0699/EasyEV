import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'community.dart';
import 'family.dart';
import 'history.dart';
import 'rescue.dart';
import 'smart.dart';
import 'swap.dart';
import 'vehicle.dart';
import 'wallet.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.user ?? {};
    final hint = Theme.of(context).hintColor;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: app.loadMe,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 30), children: [
          Row(children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: accentOf(context).withValues(alpha: .5))),
              child: Text(u.s('name').isEmpty ? '?' : u.s('name')[0].toUpperCase(), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: accentOf(context))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.s('name', 'EV driver'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.6)),
                const SizedBox(height: 2),
                Text('+91 ${u.s('phone')}', style: mono(size: 12.5, color: hint)),
                if (app.familyName != null) Text(app.familyName!, style: TextStyle(color: hint, fontSize: 12.5)),
              ]),
            ),
            CircleIconButton(Icons.edit_outlined, size: 40, onTap: () => push(context, const EditProfileScreen())),
          ]),
          const SizedBox(height: 18),
          Panel(
            onTap: () => push(context, const WalletScreen()).then((_) => app.refreshQuiet()),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('WALLET BALANCE', style: eyebrow(context)),
                  const SizedBox(height: 6),
                  Text(inr(u.d('wallet'), paise: true), style: mono(size: 26, weight: FontWeight.w500, letterSpacing: -0.8)),
                ]),
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 18)),
                onPressed: () => push(context, const TopUpScreen()).then((_) => app.refreshQuiet()),
                child: const Text('Add money'),
              ),
            ]),
          ),
          const SectionHeader('Your account'),
          RowGroup([
            MenuRow(Icons.notifications_none_rounded, 'Notifications', onTap: () => push(context, const NotificationsScreen()).then((_) => app.refreshQuiet()), trailing: app.unread > 0 ? Badge(label: Text('${app.unread}')) : null),
            MenuRow(Icons.directions_car_outlined, 'My EVs', subtitle: app.activeVehicle == null ? 'Add your EV' : '${app.activeVehicle!.s('make')} ${app.activeVehicle!.s('model')} · ${app.vehicles.length} vehicle(s)', onTap: () => push(context, const GarageScreen())),
            MenuRow(Icons.account_balance_wallet_outlined, 'Wallet and payments', onTap: () => push(context, const WalletScreen()).then((_) => app.refreshQuiet())),
            MenuRow(Icons.receipt_long_outlined, 'Invoices', onTap: () => push(context, const InvoicesScreen())),
            MenuRow(Icons.family_restroom_rounded, 'Family account', onTap: () => push(context, const FamilyScreen())),
          ]),
          const SectionHeader('Help others'),
          RowGroup([
            MenuRow(Icons.volunteer_activism_outlined, 'Rescue Circle helper', subtitle: u.m('helper').b('enabled') ? 'You are an active helper' : 'Help stranded EV drivers and earn', onTap: () => push(context, const RescueScreen(tab: 1))),
            MenuRow(Icons.report_outlined, 'My fault reports', onTap: () => push(context, const MyFaultsScreen())),
            MenuRow(Icons.contact_emergency_outlined, 'Emergency contacts', subtitle: '${u.l('emergencyContacts').length} saved', onTap: () => push(context, const EmergencyContactsScreen())),
          ]),
          const SectionHeader('App'),
          RowGroup([
            MenuRow(Icons.settings_outlined, 'Settings', subtitle: 'Theme, charging networks, maps, server', onTap: () => push(context, const SettingsScreen())),
            MenuRow(Icons.rocket_launch_outlined, 'Coming in Phase 2', onTap: () => push(context, const RoadmapScreen())),
            MenuRow(Icons.help_outline_rounded, 'Help and test data', onTap: () => push(context, const HelpScreen())),
          ]),
          const SizedBox(height: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: kDanger, side: BorderSide(color: kDanger.withValues(alpha: .4))),
            onPressed: () async {
              if (await confirm(context, 'Log out?', 'You can sign in again with your phone number.', ok: 'Log out')) app.logout();
            },
            child: const Text('Log out'),
          ),
          const SizedBox(height: 14),
          Center(child: Text('${AppConfig.appName} ${AppConfig.version}', style: mono(size: 11.5, color: hint))),
        ]),
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final name = TextEditingController(text: context.read<AppState>().user?.s('name'));
  late final email = TextEditingController(text: context.read<AppState>().user?.s('email'));
  late double target = context.read<AppState>().user?.m('prefs').d('dailyTargetSoc', 80) ?? 80;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline))),
        const SizedBox(height: 10),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (for invoices)', prefixIcon: Icon(Icons.mail_outline))),
        const SizedBox(height: 10),
        TextField(enabled: false, controller: TextEditingController(text: '+91 ${app.user?.s('phone')}'), decoration: const InputDecoration(labelText: 'Mobile (verified)', prefixIcon: Icon(Icons.verified_rounded))),
        const SizedBox(height: 14),
        SocSlider(label: 'Everyday charge target', value: target, min: 50, max: 100, onChanged: (x) => setState(() => target = x)),
        Text('Used for estimates and recommendations. 80% is best for daily battery health.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('Save', icon: Icons.check_rounded, onPressed: () async {
            await app.api.put('/me', {'name': name.text.trim(), 'email': email.text.trim(), 'prefs': {'dailyTargetSoc': target.round()}});
            await app.loadMe();
            if (mounted) Navigator.pop(context);
          }),
        ),
      ),
    );
  }
}

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});
  @override
  State<EmergencyContactsScreen> createState() => _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final rows = <(TextEditingController, TextEditingController)>[];

  @override
  void initState() {
    super.initState();
    for (final c in context.read<AppState>().user?.l('emergencyContacts') ?? <J>[]) {
      rows.add((TextEditingController(text: c.s('name')), TextEditingController(text: c.s('phone'))));
    }
    if (rows.isEmpty) rows.add((TextEditingController(), TextEditingController()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency contacts')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Up to 3 people who get your live location when you press SOS.', style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 12),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(child: TextField(controller: rows[i].$1, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: rows[i].$2, keyboardType: TextInputType.phone, maxLength: 10, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Mobile', counterText: ''))),
              IconButton(onPressed: () => setState(() => rows.removeAt(i)), icon: const Icon(Icons.remove_circle_outline, color: kDanger)),
            ]),
          ),
        if (rows.length < 3) TextButton.icon(onPressed: () => setState(() => rows.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add), label: const Text('Add contact')),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BusyButton('Save contacts', onPressed: () async {
            final list = rows.where((r) => r.$1.text.trim().isNotEmpty || r.$2.text.trim().isNotEmpty).toList();
            for (final r in list) {
              if (r.$1.text.trim().isEmpty || r.$2.text.trim().length != 10) throw ApiException('Each contact needs a name and a 10-digit mobile number');
            }
            await app.api.put('/me', {'emergencyContacts': [for (final r in list) {'name': r.$1.text.trim(), 'phone': r.$2.text.trim()}]});
            await app.loadMe();
            if (mounted) {
              snack(context, 'Saved');
              Navigator.pop(context);
            }
          }),
        ),
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static IconData icon(String t) => switch (t) {
        'booking' => Icons.event_available_rounded,
        'charging' => Icons.bolt_rounded,
        'queue' => Icons.groups_2_rounded,
        'rescue' => Icons.health_and_safety_rounded,
        'swap' => Icons.swap_horiz_rounded,
        'sos' => Icons.sos_rounded,
        'wallet' => Icons.account_balance_wallet_rounded,
        'budget' => Icons.savings_rounded,
        'vehicle' => Icons.verified_user_rounded,
        'community' => Icons.home_rounded,
        'family' => Icons.family_restroom_rounded,
        'fault' => Icons.report_rounded,
        'weather' => Icons.thunderstorm_rounded,
        _ => Icons.notifications_rounded,
      };

  void _open(BuildContext context, J n) {
    final d = n.m('data');
    if (d.has('bookingId')) {
      push(context, BookingDetailScreen(bookingId: d.s('bookingId')));
    } else if (d.has('invoiceId')) {
      push(context, InvoiceDetailScreen(invoiceId: d.s('invoiceId')));
    } else if (d.has('swapId')) {
      push(context, SwapTrackScreen(requestId: d.s('swapId')));
    } else if (d.has('rescueId')) {
      push(context, RescueTrackScreen(requestId: d.s('rescueId')));
    } else if (d.has('sessionId')) {
      push(context, const SpendingScreen());
    } else if (n.s('type') == 'queue') {
      push(context, const QueueScreen());
    } else if (n.s('type') == 'budget') {
      push(context, const BudgetScreen());
    } else if (n.s('type') == 'family') {
      push(context, const FamilyScreen());
    } else if (n.s('type') == 'vehicle') {
      push(context, const GarageScreen());
    } else if (n.s('type') == 'community') {
      push(context, const CommunityScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: [
        TextButton(onPressed: () => guard(context, () async { await app.api.post('/notifications/read'); await app.refreshQuiet(); }), child: const Text('Mark all read')),
      ]),
      body: AsyncView<J>(
        load: () => app.api.get('/notifications'),
        poll: const Duration(seconds: 10),
        builder: (c, d, reload) {
          final list = d.l('notifications');
          if (list.isEmpty) return const EmptyBox(icon: Icons.notifications_none_rounded, title: 'No notifications');
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final n = list[i];
                return ListTile(
                  tileColor: n.b('read') ? null : kBrand.withValues(alpha: .06),
                  leading: IconCircle(icon(n.s('type')), n.s('type') == 'sos' || n.s('type') == 'rescue' ? kDanger : kBrand),
                  title: Text(n.s('title'), style: TextStyle(fontWeight: n.b('read') ? FontWeight.w500 : FontWeight.w600)),
                  subtitle: Text('${n.s('body')}\n${ago(n.s('createdAt'))}'),
                  isThreeLine: true,
                  onTap: () async {
                    if (!n.b('read')) {
                      app.api.post('/notifications/read', {'ids': [n.s('id')]}).then((_) => app.refreshQuiet()).catchError((_) {});
                    }
                    _open(context, n);
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class MyFaultsScreen extends StatelessWidget {
  const MyFaultsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('My fault reports')),
      body: AsyncView<J>(
        load: () => app.api.get('/faults/mine'),
        builder: (c, d, reload) {
          final list = d.l('faults');
          if (list.isEmpty) return const EmptyBox(icon: Icons.report_off_outlined, title: 'No reports yet', subtitle: 'Report a broken charger from any station page.');
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final f in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const IconCircle(Icons.report_rounded, kWarn),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(titleCase(f.s('category')), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${f.s('stationName')}${f.s('note').isEmpty ? '' : ' · ${f.s('note')}'}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                      Text(fmtDate(f.s('createdAt')), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                    ])),
                    StatusTag(f.s('status')),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final custom = TextEditingController(text: context.read<AppState>().api.base);
  String? pingResult;
  J? config;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    try {
      final c = await context.read<AppState>().api.get('/config');
      if (mounted) setState(() => config = c);
    } catch (_) {
      if (mounted) setState(() => config = null);
    }
  }

  Future<void> _setServer(String url) async {
    final app = context.read<AppState>();
    await app.setApiBase(url);
    custom.text = url;
    setState(() => pingResult = 'Testing…');
    final ok = await app.api.ping();
    if (!mounted) return;
    setState(() => pingResult = ok ? 'Connected to $url' : 'Cannot reach $url');
    if (ok) _loadConfig();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final servers = [('Laptop (same Wi-Fi)', AppConfig.localApi), ('Android emulator', AppConfig.emulatorApi), ('Render (cloud)', AppConfig.renderApi)];
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const SectionHeader('Appearance'),
        SegmentedButton<ThemeMode>(
          segments: const [ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)), ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode)), ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode))],
          selected: {app.themeMode},
          onSelectionChanged: (s) => app.setTheme(s.first),
        ),
        if (app.user != null) ...[
          const SectionHeader('Charging networks'),
          Card(child: ListTile(leading: const Icon(Icons.hub_rounded), title: const Text('Networks shown in the app'), subtitle: const Text('ZapGrid, AmpHub, VoltWay, PlugPoint…'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => push(context, const ProvidersScreen()))),
        ],
        const SectionHeader('Maps'),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'osm', label: Text('OpenStreetMap')), ButtonSegment(value: 'mapbox', label: Text('Mapbox'))],
          selected: {app.mapProvider},
          onSelectionChanged: (s) => app.setMapProvider(s.first),
        ),
        const SizedBox(height: 6),
        Text(AppConfig.mapboxToken.isEmpty ? 'No Mapbox token in this build, so Mapbox falls back to OpenStreetMap. Build with --dart-define=MAPBOX_TOKEN=pk.… to enable it.' : 'Mapbox token configured.', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        const SectionHeader('Location'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: app.forceDemoLocation,
          onChanged: (v) => app.setForceDemoLocation(v),
          title: const Text('Always use demo location (Guindy, Chennai)'),
          subtitle: Text(app.locationIsReal ? 'Using your GPS location' : 'Using demo location: GPS is off or you are outside Chennai'),
        ),
        const SectionHeader('Server'),
        for (final s in servers)
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: s.$2,
            groupValue: app.api.base,
            onChanged: (v) => _setServer(v!),
            title: Text(s.$1),
            subtitle: Text(s.$2),
          ),
        Row(children: [
          Expanded(child: TextField(controller: custom, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Custom server URL', isDense: true))),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: () => _setServer(custom.text.trim().replaceAll(RegExp(r'/+$'), '')), child: const Text('Use')),
        ]),
        if (pingResult != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(pingResult!, style: TextStyle(fontWeight: FontWeight.w500, color: pingResult!.startsWith('Connected') ? kBrand : pingResult!.startsWith('Cannot') ? kDanger : null))),
        const SectionHeader('Integrations (Phase 1)'),
        if (config == null) Text('Connect to a server to see integration status.', style: TextStyle(color: Theme.of(context).hintColor)),
        if (config != null) Panel(child: Column(children: [for (final e in config!.m('integrations').entries) KV(titleCase(e.key.replaceAllMapped(RegExp('([A-Z])'), (m) => ' ${m[1]}')), '${e.value}')])),
      ]),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    Widget copy(String label, String value) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
          trailing: IconButton(icon: const Icon(Icons.copy_rounded), onPressed: () {
            Clipboard.setData(ClipboardData(text: value.replaceAll(' ', '')));
            snack(context, 'Copied');
          }),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Help & test data')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(color: kInfo.withValues(alpha: .08), child: const Text('This is the EasyEV Phase 1 build. Stations, prices, weather and helpers are sample data for Chennai, and payments are simulated. No real money moves.', style: TextStyle(fontSize: 13))),
        const SectionHeader('Test accounts'),
        copy('Demo driver (Arun Kumar)', '9876543210'),
        copy('Rescue helper (Meena R): sign in on a 2nd phone', '9876500000'),
        const Text('The OTP is shown on the OTP screen while the server runs in demo mode.'),
        const SectionHeader('Test payments'),
        copy('Card: succeeds', '4111 1111 1111 1111'),
        copy('Card: declined', '4000 0000 0000 0002'),
        copy('UPI ID', 'demo@okaxis'),
        const Text('Any future expiry and any 3-digit CVV work.'),
        const SectionHeader('Try these'),
        for (final t in [
          'Home → Smart pick → Greenest, or the Cost per 10% tab to compare stations for each 10% of your battery.',
          'Map → tap a station → Reserve slot. After charging on the charger, tap Log a charge.',
          'Home → Trip planner → Bengaluru with 60% battery → Start drive: watch charger alerts as the battery drops.',
          'Home → Rescue Circle → pick your vehicle and problem → Request help: a helper accepts in about 7 seconds.',
          'Home → C2C Battery Swap → pick "Hero Vida V1 Pro pack" → request a swap: the owner accepts in about 6 seconds.',
          'Home → Weather → Velachery or Pallikaranai in 3 hours.',

        ])
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $t')),
        const SectionHeader('Admin dashboard'),
        Text('Open <server>/admin in a browser on the laptop. It covers vehicle approvals, stations, tariffs, bookings, faults, rescue and reports.', style: TextStyle(color: Theme.of(context).hintColor)),
      ]),
    );
  }
}

/// What the Phase 1 prototype does not do yet: everything here is delivered in Phase 2.
class RoadmapScreen extends StatelessWidget {
  const RoadmapScreen({super.key});
  static const groups = [
    ('Go-live essentials', Icons.rocket_launch_rounded, [
      'Live charger availability and tariffs from operators (OCPI / OCPP)',
      'Start and stop charging from the app (operator OCPP/OCPI link), with automatic charge records',
      'Operator-confirmed reservations, remote start by QR, no-show rules',
      'Live payments (UPI, cards, net banking via Razorpay), refunds, GST e-invoicing',
      'Real SMS OTP, Google / email sign-in, push and SMS notifications',
      'Production cloud, security audit, load testing, monitoring',
      'Play Store and App Store release, iOS app',
    ]),
    ('Intelligence', Icons.auto_awesome_rounded, [
      'Personal priority weights and learned preferences for smart charger pick',
      'Machine-learning wait-time and reliability prediction',
      'Car connection: live battery %, range and quick check from home',
      'Live battery health from your car (telematics) and OEM-validated lifetime-cost model',
      'Hourly weather API, flood-zone alerts, weather-adjusted range',
      'Spend forecasts and hard budget caps',
    ]),
    ('Innovations at full strength', Icons.bolt_rounded, [
      'Trip drive mode on live GPS: chargers ahead, background alerts and voice prompts',
      'Rescue Circle: tow-partner network, automatic matching, live helper location, masked calls, escrow, KYC and insurance',
      'C2C Battery Swap: Bluetooth pack health read-out, KYC, deposit escrow, damage cover, partner swap stations',
      'Drive-window forecast with push warnings before you leave',
    ]),
    ('Advanced modules', Icons.extension_rounded, [
      'Trip planner with road routing, navigation, custom reserve and booking all stops',
      'Family wallet, per-member limits and fleet invoicing',
      'AI assistant (chat and voice, English + Tamil): find, book and pay by asking',
      'Community charging host KYC and payouts; activity and renewable partner data',
      'Reports and exports, CO₂ and savings insights',
    ]),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Coming in Phase 2')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Panel(child: const Text('This Phase 1 build is a working prototype on sample data. It shows every screen and flow end to end. Phase 2 turns it into a production app for real users, money and chargers.', style: TextStyle(fontSize: 13))),
          for (final g in groups) ...[
            SectionHeader(g.$1),
            Panel(child: Column(children: [
              for (final t in g.$3) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(g.$2, size: 18, color: accentOf(context)), const SizedBox(width: 10), Expanded(child: Text(t))])),
            ])),
          ],
        ]),
      );
}

/// FR21 Unified charging across providers.
class ProvidersScreen extends StatelessWidget {
  const ProvidersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('All charging networks')),
      body: AsyncView<J>(
        load: () => app.api.get('/providers'),
        builder: (c, d, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          Panel(color: kInfo.withValues(alpha: .08), child: const Text('One app, one wallet, one invoice format for every network. Switch on the networks you use: their chargers show on your map and in Smart pick. Phase 2 connects live via OCPI roaming.', style: TextStyle(fontSize: 13))),
          const SizedBox(height: 12),
          for (final p in d.l('providers'))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(child: Row(children: [
                Container(width: 46, height: 46, decoration: BoxDecoration(color: hexColor(p.s('color')).withValues(alpha: .15), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.hub_rounded, color: hexColor(p.s('color')))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.s('name'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  Text(p.s('desc'), style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                  Text('${p.i('stations')} stations · ${p.i('chargers')} chargers · DC ₹${p.d('avgDcRate')} · AC ₹${p.d('avgAcRate')}', style: const TextStyle(fontSize: 12)),
                ])),
                Switch(value: p.b('linked'), onChanged: (v) => guard(context, () async { await app.api.post('/providers/${p.s('id')}/link', {'link': v}); await reload(); })),
              ])),
            ),
        ]),
      ),
    );
  }
}
