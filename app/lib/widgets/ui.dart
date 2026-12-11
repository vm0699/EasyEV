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
            Icon(Icons.cloud_off_outlined, size: 44, color: Theme.of(context).hintColor),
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
            Icon(icon, size: 44, color: Theme.of(context).hintColor),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16), textAlign: TextAlign.center),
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
        padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.3))),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(action!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: accentOf(context))),
                  const SizedBox(width: 2),
                  Icon(Icons.arrow_forward_rounded, size: 15, color: accentOf(context)),
                ]),
              ),
            ),
        ]),
      );
}

/// Status chip (Figma "Status & Data"): tinted background, coloured text and a small icon.
class Tag extends StatelessWidget {
  final String text;
  final Color? color;
  final IconData? icon;

  /// Set when the chip sits on the always-dark hero card.
  final bool onDark;
  const Tag(this.text, {super.key, this.color, this.icon, this.onDark = false});
  @override
  Widget build(BuildContext context) {
    final dark = onDark || Theme.of(context).brightness == Brightness.dark;
    var c = color ?? Theme.of(context).hintColor;
    if (!dark && (c == kLime || c == kBrand)) c = kBrandDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(color: c.withValues(alpha: dark ? .14 : .10), borderRadius: BorderRadius.circular(7)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: c), const SizedBox(width: 4)],
        Text(text, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w500)),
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
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13.5))),
          const SizedBox(width: 12),
          Flexible(child: Text(v, textAlign: TextAlign.right, style: mono(size: bold ? 14.5 : 13.5, weight: bold ? FontWeight.w600 : FontWeight.w400, color: color ?? Theme.of(context).colorScheme.onSurface))),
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
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 15, color: Theme.of(context).hintColor),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 8),
          Text(value, style: mono(size: 18, weight: FontWeight.w500, color: color == kDanger || color == kWarn ? color : null), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}

/// Values in one bordered strip split by thin lines (Figma session card).
class StatStrip extends StatelessWidget {
  final List<(String, String)> items;
  final Color? lineColor;
  final Color? labelColor;
  final Color? valueColor;
  const StatStrip(this.items, {super.key, this.lineColor, this.labelColor, this.valueColor});
  @override
  Widget build(BuildContext context) {
    final line = lineColor ?? Theme.of(context).colorScheme.outline;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: line), borderRadius: BorderRadius.circular(12)),
      child: IntrinsicHeight(
        child: Row(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) VerticalDivider(width: 1, thickness: 1, color: line),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(items[i].$1, style: TextStyle(fontSize: 11.5, color: labelColor ?? Theme.of(context).hintColor)),
                  const SizedBox(height: 3),
                  Text(items[i].$2, style: mono(size: 14, weight: FontWeight.w500, color: valueColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Round outlined icon button (Figma app top bar and station row).
class CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Widget? badge;
  final Color? color;
  final Color? borderColor;
  const CircleIconButton(this.icon, {super.key, this.onTap, this.size = 42, this.badge, this.color, this.borderColor});
  @override
  Widget build(BuildContext context) {
    Widget i = Icon(icon, size: size * .45, color: color);
    if (badge != null) i = Badge(label: badge, child: i);
    return Material(
      color: Colors.transparent,
      shape: CircleBorder(side: BorderSide(color: borderColor ?? Theme.of(context).colorScheme.outline)),
      child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: size, height: size, child: Center(child: i))),
    );
  }
}

/// Notice bar: tinted strip with an icon (Figma "We'll ping you at 80%").
class NoticeBar extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color? color;
  const NoticeBar(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? accentOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: c.withValues(alpha: .10), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: .25))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35))),
      ]),
    );
  }
}

/// Menu row (Figma "Menu item"): outlined icon in a small circle, title, subtitle, chevron.
class MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const MenuRow(this.icon, this.title, {super.key, this.subtitle, this.onTap, this.trailing});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: accentOf(context).withValues(alpha: .45))),
              child: Icon(icon, size: 19, color: accentOf(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor), maxLines: 2, overflow: TextOverflow.ellipsis)],
              ]),
            ),
            trailing ?? Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
          ]),
        ),
      );
}

/// A card that groups rows with hairline dividers between them.
class RowGroup extends StatelessWidget {
  final List<Widget> children;
  const RowGroup(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(height: 1, indent: 14, endIndent: 14, color: Theme.of(context).colorScheme.outline), children[i]],
        ]),
      );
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
  final Color? track;
  final Color? textColor;
  const ScoreRing({super.key, required this.value, required this.center, this.sub, this.color, this.size = 64, this.track, this.textColor});
  @override
  Widget build(BuildContext context) {
    final c = color ?? accentOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(width: size, height: size, child: CircularProgressIndicator(value: value.clamp(0, 1), strokeWidth: size / 13, backgroundColor: track ?? c.withValues(alpha: .14), color: c, strokeCap: StrokeCap.round)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(center, style: mono(size: size / 4, weight: FontWeight.w500, color: textColor, letterSpacing: -size / 90)),
          if (sub != null) Text(sub!, style: mono(size: size / 11, color: textColor?.withValues(alpha: .6) ?? Theme.of(context).hintColor)),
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
    final c = color ?? accentOf(context);
    final mx = math.max(values.fold<double>(0, math.max), limit ?? 0);
    return SizedBox(
      height: height + 34,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (values[i] > 0) FittedBox(child: Text(valueLabel?.call(values[i]) ?? values[i].round().toString(), style: mono(size: 9.5))),
                const SizedBox(height: 2),
                Container(
                  height: mx == 0 ? 2 : math.max(2, values[i] / mx * height),
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 4),
                FittedBox(child: Text(labels[i], style: mono(size: 9.5, color: Theme.of(context).hintColor))),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Icon in a circle. Colour only for warnings and errors; everything else stays calm.
class IconCircle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconCircle(this.icon, this.color, {super.key, this.size = 40});
  @override
  Widget build(BuildContext context) {
    final alert = color == kDanger || color == kWarn || color == kAccent;
    final c = alert ? color : accentOf(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: alert ? color.withValues(alpha: .12) : Colors.transparent, border: alert ? null : Border.all(color: c.withValues(alpha: .4))),
      child: Icon(icon, color: c, size: size * .48),
    );
  }
}

class ReliabilityBadge extends StatelessWidget {
  final J rel;
  const ReliabilityBadge(this.rel, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = rel.i('score');
    final c = s >= 75 ? kLime : s >= 60 ? kWarn : kDanger;
    return Tag('${rel.s('label')} $s', color: c, icon: Icons.verified_outlined);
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

/// Station row (Figma "Station row"): pin in a circle, name, mono details, price, status chip.
class StationTile extends StatelessWidget {
  final J s;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? extra;
  final bool flat;
  const StationTile(this.s, {super.key, this.onTap, this.trailing, this.extra, this.flat = false});
  @override
  Widget build(BuildContext context) {
    final free = s.i('freeCount');
    final comp = s.i('compatibleCount');
    final wait = s.m('wait');
    final hint = Theme.of(context).hintColor;
    final status = comp == 0 ? ('No fit', kDanger, Icons.block_rounded) : free > 0 ? ('$free free', kLime, Icons.check_circle_outline_rounded) : ('Busy', kWarn, Icons.schedule_rounded);
    final notes = [
      if (extra != null) extra!,
      if (wait.i('minutes') > 0) wait.s('label'),
      if (s.mo('renewable') != null) '${s.m('renewable').i('solarPct')}% green',
      if (s.b('offPeak')) 'Off-peak now',
    ];
    final row = InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.surfaceContainerHighest),
            child: Icon(Icons.location_on_outlined, size: 19, color: hint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.s('name'), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text('${s.has('distanceKm') ? '${km(s.d('distanceKm'))} · ' : ''}${s.i('maxPowerKw')} kW · ${s.s('providerName')}', style: mono(size: 11.5, color: hint), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (notes.isNotEmpty) ...[const SizedBox(height: 3), Text(notes.join(' · '), style: TextStyle(fontSize: 11.5, color: hint), maxLines: 1, overflow: TextOverflow.ellipsis)],
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('₹${s.d('priceFromKwh').toStringAsFixed(1)}/kWh', style: mono(size: 12.5)),
            const SizedBox(height: 5),
            Tag(status.$1, color: status.$2, icon: status.$3),
          ]),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      ),
    );
    return flat ? row : Card(clipBehavior: Clip.antiAlias, child: row);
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
        Row(children: [Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))), Text('${value.round()}%', style: mono(size: 16, weight: FontWeight.w500))]),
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
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).colorScheme.outline)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 6, height: 6, decoration: BoxDecoration(color: accentOf(context), shape: BoxShape.circle)),
            const SizedBox(width: 7),
            Text('PHASE 2', style: mono(size: 10.5, letterSpacing: 1.2, color: accentOf(context))),
          ]),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(fontSize: 12.5, height: 1.4, color: Theme.of(context).hintColor)),
        ]),
      );
}

/// Small outlined label with a dot (Figma eyebrow chip, e.g. "INSIDE THE APP").
class LimeBadge extends StatelessWidget {
  final String text;
  final bool onDark;
  const LimeBadge(this.text, {super.key, this.onDark = false});
  @override
  Widget build(BuildContext context) {
    final c = onDark ? kLime : accentOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: c.withValues(alpha: .6))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 5, height: 5, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(text.toUpperCase(), style: mono(size: 10, letterSpacing: 1, color: c)),
      ]),
    );
  }
}

/// Tells the user how to read the per-10% numbers.
String perStepLabel(int step, double kwh) => '$step% = ${kwh.toStringAsFixed(1)} kWh';
