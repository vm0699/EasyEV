import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'routes.dart';
import 'station.dart';

/// FR22 AI driving assistant (text + voice).
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _Msg {
  final bool me;
  final String text;
  final J? data;
  _Msg(this.me, this.text, [this.data]);
}

class _AssistantScreenState extends State<AssistantScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final msgs = <_Msg>[];
  List<String> suggestions = [];
  bool thinking = false;

  @override
  void initState() {
    super.initState();
    _send('hi', silent: true);
  }

  Future<void> _send(String text, {bool silent = false}) async {
    text = text.trim();
    if (text.isEmpty) return;
    final app = context.read<AppState>();
    setState(() {
      if (!silent) msgs.add(_Msg(true, text));
      thinking = true;
      input.clear();
    });
    _down();
    try {
      final r = await app.api.post('/assistant', {...app.loc, 'message': text});
      setState(() {
        msgs.add(_Msg(false, r.s('reply'), r));
        if (r.ls('suggestions').isNotEmpty) suggestions = r.ls('suggestions');
      });
    } catch (e) {
      setState(() => msgs.add(_Msg(false, '$e')));
    } finally {
      if (mounted) setState(() => thinking = false);
      _down();
    }
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ask EasyEV AI')),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: scroll,
            padding: const EdgeInsets.all(14),
            itemCount: msgs.length + (thinking ? 1 : 0),
            itemBuilder: (c, i) {
              if (i == msgs.length) return const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))));
              final m = msgs[i];
              return Column(crossAxisAlignment: m.me ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .82),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: m.me ? kLime : cs.surface, border: m.me ? null : Border.all(color: cs.outline), borderRadius: BorderRadius.circular(18).copyWith(bottomRight: m.me ? const Radius.circular(4) : null, bottomLeft: m.me ? null : const Radius.circular(4))),
                  child: Text(m.text, style: TextStyle(color: m.me ? kInk : null, height: 1.35)),
                ),
                if (m.data != null) ...[
                  for (final card in m.data!.l('cards').where((x) => x.s('type') == 'station')) _stationCard(card),
                  if (m.data!.l('actions').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final a in m.data!.l('actions')) OutlinedButton.icon(onPressed: () => openRoute(context, a.s('route'), a.m('args')), icon: const Icon(Icons.arrow_forward_rounded, size: 18), label: Text(a.s('label'))),
                      ]),
                    ),
                ],
              ]);
            },
          ),
        ),
        if (suggestions.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final s in suggestions) Padding(padding: const EdgeInsets.only(right: 6), child: ActionChip(label: Text(s, style: const TextStyle(fontSize: 13)), onPressed: thinking ? null : () => _send(s))),
            ]),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              CircleIconButton(Icons.mic_none_rounded, onTap: () => snack(context, 'Voice assistant (English + Tamil) comes in Phase 2')),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: input, textInputAction: TextInputAction.send, onSubmitted: _send, decoration: InputDecoration(hintText: 'Ask about charging, trips, weather…', isDense: true))),
              const SizedBox(width: 8),
              IconButton.filled(style: IconButton.styleFrom(backgroundColor: kLime, foregroundColor: kInk), onPressed: thinking ? null : () => _send(input.text), icon: const Icon(Icons.arrow_upward_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stationCard(J card) {
    final s = card.m('station');
    final e = card.m('estimate');
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .86),
      margin: const EdgeInsets.only(bottom: 8),
      child: Panel(
        onTap: () => push(context, StationDetailScreen(stationId: s.s('id'))),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconCircle(Icons.ev_station_rounded, kLime, size: 36),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${s.s('area')} · ${s.has('distanceKm') ? km(s.d('distanceKm')) : ''} · ${s.m('wait').s('label')}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ])),
            if (e.isNotEmpty) Text(inr(e.d('total')), style: mono(size: 16, weight: FontWeight.w500)),
          ]),
          if (card.ls('reasons').isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final r in card.ls('reasons').take(3)) Text('· $r', style: const TextStyle(fontSize: 12)),
          ],
          const SizedBox(height: 6),
          Row(children: [
            TextButton(onPressed: () => openNavigation(s.d('lat'), s.d('lng')), child: const Text('Navigate')),
            TextButton(onPressed: () => openRoute(context, '/booking/new', {'stationId': s.s('id')}), child: const Text('Book')),
          ]),
        ]),
      ),
    );
  }
}
