import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

/// FR20 Family account: multiple vehicles and shared charging expenditure.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Family account')),
      body: AsyncView<J>(
        load: () => app.api.get('/family'),
        builder: (c, d, reload) {
          final f = d.mo('family');
          final owner = d.b('isOwner');
          if (f == null) {
            return EmptyBox(
              icon: Icons.family_restroom_rounded,
              title: 'Share charging with your family',
              subtitle: 'One place for all family EVs, shared wallet and monthly spend limits per member.',
              action: BusyButton('Create family account', onPressed: () async {
                await app.api.post('/family', {'name': '${app.user?.s('name').split(' ').last ?? 'My'} Family'});
                await app.refreshQuiet();
                await reload();
              }),
            );
          }
          final members = f.l('members');
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF581C87), Color(0xFF9333EA)]), borderRadius: BorderRadius.circular(22)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.s('name'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text('${members.length} members · ${f.i('vehicleCount')} EVs', style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  Text(inr(f.d('totalMonth')), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                  const Text('family charging spend this month', style: TextStyle(color: Colors.white70)),
                ]),
              ),
              const Phase2Note('Shared family wallet, per-member spending limits, approvals and fleet invoicing come in Phase 2.'),
              const SectionHeader('Spend split this month'),
              Panel(child: Column(children: [
                for (final m in members)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 90, child: Text(m.s('name').split(' ').first, style: const TextStyle(fontWeight: FontWeight.w700))),
                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: f.d('totalMonth') == 0 ? 0 : m.d('spentMonth') / f.d('totalMonth'), minHeight: 12, color: kPurple, backgroundColor: kPurple.withValues(alpha: .12)))),
                      SizedBox(width: 70, child: Text(inr(m.d('spentMonth')), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ]),
                  ),
              ])),
              SectionHeader('Members', action: owner ? 'Invite' : null, onAction: () => _invite(context, reload)),
              for (final m in members) Padding(padding: const EdgeInsets.only(bottom: 10), child: _member(context, m, owner, reload)),
            ]),
          );
        },
      ),
    );
  }

  Widget _member(BuildContext context, J m, bool owner, Future<void> Function() reload) {
    final app = context.read<AppState>();
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        CircleAvatar(backgroundColor: kPurple.withValues(alpha: .15), child: Text(m.s('name').isEmpty ? '?' : m.s('name')[0], style: const TextStyle(color: kPurple, fontWeight: FontWeight.w800))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.s('name'), style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('${m.s('phone')} · ${titleCase(m.s('role'))}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
        ])),
        StatusTag(m.s('status')),
      ]),
      const SizedBox(height: 8),
      for (final v in m.l('vehicles')) Text('🚗 ${v.s('make')} ${v.s('model')} · ${v.s('regNo')} · ${v.i('soc')}%${v.b('verified') ? ' ✓' : ''}', style: const TextStyle(fontSize: 12.5)),
      const SizedBox(height: 6),
      Row(children: [
        Text('${inr(m.d('spentMonth'))} · ${m.d('energyMonth')} kWh', style: const TextStyle(fontWeight: FontWeight.w700)),
        const Spacer(),
      ]),
      if (owner && m.s('role') != 'owner')
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            onPressed: () async {
              if (!await confirm(context, 'Remove ${m.s('name')}?', 'They will lose access to the family wallet.', ok: 'Remove', danger: true)) return;
              if (context.mounted) await guard(context, () async { await app.api.delete('/family/members/${m.s('id')}'); await reload(); });
            },
            child: const Text('Remove', style: TextStyle(color: kDanger)),
          ),
        ]),
    ]));
  }

  Future<void> _invite(BuildContext context, Future<void> Function() reload) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Invite a family member', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, maxLength: 10, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91 ', counterText: '')),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send invite')),
        ]),
      ),
    );
    if (ok == true && context.mounted) {
      await guard(context, () async {
        await context.read<AppState>().api.post('/family/members', {'name': name.text.trim(), 'phone': phone.text.trim(), 'monthlyLimit': 0});
        await reload();
        if (context.mounted) snack(context, 'Invite sent by SMS');
      });
    }
  }
}
