import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/nav.dart';
import 'assistant.dart';
import 'booking.dart';
import 'home.dart';
import 'map_screen.dart';
import 'profile.dart';
import 'wallet.dart';

/// Current bottom-navigation tab (0 Home, 1 Map, 2 Bookings, 3 Wallet, 4 Profile).
final shellTab = ValueNotifier<int>(0);

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  Timer? poll;

  @override
  void initState() {
    super.initState();
    shellTab.value = 0;
    poll = Timer.periodic(const Duration(seconds: 25), (_) => context.read<AppState>().refreshQuiet());
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<AppState, int>((a) => a.unread);
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, tab, _) => Scaffold(
        body: IndexedStack(index: tab, children: const [HomeTab(), MapTab(), BookingsTab(), WalletTab(), ProfileTab()]),
        floatingActionButton: tab == 0
            ? FloatingActionButton.extended(
                heroTag: 'assistant',
                onPressed: () => push(context, const AssistantScreen()),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Ask EasyEV'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => shellTab.value = i,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map_rounded), label: 'Chargers'),
            const NavigationDestination(icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note_rounded), label: 'Bookings'),
            const NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Wallet'),
            NavigationDestination(icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.person_outline_rounded)), selectedIcon: const Icon(Icons.person_rounded), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
