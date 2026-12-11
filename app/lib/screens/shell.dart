import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import 'booking.dart';
import 'explore.dart';
import 'home.dart';
import 'map_screen.dart';
import 'profile.dart';

/// Current bottom-navigation tab (0 Home, 1 Chargers, 2 Explore, 3 Bookings, 4 Account).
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
    final saved = context.read<AppState>().prefs.getInt('lastTab') ?? 0;
    shellTab.value = saved.clamp(0, 4);
    shellTab.addListener(_saveTab);
    poll = Timer.periodic(const Duration(seconds: 25), (_) => context.read<AppState>().refreshQuiet());
  }

  void _saveTab() => context.read<AppState>().prefs.setInt('lastTab', shellTab.value);

  @override
  void dispose() {
    shellTab.removeListener(_saveTab);
    poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<AppState, int>((a) => a.unread);
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, tab, _) => Scaffold(
        body: IndexedStack(index: tab, children: const [HomeTab(), MapTab(), ExploreTab(), BookingsTab(), ProfileTab()]),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outline))),
          child: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => shellTab.value = i,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map_rounded), label: 'Chargers'),
            const NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Explore'),
            const NavigationDestination(icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note_rounded), label: 'Bookings'),
            NavigationDestination(icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.person_outline_rounded)), selectedIcon: const Icon(Icons.person_rounded), label: 'Account'),
          ],
        ),
        ),
      ),
    );
  }
}
