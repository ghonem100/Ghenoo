import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import 'brand.dart';
import 'format.dart';

/// The end-of-day message for the owner's WhatsApp.
String dailyReport({required Shop shop, required DayStats d, required List<Unit> shelf, required List<Item> items,
    required List<Party> parties, required Map<String, double> tills, DateTime? day}) {
  final when = day ?? DateTime.now();
  final iShelf = shelf.where((u) => u.isApple).length;
  final old = shelf.where((u) => u.daysInStock >= 30).length;
  final low = items.where((i) => i.low).toList();
  final owed = parties.where((p) => !p.isSupplier && p.balance > 0).fold<double>(0, (t, p) => t + p.balance);
  final due = parties.where((p) => p.isSupplier && p.balance > 0).fold<double>(0, (t, p) => t + p.balance);
  final cash = tills.values.fold<double>(0, (t, v) => t + v);
  final L = <String>[
    '📋 ${shop.title} — تقرير ${fmtDate(when)}',
    '',
    '💰 المبيعات: ${money(d.sales)} (${fmt(d.invoices)} فاتورة)',
    '📈 المكسب: ${money(d.profit)}',
    '📱 تلفونات اتباعت: ${fmt(d.phones)} (آيفون ${fmt(d.iphone)} · أندرويد ${fmt(d.android)})',
    if (d.items > 0) '🎧 إكسسوارات اتباعت: ${fmt(d.items)} قطعة',
    if (d.bought > 0) '🛒 اتشرى: ${fmt(d.bought)} جهاز بـ ${money(d.boughtCost)}',
    if (d.expenses > 0) '📤 المصروفات: ${money(d.expenses)}',
    if (d.creditGiven > 0) '📝 آجل اتدّى للعملاء: ${money(d.creditGiven)}',
    if (d.collected > 0) '↩️ تحصيل: ${money(d.collected)}',
    '',
    '🔐 الخزن: ${tills.entries.where((e) => e.value.abs() > 0.5).map((e) => '${e.key} ${fmt(e.value)}').join(' · ')}',
    '   الإجمالي: ${money(cash)}',
    '📦 في المخزن: ${fmt(shelf.length)} تلفون (آيفون ${fmt(iShelf)} · أندرويد ${fmt(shelf.length - iShelf)})',
    if (old > 0) '⏳ قاعدين أكتر من ٣٠ يوم: ${fmt(old)}',
    if (owed > 0) '👤 فلوس عند العملاء: ${money(owed)}',
    if (due > 0) '🏭 مستحق للموردين: ${money(due)}',
    if (low.isNotEmpty) '⚠️ نواقص: ${low.take(6).map((i) => i.name).join('، ')}',
  ];
  final staff = d.byStaff.entries.toList();
  if (staff.isNotEmpty) {
    L.add('');
    L.add('👥 الموظفين:');
    for (final e in staff) {
      final m = (e.value as Map).cast<String, dynamic>();
      L.add('   • ${m['name']}: ${money((m['sales'] as num?) ?? 0)} — ${fmt((m['phones'] as num?) ?? 0)} تلفون');
    }
  }
  return L.join('\n');
}

Future<void> sendWhatsApp(String text, {String phone = ''}) async {
  final p = waNumber(phone);
  final uri = Uri.parse('https://wa.me/${p.isEmpty ? '' : p}?text=${Uri.encodeComponent(text)}');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// The invoice as a WhatsApp message to the customer.
String invoiceText(Shop shop, Invoice inv) {
  final L = <String>[
    '🧾 *${shop.title}* — فاتورة ${inv.no}',
    fmtTime(inv.createdAt),
    if (inv.partyName.isNotEmpty) 'العميل: ${inv.partyName}',
    '',
    for (final l in inv.lines) ...[
      '• ${l.name} — ${l.qty > 1 ? '${fmt(l.qty)} × ' : ''}${money(l.price)}',
      if (l.imei.isNotEmpty) '   IMEI: ${l.imei}${l.warrantyDays > 0 ? ' · ضمان ${fmt(l.warrantyDays)} يوم' : ''}',
    ],
    '',
    if (inv.discount > 0) 'خصم: ${money(inv.discount)}',
    '*الإجمالي: ${money(inv.total)}*',
    if (inv.due > 0.5) ...['المدفوع: ${money(inv.paid)}', '*الباقي: ${money(inv.due)}*'],
    '',
    shop.terms,
    if (shop.phone.isNotEmpty) 'للتواصل: ${shop.phone}',
    '',
    '— $appName · $appTagline',
  ];
  return L.join('\n');
}
