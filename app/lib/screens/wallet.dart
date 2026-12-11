import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';
import 'booking.dart';
import 'history.dart';

/// Wallet opened from Account.
class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(), body: const WalletTab());
}

class WalletTab extends StatelessWidget {
  const WalletTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return SafeArea(
      child: AsyncView<J>(
        load: () => app.api.get('/wallet'),
        poll: const Duration(seconds: 20),
        builder: (c, w, reload) => RefreshIndicator(
          onRefresh: () async {
            await reload();
            await app.refreshQuiet();
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
            const Text('Wallet', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -1)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: kHero, borderRadius: BorderRadius.circular(20), border: Border.all(color: kHeroLine)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('EasyEV wallet', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(inr(w.d('balance'), paise: true), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                const Text('One wallet for every charging network', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                const SizedBox(height: 14),
                Row(children: [
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: kLime, foregroundColor: kInk, minimumSize: const Size(0, 42)), onPressed: () => push(context, const TopUpScreen()).then((_) { reload(); app.refreshQuiet(); }), icon: const Icon(Icons.add_rounded), label: const Text('Add money')),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), minimumSize: const Size(0, 42)), onPressed: () => push(context, const InvoicesScreen()), icon: const Icon(Icons.receipt_long_rounded), label: const Text('Invoices')),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _quick(context, Icons.history_rounded, 'Charging history', () => push(context, const HistoryScreen()))),
              const SizedBox(width: 8),
              Expanded(child: _quick(context, Icons.savings_rounded, 'Budget', () => push(context, const BudgetScreen()))),
              const SizedBox(width: 8),
              Expanded(child: _quick(context, Icons.insights_rounded, 'Spending', () => push(context, const SpendingScreen()))),
            ]),
            const SectionHeader('Transactions'),
            if (w.l('txns').isEmpty) const EmptyBox(icon: Icons.receipt_outlined, title: 'No wallet transactions yet'),
            for (final t in w.l('txns'))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconCircle(t.s('type') == 'credit' ? Icons.south_west_rounded : Icons.north_east_rounded, t.s('type') == 'credit' ? kBrand : kDanger),
                title: Text(t.s('note'), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(fmtDate(t.s('createdAt'))),
                trailing: Text('${t.s('type') == 'credit' ? '+' : '−'}${inr(t.d('amount'), paise: true)}', style: TextStyle(fontWeight: FontWeight.w600, color: t.s('type') == 'credit' ? kBrand : null)),
              ),
            const SectionHeader('Recent payments (all methods)'),
            for (final p in w.l('payments').take(10))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconCircle(_methodIcon(p.s('method')), kInfo),
                title: Text('${titleCase(p.s('purpose'))} · ${p.s('method').toUpperCase()}'),
                subtitle: Text('${fmtDate(p.s('createdAt'))} · ${p.s('gatewayRef')}'),
                trailing: Text(inr(p.d('amount'), paise: true), style: const TextStyle(fontWeight: FontWeight.w500)),
              ),
          ]),
        ),
      ),
    );
  }

  static IconData _methodIcon(String m) => m == 'upi' ? Icons.qr_code_2_rounded : m == 'card' ? Icons.credit_card_rounded : m == 'netbanking' ? Icons.account_balance_rounded : Icons.account_balance_wallet_rounded;

  Widget _quick(BuildContext context, IconData i, String t, VoidCallback f) => Panel(
        onTap: f,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(children: [Icon(i, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 6), Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))]),
      );
}

class TopUpScreen extends StatefulWidget {
  const TopUpScreen({super.key});
  @override
  State<TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends State<TopUpScreen> {
  final amount = TextEditingController(text: '500');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Add money')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: amount, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600), decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Amount')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [for (final a in [200, 500, 1000, 2000, 5000]) ActionChip(label: Text('₹$a'), onPressed: () => setState(() => amount.text = '$a'))]),
          const SizedBox(height: 10),
          Text('Min ₹100 · max ₹10,000 per top-up', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: BusyButton('Proceed to pay', icon: Icons.arrow_forward_rounded, onPressed: () async {
              final a = double.tryParse(amount.text) ?? 0;
              if (a < 100 || a > 10000) throw ApiException('Enter an amount between ₹100 and ₹10,000');
              final app = context.read<AppState>();
              final r = await push<J>(context, CheckoutScreen(title: 'Add money', amount: a, allowWallet: false, onPay: (p) => app.api.post('/wallet/topup', {'amount': a, 'method': p['payMethod'], ...p})));
              if (r != null && mounted) {
                await app.refreshQuiet();
                if (mounted) Navigator.pop(context);
              }
            }),
          ),
        ),
      );
}

class InvoicesScreen extends StatelessWidget {
  const InvoicesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Invoices')),
      body: AsyncView<J>(
        load: () => app.api.get('/invoices'),
        builder: (c, d, reload) {
          final list = d.l('invoices');
          if (list.isEmpty) return const EmptyBox(icon: Icons.receipt_long_outlined, title: 'No invoices yet');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (c, i) {
              final inv = list[i];
              return Panel(
                onTap: () => push(context, InvoiceDetailScreen(invoiceId: inv.s('id'))),
                child: Row(children: [
                  IconCircle(inv.s('kind') == 'rescue' ? Icons.health_and_safety_rounded : inv.s('kind') == 'community' ? Icons.home_rounded : inv.s('kind') == 'reservation' ? Icons.event_rounded : Icons.bolt_rounded, kPurple),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(inv.s('number'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${titleCase(inv.s('kind'))} · ${inv.s('stationName')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                    Text(fmtDate(inv.s('createdAt')), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                  ])),
                  Text(inr(inv.d('total'), paise: true), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}

class InvoiceDetailScreen extends StatelessWidget {
  final String invoiceId;
  const InvoiceDetailScreen({super.key, required this.invoiceId});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Tax invoice')),
      body: AsyncView<J>(
        load: () => app.api.get('/invoices/$invoiceId'),
        builder: (c, d, reload) {
          final inv = d.m('invoice');
          final seller = d.m('seller');
          final buyer = d.m('buyer');
          final text = StringBuffer()
            ..writeln('EasyEV TAX INVOICE ${inv.s('number')}')
            ..writeln('Date: ${fmtFull(inv.s('createdAt'))}')
            ..writeln('Billed to: ${buyer.s('name')} ${buyer.s('phone')}');
          for (final l in inv.l('lines')) {
            text.writeln('${l.s('label')}: ${inr(l.d('amount'), paise: true)}');
          }
          text
            ..writeln('CGST 9%: ${inr(inv.d('cgst'), paise: true)} · SGST 9%: ${inr(inv.d('sgst'), paise: true)}')
            ..writeln('TOTAL: ${inr(inv.d('total'), paise: true)} (${inv.s('method').toUpperCase()})');
          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('TAX INVOICE', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18, letterSpacing: 1))),
                  Tag(inv.s('method').toUpperCase()),
                ]),
                const SizedBox(height: 4),
                Text(inv.s('number'), style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(fmtFull(inv.s('createdAt')), style: TextStyle(color: Theme.of(context).hintColor)),
                const Divider(height: 26),
                Text(seller.s('name'), style: const TextStyle(fontWeight: FontWeight.w500)),
                Text('${seller.s('address')}\nGSTIN ${seller.s('gstin')} · SAC ${seller.s('sac')}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                const SizedBox(height: 12),
                const Text('Billed to', style: TextStyle(fontWeight: FontWeight.w500)),
                Text('${buyer.s('name')}\n${buyer.s('phone')}${buyer.s('email').isEmpty ? '' : ' · ${buyer.s('email')}'}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                if (inv.s('stationName').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Service location', style: TextStyle(fontWeight: FontWeight.w500)),
                  Text('${inv.s('stationName')}\n${inv.s('stationAddress')}${inv.s('provider').isEmpty ? '' : ' · ${inv.s('provider')} network'}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                ],
                const Divider(height: 26),
                for (final l in inv.l('lines')) KV(l.s('label'), inr(l.d('amount'), paise: true)),
                const Divider(),
                KV('Taxable value', inr(inv.d('subtotal'), paise: true)),
                KV('CGST 9%', inr(inv.d('cgst'), paise: true)),
                KV('SGST 9%', inr(inv.d('sgst'), paise: true)),
                const Divider(),
                KV('Total paid', inr(inv.d('total'), paise: true), bold: true),
              ]),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: text.toString(), subject: 'EasyEV invoice ${inv.s('number')}')), icon: const Icon(Icons.share_rounded), label: const Text('Share invoice')),
            const SizedBox(height: 8),
            Text('Sample GSTIN. PDF invoices and email delivery are enabled in Phase 2.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
          ]);
        },
      ),
    );
  }
}
