import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/json.dart';
import '../core/theme.dart';

void snack(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? kDanger : null));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: kDanger, foregroundColor: Colors.white) : null, onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

/// Runs [fn]; shows API errors as a snackbar. Returns true when it succeeded.
Future<bool> guard(BuildContext context, Future<void> Function() fn) async {
  try {
    await fn();
    return true;
  } on ApiException catch (e) {
    if (context.mounted) snack(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) snack(context, 'Something went wrong: $e', error: true);
  }
  return false;
}

/// Loads data once with loading / error / retry states and pull-to-refresh support.
class AsyncView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Duration? poll;
  const AsyncView({super.key, required this.load, required this.builder, this.poll});
  @override
  State<AsyncView<T>> createState() => AsyncViewState<T>();
}

class AsyncViewState<T> extends State<AsyncView<T>> {
  T? data;
  Object? error;
  bool loading = true;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    reload();
    if (widget.poll != null) _pollLoop();
  }

  Future<void> _pollLoop() async {
    while (!_disposed) {
      await Future.delayed(widget.poll!);
      if (_disposed) break;
      try {
        final d = await widget.load();
        if (!_disposed && mounted) setState(() => data = d);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> reload() async {
    if (data == null) setState(() => loading = true);
    try {
      final d = await widget.load();
      if (mounted) setState(() {
        data = d;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        error = e;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading && data == null) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    if (error != null && data == null) return ErrorBox(message: '$error', onRetry: reload);
    return widget.builder(context, data as T, reload);
  }
}

class ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const ErrorBox({super.key, required this.message, this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 52, color: kDanger),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[const SizedBox(height: 14), OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again'))],
          ]),
        ),
      );
}

class EmptyBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  const EmptyBox({super.key, required this.icon, required this.title, this.subtitle, this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: .5)),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16), textAlign: TextAlign.center),
            if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor))],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

class Tag extends StatelessWidget {
  final String text;
  final Color? color;
  final IconData? icon;
  const Tag(this.text, {super.key, this.color, this.icon});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: .13), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: c), const SizedBox(width: 3)],
        Text(text, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class StatusTag extends StatelessWidget {
  final String status;
  const StatusTag(this.status, {super.key});
  @override
  Widget build(BuildContext context) => Tag(titleCase(status), color: statusColor(status));
}

class KV extends StatelessWidget {
  final String k;
  final String v;
  final bool bold;
  final Color? color;
  const KV(this.k, this.v, {super.key, this.bold = false, this.color});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k, style: TextStyle(color: Theme.of(context).hintColor))),
          const SizedBox(width: 12),
          Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color))),
        ]),
      );
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});
  @override
  Widget build(BuildContext context) => Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  const StatTile(this.label, this.value, this.icon, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: c, size: 20)),
        const SizedBox(height: 10),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor), maxLines: 2),
      ]),
    );
  }
}

/// Primary button that shows a spinner while its async action runs and reports API errors.
class BusyButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Future<void> Function()? onPressed;
  final bool outlined;
  final Color? color;
  const BusyButton(this.label, {super.key, this.icon, this.onPressed, this.outlined = false, this.color});
  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool busy = false;
  Future<void> _run() async {
    if (busy || widget.onPressed == null) return;
    setState(() => busy = true);
    await guard(context, widget.onPressed!);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
        : Row(mainAxisSize: MainAxisSize.min, children: [if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)], Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis))]);
    if (widget.outlined) return OutlinedButton(onPressed: widget.onPressed == null ? null : _run, child: child);
    return FilledButton(style: widget.color != null ? FilledButton.styleFrom(backgroundColor: widget.color, foregroundColor: Colors.white) : null, onPressed: widget.onPressed == null ? null : _run, child: child);
  }
}

class ScoreRing extends StatelessWidget {
  final double value; // 0..1
  final String center;
  final String? sub;
  final Color? color;
  final double size;
  const ScoreRing({super.key, required this.value, required this.center, this.sub, this.color, this.size = 64});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(width: size, height: size, child: CircularProgressIndicator(value: value.clamp(0, 1), strokeWidth: size / 10, backgroundColor: c.withValues(alpha: .14), color: c, strokeCap: StrokeCap.round)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: size / 4.2)),
          if (sub != null) Text(sub!, style: TextStyle(fontSize: size / 8.5, color: Theme.of(context).hintColor)),
        ]),
      ]),
    );
  }
}

/// Simple bar chart (no external chart dependency).
class MiniBars extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color? color;
  final double height;
  final String Function(double)? valueLabel;
  final double? limit;
  const MiniBars({super.key, required this.values, required this.labels, this.color, this.height = 140, this.valueLabel, this.limit});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final mx = math.max(values.fold<double>(0, math.max), limit ?? 0);
    return SizedBox(
      height: height + 34,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (values[i] > 0) FittedBox(child: Text(valueLabel?.call(values[i]) ?? values[i].round().toString(), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600))),
                const SizedBox(height: 2),
                Container(
                  height: mx == 0 ? 2 : math.max(2, values[i] / mx * height),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [c.withValues(alpha: .55), c], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(child: Text(labels[i], style: TextStyle(fontSize: 9.5, color: Theme.of(context).hintColor))),
              ]),
            ),
          ),
      ]),
    );
  }
}

class IconCircle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconCircle(this.icon, this.color, {super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: .13), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: size * .52),
      );
}

class ReliabilityBadge extends StatelessWidget {
  final J rel;
  const ReliabilityBadge(this.rel, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = rel.i('score');
    final c = s >= 90 ? const Color(0xFF16A34A) : s >= 75 ? kBrand : s >= 60 ? kWarn : kDanger;
    return Tag('$s · ${rel.s('label')}', color: c, icon: Icons.verified_rounded);
  }
}

IconData amenityIcon(String a) {
  switch (a) {
    case 'mall':
      return Icons.local_mall_rounded;
    case 'restaurant':
      return Icons.restaurant_rounded;
    case 'cafe':
      return Icons.local_cafe_rounded;
    case 'workplace':
      return Icons.business_center_rounded;
    case 'hotel':
      return Icons.hotel_rounded;
    case 'park':
      return Icons.park_rounded;
    case 'restroom':
      return Icons.wc_rounded;
    case 'wifi':
      return Icons.wifi_rounded;
    default:
      return Icons.place_rounded;
  }
}

String amenityLabel(String a) => const {
      'mall': 'Shopping mall',
      'restaurant': 'Restaurant',
      'cafe': 'Café',
      'workplace': 'Offices',
      'hotel': 'Hotel',
      'park': 'Park / walk',
      'restroom': 'Restroom',
      'wifi': 'Wi-Fi',
    }[a] ??
    titleCase(a);

class StationTile extends StatelessWidget {
  final J s;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? extra;
  const StationTile(this.s, {super.key, this.onTap, this.trailing, this.extra});
  @override
  Widget build(BuildContext context) {
    final free = s.i('freeCount');
    final comp = s.i('compatibleCount');
    final wait = s.m('wait');
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
          child: Icon(Icons.ev_station_rounded, color: hexColor(s.s('providerColor'))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text('${s.s('area')} · ${s.s('providerName')}${s.has('distanceKm') ? ' · ${km(s.d('distanceKm'))}' : ''}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Tag(comp == 0 ? 'Not compatible' : '$free/$comp free', color: comp == 0 ? Colors.grey : free > 0 ? const Color(0xFF16A34A) : kWarn, icon: Icons.bolt_rounded),
              Tag('${s.i('maxPowerKw')} kW', color: kInfo),
              Tag('from ₹${s.d('priceFromKwh').toStringAsFixed(1)}/kWh', color: Theme.of(context).hintColor),
              if (wait.i('minutes') > 0) Tag(wait.s('label'), color: kWarn, icon: Icons.timer_outlined),
              if (s.mo('renewable') != null) Tag('${s.m('renewable').i('solarPct')}% green', color: const Color(0xFF059669), icon: Icons.solar_power_rounded),
              if (s.b('offPeak')) const Tag('Off-peak', color: kAccent, icon: Icons.nightlight_round),
              if (extra != null) Tag(extra!, color: kBrand),
            ]),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

Color hexColor(String hex, [Color fallback = kBrand]) {
  try {
    return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
  } catch (_) {
    return fallback;
  }
}

class SocSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  const SocSlider({super.key, required this.label, required this.value, required this.onChanged, this.min = 0, this.max = 100});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))), Text('${value.round()}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))]),
        Slider(value: value.clamp(min, max), min: min, max: max, divisions: (max - min).round(), onChanged: onChanged),
      ]);
}

/// Marks a capability that is planned for Phase 2 (production release).
class Phase2Note extends StatelessWidget {
  final String text;
  const Phase2Note(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: kLime, borderRadius: BorderRadius.circular(20)), child: const Text('PHASE 2', style: TextStyle(color: kInk, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .5))),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor))),
        ]),
      );
}

/// Minimal feature tile used on the Home grid.
class FeatureTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const FeatureTile(this.icon, this.label, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: cs.outline)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 21)),
            Text(label, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.15, letterSpacing: -0.2)),
          ]),
        ),
      ),
    );
  }
}

/// Small lime pill label (Voltra style).
class LimeBadge extends StatelessWidget {
  final String text;
  const LimeBadge(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: kLime, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: const TextStyle(color: kInk, fontSize: 11, fontWeight: FontWeight.w800)),
      );
}

/// Tells the user how to read the per-10% numbers.
String perStepLabel(int step, double kwh) => '$step% = ${kwh.toStringAsFixed(1)} kWh';
