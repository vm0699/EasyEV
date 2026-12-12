import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'profile.dart';
import 'shell.dart';
import 'vehicle.dart';

/// Decides where a signed-in user goes next.
Future<void> afterLogin(BuildContext context, {bool isNew = false}) async {
  final app = context.read<AppState>();
  await app.loadMe();
  if (!context.mounted) return;
  if (!app.locAsked) {
    resetTo(context, const LocationPermissionScreen());
  } else if ((app.user?.s('name') ?? '').isEmpty) {
    resetTo(context, const ProfileSetupScreen());
  } else if (app.vehicles.isEmpty) {
    resetTo(context, const AddVehicleScreen(onboarding: true));
  } else {
    resetTo(context, const HomeShell());
  }
}

/// Asks for the phone's location once, right after sign-in, and explains what it is used for.
class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key});
  @override
  State<LocationPermissionScreen> createState() => _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> {
  bool busy = false;

  Future<void> _go(bool allow) async {
    final app = context.read<AppState>();
    setState(() => busy = true);
    if (allow) {
      await app.requestLocationPermission();
      unawaited(app.refreshLocation()); // fetch the position in the background; never block onboarding on GPS
    } else {
      app.locAsked = true;
      await app.prefs.setBool('locAsked', true);
    }
    if (!mounted) return;
    try {
      await afterLogin(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, '$e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    Widget row(IconData i, String t, String s) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconCircle(i, kLime),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(s, style: TextStyle(color: hint, fontSize: 13.5, height: 1.35)),
            ])),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('STEP 1 · LOCATION', style: eyebrow(context)),
            const SizedBox(height: 10),
            const Text('Allow location', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, letterSpacing: -.8)),
            const SizedBox(height: 8),
            Text('EasyEV works best when it knows where you are.', style: TextStyle(color: hint, fontSize: 15)),
            const SizedBox(height: 32),
            row(Icons.ev_station_outlined, 'Chargers near you', 'Distance, drive time and waiting time are worked out from your position.'),
            row(Icons.alt_route_rounded, 'Journeys', 'Your trips start from where you are, and chargers are shown along your direction of travel.'),
            row(Icons.cloud_outlined, 'Weather and rescue', 'Drive-risk alerts for your area, and a precise location to send if you need help.'),
            const Spacer(),
            Text('You can change this any time in your phone settings.', style: TextStyle(color: hint, fontSize: 12.5)),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : () => _go(true), child: Text(busy ? 'One moment…' : 'Allow location'))),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: TextButton(onPressed: busy ? null : () => _go(false), child: const Text('Not now'))),
          ]),
        ),
      ),
    );
  }
}

class Logo extends StatelessWidget {
  final double size;
  final bool light;
  const Logo({super.key, this.size = 30, this.light = false});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: EdgeInsets.all(size * .22),
          decoration: BoxDecoration(color: kLime, borderRadius: BorderRadius.circular(size * .4)),
          child: Icon(Icons.bolt_rounded, color: kInk, size: size),
        ),
        SizedBox(width: size * .35),
        Text.rich(TextSpan(children: [
          TextSpan(text: 'Easy', style: TextStyle(color: light ? Colors.white : Theme.of(context).colorScheme.onSurface)),
          TextSpan(text: 'EV', style: TextStyle(color: light || Theme.of(context).brightness == Brightness.dark ? kLime : kBrandDark)),
        ]), style: TextStyle(fontSize: size * .95, fontWeight: FontWeight.w600, letterSpacing: -.5)),
      ]);
}

// ---------------------------------------------------------------- Splash
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? error;
  bool slow = false;
  Timer? slowTimer;

  @override
  void dispose() {
    slowTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      error = null;
      slow = false;
    });
    slowTimer?.cancel();
    slowTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => slow = true);
    });
    final app = context.read<AppState>();
    unawaited(app.refreshLocation());
    unawaited(app.api.ping()); // wakes a sleeping cloud server early
    await Future.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    if (!app.hasToken) {
      replace(context, app.introSeen ? const LoginScreen() : const IntroScreen());
      return;
    }
    try {
      await afterLogin(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 401) {
        replace(context, const LoginScreen());
      } else {
        setState(() => error = e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: RadialGradient(colors: [Color(0xFF16260F), Color(0xFF070C0A)], center: Alignment(0, -.2), radius: 1.1)),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Logo(size: 44, light: true),
                  const SizedBox(height: 14),
                  const Text('Smarter charging. Longer battery life.', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 36),
                  if (error == null) ...[
                    const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)),
                    if (slow) const Padding(padding: EdgeInsets.only(top: 16), child: Text('Waking up the server. This can take up to a minute the first time.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70))),
                  ]
                  else ...[
                    Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 16),
                    Wrap(spacing: 10, children: [
                      FilledButton(onPressed: _start, child: const Text('Retry')),
                      OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.white), onPressed: () => push(context, const SettingsScreen()).then((_) => _start()), child: const Text('Server settings')),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------- Intro
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});
  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final ctrl = PageController();
  int page = 0;
  static const pages = [
    (Icons.ev_station_rounded, 'Find, compare and book', 'Live charger availability across every network, true cost before you plug in, and one-tap reservations.', kBrand),
    (Icons.battery_charging_full_rounded, 'Protect your battery', 'AI picks the right charger, speed and target % for your EV, the weather and your budget, and shows the battery wear cost of every session.', kInfo),
    (Icons.health_and_safety_rounded, 'Never stranded', 'Charger Radar while you drive, drive-window weather risk, and the EV Rescue Circle: nearby EV owners and vans who can top you up.', kDanger),
  ];

  void _done() {
    context.read<AppState>().setIntroSeen();
    replace(context, const LoginScreen());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _done, child: const Text('Skip'))),
            Expanded(
              child: PageView(
                controller: ctrl,
                onPageChanged: (i) => setState(() => page = i),
                children: [
                  for (final p in pages)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(width: 170, height: 170, decoration: BoxDecoration(color: p.$4.withValues(alpha: .12), shape: BoxShape.circle), child: Icon(p.$1, size: 86, color: p.$4)),
                        const SizedBox(height: 40),
                        Text(p.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 14),
                        Text(p.$3, textAlign: TextAlign.center, style: TextStyle(fontSize: 15.5, color: Theme.of(context).hintColor, height: 1.4)),
                      ]),
                    ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < pages.length; i++)
                AnimatedContainer(duration: const Duration(milliseconds: 250), margin: const EdgeInsets.all(4), width: i == page ? 22 : 8, height: 8, decoration: BoxDecoration(color: i == page ? kBrand : Colors.grey.shade400, borderRadius: BorderRadius.circular(8))),
            ]),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: () => page == pages.length - 1 ? _done() : ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut), child: Text(page == pages.length - 1 ? 'Get started' : 'Next')),
              ),
            ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- Login (FR01)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phone = TextEditingController();
  bool agree = true;

  Future<void> _getOtp() async {
    final p = phone.text.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(p)) throw ApiException('Enter a valid 10-digit mobile number');
    if (!agree) throw ApiException('Please accept the terms to continue');
    final r = await context.read<AppState>().api.post('/auth/otp/request', {'phone': p});
    if (!mounted) return;
    push(context, OtpScreen(phone: p, devOtp: r['devOtp'] as String?, existing: r.b('existing')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 20),
            const Align(alignment: Alignment.centerLeft, child: Logo(size: 34)),
            const SizedBox(height: 36),
            const Text('Welcome', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -1)),
            const SizedBox(height: 6),
            Text('Sign in with your mobile number. We\'ll send you a one-time password.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15)),
            const SizedBox(height: 28),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500, letterSpacing: 1.2),
              decoration: const InputDecoration(prefixText: '+91  ', labelText: 'Mobile number', counterText: '', prefixIcon: Icon(Icons.phone_iphone_rounded)),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Checkbox(value: agree, onChanged: (v) => setState(() => agree = v ?? false)),
              Expanded(child: Text('I agree to the Terms of Use and Privacy Policy', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor))),
            ]),
            const SizedBox(height: 12),
            BusyButton('Get OTP', icon: Icons.sms_rounded, onPressed: _getOtp),
            const SizedBox(height: 22),
            Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: TextStyle(color: Theme.of(context).hintColor))), const Expanded(child: Divider())]),
            const SizedBox(height: 22),
            const OutlinedButton(onPressed: null, child: Text('Continue with Google')),
            const SizedBox(height: 10),
            const OutlinedButton(onPressed: null, child: Text('Continue with email')),
            const Phase2Note('Google / email sign-in and real SMS OTP delivery are enabled in Phase 2. Phase 1 uses a test OTP shown on screen.'),
            const SizedBox(height: 30),
            Center(child: TextButton.icon(onPressed: () => push(context, const SettingsScreen()), icon: const Icon(Icons.dns_rounded, size: 18), label: const Text('Server settings'))),
            Center(child: Text('Demo account: 98765 43210', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12))),
          ]),
        ),
      );
}

class OtpScreen extends StatefulWidget {
  final String phone;
  final String? devOtp;
  final bool existing;
  const OtpScreen({super.key, required this.phone, this.devOtp, this.existing = false});
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final code = TextEditingController();
  String? devOtp;
  int wait = 30;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    devOtp = widget.devOtp;
    _tick();
  }

  void _tick() {
    timer?.cancel();
    wait = 30;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => wait--);
      if (wait <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _verify() async {
    if (code.text.trim().length != 6) throw ApiException('Enter the 6-digit OTP');
    final app = context.read<AppState>();
    final r = await app.api.post('/auth/otp/verify', {'phone': widget.phone, 'code': code.text.trim()});
    await app.setToken(r.s('token'));
    if (!mounted) return;
    await afterLogin(context, isNew: r.b('isNew'));
  }

  Future<void> _resend() async {
    final r = await context.read<AppState>().api.post('/auth/otp/request', {'phone': widget.phone});
    setState(() => devOtp = r['devOtp'] as String?);
    _tick();
    if (mounted) snack(context, 'A new OTP was sent');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const Text('Verify your number', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('Enter the 6-digit code sent to +91 ${widget.phone}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15)),
          const SizedBox(height: 24),
          if (devOtp != null)
            Panel(
              color: kAccent.withValues(alpha: .12),
              onTap: () => setState(() => code.text = devOtp!),
              child: Row(children: [
                const Icon(Icons.developer_mode_rounded, color: kAccent),
                const SizedBox(width: 10),
                Expanded(child: Text('Demo OTP: $devOtp\nTap to fill. Real SMS delivery is switched on in Phase 2.', style: const TextStyle(fontSize: 13))),
              ]),
            ),
          const SizedBox(height: 18),
          TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: 14),
            decoration: const InputDecoration(counterText: '', hintText: '••••••'),
          ),
          const SizedBox(height: 18),
          BusyButton('Verify & continue', icon: Icons.verified_user_rounded, onPressed: _verify),
          const SizedBox(height: 12),
          Center(
            child: wait > 0
                ? Text('Resend OTP in ${wait}s', style: TextStyle(color: Theme.of(context).hintColor))
                : TextButton(onPressed: () => guard(context, _resend), child: const Text('Resend OTP')),
          ),
        ]),
      );
}

class SocialLoginSheet extends StatefulWidget {
  final String provider;
  const SocialLoginSheet({super.key, required this.provider});
  @override
  State<SocialLoginSheet> createState() => _SocialLoginSheetState();
}

class _SocialLoginSheetState extends State<SocialLoginSheet> {
  final email = TextEditingController();
  final name = TextEditingController();

  Future<void> _go() async {
    final app = context.read<AppState>();
    final r = await app.api.post('/auth/social', {'provider': widget.provider, 'email': email.text.trim(), 'name': name.text.trim()});
    await app.setToken(r.s('token'));
    if (!mounted) return;
    Navigator.pop(context);
    await afterLogin(navKey.currentContext ?? context);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.provider == 'google' ? 'Sign in with Google' : 'Sign in with email', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(widget.provider == 'google' ? 'Phase 1 simulates the Google account picker. Real Google Sign-In is connected in Phase 2.' : 'Use your email to create or open your account.', style: TextStyle(color: Theme.of(context).hintColor)),
          const SizedBox(height: 16),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined))),
          const SizedBox(height: 12),
          TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name (new accounts)', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 18),
          BusyButton('Continue', onPressed: _go),
        ]),
      );
}

// ---------------------------------------------------------------- Profile setup
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final name = TextEditingController();
  final email = TextEditingController();

  @override
  void initState() {
    super.initState();
    final u = context.read<AppState>().user;
    name.text = u?.s('name') ?? '';
    email.text = u?.s('email') ?? '';
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    await app.api.put('/me', {'name': name.text.trim(), if (email.text.trim().isNotEmpty) 'email': email.text.trim()});
    if (!mounted) return;
    await afterLogin(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 30),
            const Text('Tell us about you', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Used on invoices and when you ask the Rescue Circle for help.', style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 26),
            TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline))),
            const SizedBox(height: 14),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (for invoices, optional)', prefixIcon: Icon(Icons.email_outlined))),
            const SizedBox(height: 26),
            BusyButton('Continue', icon: Icons.arrow_forward_rounded, onPressed: _save),
          ]),
        ),
      );
}
