import 'package:intl/intl.dart';

final _inr0 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _inr2 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

String inr(num v, {bool paise = false}) => paise ? _inr2.format(v) : _inr0.format(v);

DateTime? parseDt(String? iso) => iso == null || iso.isEmpty ? null : DateTime.tryParse(iso)?.toLocal();

String fmtTime(String? iso) {
  final d = parseDt(iso);
  return d == null ? '—' : DateFormat('h:mm a').format(d);
}

String fmtDate(String? iso) {
  final d = parseDt(iso);
  return d == null ? '—' : DateFormat('d MMM, h:mm a').format(d);
}

String fmtDay(String? iso) {
  final d = parseDt(iso);
  return d == null ? '—' : DateFormat('EEE, d MMM').format(d);
}

String fmtFull(String? iso) {
  final d = parseDt(iso);
  return d == null ? '—' : DateFormat('d MMM yyyy, h:mm a').format(d);
}

String ago(String? iso) {
  final d = parseDt(iso);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return DateFormat('d MMM').format(d);
}

String mins(num m) {
  final v = m.round();
  if (v >= 60) return v % 60 == 0 ? '${v ~/ 60} h' : '${v ~/ 60} h ${v % 60} min';
  return '$v min';
}

String km(num v) => v < 1 ? '${(v * 1000).round()} m' : '${v.toStringAsFixed(1)} km';

String titleCase(String s) => s.replaceAll('_', ' ').split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
