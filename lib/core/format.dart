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

/// Short human number for invoices: F1201-482
String docNo(String prefix) {
  final d = DateTime.now();
  return '$prefix${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}-${_rnd.nextInt(1000).toString().padLeft(3, '0')}';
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
