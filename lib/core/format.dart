import 'dart:math';

import 'package:intl/intl.dart';

final _money = NumberFormat.decimalPattern('ar_EG');

/// 12500 -> ١٢٬٥٠٠
String fmt(num? n) => _money.format((n ?? 0).round() == n ? (n ?? 0).round() : (n ?? 0));

String money(num? n) => '${fmt(n)} ج.م';

String fmtDate(DateTime d) => DateFormat('d MMM', 'ar').format(d);
String fmtTime(DateTime d) {
  final now = DateTime.now();
  final same = d.year == now.year && d.month == now.month && d.day == now.day;
  return (same ? '' : '${fmtDate(d)} ') + DateFormat('h:mm a', 'ar').format(d);
}

/// Key of the daily stats document, e.g. 2026-12-01 (device local time).
String dayKey([DateTime? d]) => DateFormat('yyyy-MM-dd').format(d ?? DateTime.now());

String digits(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');

/// Egyptian mobile 010… -> 2010… for wa.me links.
String waNumber(String? phone) {
  var p = digits(phone);
  if (p.startsWith('0')) p = '2$p';
  return p;
}

final _rnd = Random.secure();
String newId() =>
    DateTime.now().microsecondsSinceEpoch.toRadixString(36) + _rnd.nextInt(1 << 30).toRadixString(36);

/// Invoice number from the date and time to the second: F1208-143207.
/// A random 3-digit suffix repeated within a busy day; the clock doesn't.
String docNo(String prefix) {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '$prefix${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}${two(d.second)}';
}

double toNum(String? s) {
  // accept Arabic-Indic digits typed on an Arabic keyboard
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var t = (s ?? '').trim();
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i');
  }
  t = t.replaceAll('٫', '.').replaceAll(',', '');
  return double.tryParse(t) ?? 0;
}
