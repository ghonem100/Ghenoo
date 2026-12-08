import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/printer.dart';
import '../core/report.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'return_dialog.dart';

/// Sales, supplier purchases and phones bought from customers, one switch apart.
class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});
  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  String kind = 'sale';
  Period period = Period.today;
  String q = '';

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider)!;
    final r = periodRange(period);
    final list = ref.watch(invoicesProvider((kind: kind, from: r.from, to: r.to)));
    final shop = ref.watch(shopProvider).valueOrNull ?? Shop();
    return Scaffold(
      appBar: AppBar(title: const Text('الفواتير')),
      body: PageBody(max: 900, children: [
        SegmentedButton<String>(
          segments: [
            const ButtonSegment(value: 'sale', label: Text('بيع')),
            if (me.role.accounts) const ButtonSegment(value: 'purchase', label: Text('شراء من موردين')),
            const ButtonSegment(value: 'buy', label: Text('شراء من عملاء')),
          ],
          selected: {kind},
          onSelectionChanged: (s) => setState(() => kind = s.first),
        ),
        const Gap(),
        Row(children: [
          Expanded(child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'رقم الفاتورة أو الاسم أو الـ IMEI'),
            onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
          )),
          const SizedBox(width: 8),
          DropdownButton<Period>(
            value: period, underline: const SizedBox(),
            items: [for (final p in Period.values) DropdownMenuItem(value: p, child: Text(periodNames[p]!))],
            onChanged: (p) => setState(() => period = p ?? Period.today),
          ),
        ]),
        const Gap(),
        list.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyNote('$e'),
          data: (all) {
            final rows = all.where((i) => q.isEmpty ||
                '${i.no} ${i.partyName} ${i.lines.map((l) => '${l.name} ${l.imei}').join(' ')}'.toLowerCase().contains(q)).toList();
            if (rows.isEmpty) return const EmptyNote('مفيش فواتير في الفترة دي.');
            final total = rows.fold<double>(0, (t, i) => t + i.total), due = rows.fold<double>(0, (t, i) => t + i.due);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${fmt(rows.length)} فاتورة · ${money(total)}${due > 0.5 ? ' · باقي ${money(due)}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const Gap(8),
              Card(child: Column(children: [
                for (final inv in rows)
                  ListTile(
                    title: Text('${inv.no} — ${inv.partyName.isEmpty ? 'بدون اسم' : inv.partyName}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${fmtTime(inv.createdAt)} · ${inv.lines.map((l) => l.name).join('، ')}', maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(fmt(inv.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      if (inv.due > 0.5) Text('باقي ${fmt(inv.due)}', style: const TextStyle(fontSize: 11.5, color: AppColors.danger)),
                    ]),
                    onTap: () => _show(context, shop, inv, me),
                  ),
              ])),
            ]);
          },
        ),
      ]),
    );
  }

  void _show(BuildContext context, Shop shop, Invoice inv, Staff me) => showModalBottomSheet(
        context: context, isScrollControlled: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('فاتورة ${inv.no}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('${fmtTime(inv.createdAt)} · ${inv.staffName}${inv.partyName.isEmpty ? '' : ' · ${inv.partyName}'}',
                  style: TextStyle(color: Theme.of(c).hintColor)),
              const Gap(),
              for (var i = 0; i < inv.lines.length; i++)
                ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  title: Text(inv.lines[i].name, style: TextStyle(
                      decoration: inv.returned.contains(i) ? TextDecoration.lineThrough : null)),
                  subtitle: Text([
                    if (inv.lines[i].imei.isNotEmpty) inv.lines[i].imei,
                    if (inv.returned.contains(i)) 'مرتجع',
                  ].join(' · ')),
                  trailing: Text('${inv.lines[i].qty > 1 ? '${fmt(inv.lines[i].qty)} × ' : ''}${fmt(inv.lines[i].price)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              const Divider(),
              if (inv.discount > 0) Text('خصم ${money(inv.discount)}'),
              Text('الإجمالي ${money(inv.total)} · مدفوع ${money(inv.paid)}${inv.due > 0.5 ? ' · باقي ${money(inv.due)}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              if (inv.returnedValue > 0) Text('مرتجع ${money(inv.returnedValue)}', style: const TextStyle(color: AppColors.danger)),
              if (me.role.seeCost && inv.kind == 'sale') Text('المكسب ${money(inv.profit)}', style: const TextStyle(color: AppColors.good)),
              const Gap(14),
              if (inv.kind == 'sale') ...[
                Row(children: [
                  Expanded(child: FilledButton.icon(icon: const Icon(Icons.print), label: const Text('اطبع'),
                      onPressed: () => ReceiptPrinter.printInvoice(shop, inv))),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.send), label: const Text('واتساب'),
                      onPressed: () => sendWhatsApp(invoiceText(shop, inv), phone: inv.partyPhone))),
                ]),
                if (!inv.fullyReturned) ...[
                  const Gap(8),
                  TextButton.icon(
                    icon: const Icon(Icons.undo, color: AppColors.danger),
                    label: const Text('مرتجع / إلغاء الفاتورة', style: TextStyle(color: AppColors.danger)),
                    onPressed: () { Navigator.pop(c); returnDialog(context, ref, inv); },
                  ),
                ],
              ],
            ]),
          ),
        ),
      );
}
