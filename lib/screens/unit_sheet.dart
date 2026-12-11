import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/cart.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'buy_screen.dart';
import 'labels_ui.dart';
import '../core/labels.dart';
import 'return_dialog.dart';
import 'unit_form.dart';

/// Scan anything, anywhere: a phone opens its card, an accessory goes into the cart,
/// an unknown IMEI offers to buy it in.
Future<void> handleScan(BuildContext context, WidgetRef ref, String? code) async {
  if (code == null || code.trim().isEmpty) return;
  final repo = ref.read(repoProvider);
  final u = await repo.unitByImei(code);
  if (!context.mounted) return;
  if (u != null) return showUnitSheet(context, ref, u);
  final it = await repo.itemByCode(code);
  if (!context.mounted) return;
  if (it != null) {
    ref.read(cartProvider.notifier).addItem(it);
    toast(context, 'اتضاف للفاتورة: ${it.name}');
    ref.read(navProvider.notifier).state = 2;
    return;
  }
  final me = ref.read(meProvider);
  final r = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('الرقم $code مش متسجل', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const Gap(6),
          Text('مش لاقيه في الأجهزة ولا الإكسسوارات.', style: TextStyle(color: Theme.of(c).hintColor)),
          const Gap(16),
          FilledButton.icon(onPressed: () => Navigator.pop(c, 'buy'), icon: const Icon(Icons.shopping_bag_outlined),
              label: const Text('شراء الجهاز ده من عميل')),
          if (me?.role.manageStock == true) ...[
            const Gap(8),
            OutlinedButton.icon(onPressed: () => Navigator.pop(c, 'receive'), icon: const Icon(Icons.add_box_outlined),
                label: const Text('استلام أجهزة من مورد')),
          ],
        ]),
      ),
    ),
  );
  if (!context.mounted) return;
  if (r == 'buy') Navigator.push(context, MaterialPageRoute(builder: (_) => BuyScreen(imei: code)));
  if (r == 'receive') Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiveUnitsScreen(firstImei: code)));
}

Future<void> showUnitSheet(BuildContext context, WidgetRef ref, Unit u) {
  final me = ref.read(meProvider);
  final money = me?.role.seeCost == true;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(u.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const Gap(4),
          Text('IMEI ${u.imei}${u.imei2.isEmpty ? '' : '  ·  ${u.imei2}'}', textDirection: TextDirection.ltr, textAlign: TextAlign.end,
              style: TextStyle(color: Theme.of(c).hintColor, fontFamily: 'monospace')),
          Wrap(children: [
            if (u.specs.isNotEmpty) Pill(u.specs),
            for (final f in u.flags) Pill(f, danger: true),
            if (u.status == 'sold') Pill('اتباع ${u.saleNo}', danger: true),
            if (u.status == 'reserved') Pill('محجوز لـ ${u.reservedFor} — عربون ${fmt(u.deposit)}'),
            if (u.inStock) Pill('في المخزن من ${fmt(u.daysInStock)} يوم', danger: u.daysInStock >= 30),
            if (u.warrantyDays > 0) Pill('ضمان ${fmt(u.warrantyDays)} يوم'),
          ]),
          const Gap(14),
          Row(children: [
            Expanded(child: StatTile(value: fmt(u.retail), label: 'قطاعي')),
            const SizedBox(width: 8),
            Expanded(child: StatTile(value: u.wholesale > 0 ? fmt(u.wholesale) : '—', label: 'جملة')),
            if (money) ...[
              const SizedBox(width: 8),
              Expanded(child: StatTile(value: fmt(u.cost), label: 'سعر الشراء', color: AppColors.muted)),
            ],
          ]),
          if (u.partyName.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('${u.source == 'supplier' ? 'المورد' : 'اتشرى من'}: ${u.partyName}', style: TextStyle(color: Theme.of(c).hintColor)),
          ),
          const Gap(16),
          if (u.inStock)
            FilledButton.icon(
              icon: const Icon(Icons.point_of_sale),
              label: const Text('بيع الجهاز ده'),
              onPressed: () async {
                if (u.flags.isNotEmpty && !await confirm(c, '«${u.title}»: ${u.flags.join(' و ')}. تبيعه برضه؟')) return;
                final err = ref.read(cartProvider.notifier).addUnit(u);
                if (c.mounted) Navigator.pop(c);
                if (err != null) {
                  if (context.mounted) toast(context, err, error: true);
                  return;
                }
                ref.read(navProvider.notifier).state = 2;
              },
            ),
          if (u.status == 'sold' && u.saleNo.isNotEmpty) ...[
            const Gap(8),
            OutlinedButton.icon(
              icon: const Icon(Icons.undo),
              label: Text('مرتجع — رجّع الجهاز من فاتورة ${u.saleNo}'),
              onPressed: () async {
                Navigator.pop(c);
                final inv = await ref.read(repoProvider).invoiceByNo(u.saleNo);
                if (!context.mounted) return;
                if (inv == null) return toast(context, 'مش لاقي الفاتورة ${u.saleNo}', error: true);
                await returnDialog(context, ref, inv, onlyRefId: u.id);
              },
            ),
          ],
          if (u.inStock) ...[
            const Gap(8),
            OutlinedButton.icon(icon: const Icon(Icons.qr_code_2), label: const Text('اطبع ملصق باركود'),
                onPressed: () => printLabelsUi(context, ref, [LabelData.unit(u)])),
          ],
          if (u.status == 'stock') ...[
            const Gap(8),
            OutlinedButton.icon(icon: const Icon(Icons.bookmark_add_outlined), label: const Text('حجز بعربون'),
                onPressed: () { Navigator.pop(c); _reserve(context, ref, u); }),
          ],
          if (u.status == 'reserved') ...[
            const Gap(8),
            OutlinedButton.icon(icon: const Icon(Icons.bookmark_remove_outlined), label: const Text('إلغاء الحجز'),
                onPressed: () async {
                  Navigator.pop(c);
                  final refund = await confirm(context, 'ترجّع العربون (${fmt(u.deposit)} ج.م) للعميل؟', yes: 'أيوه، رجّعه');
                  ref.read(repoProvider).cancelReserve(u, refund: refund, account: 'كاش', by: ref.read(meProvider)!);
                }),
          ],
          if (me?.role.manageStock == true && u.inStock) ...[
            const Gap(8),
            TextButton.icon(icon: const Icon(Icons.edit_outlined), label: const Text('تعديل البيانات والأسعار'),
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => EditUnitScreen(unit: u)));
                }),
          ],
        ]),
      ),
    ),
  );
}

Future<void> _reserve(BuildContext context, WidgetRef ref, Unit u) async {
  final name = TextEditingController(), dep = TextEditingController();
  var account = accounts.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text('حجز ${u.title}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم العميل وموبايله')),
          const Gap(),
          TextField(controller: dep, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'العربون (ج.م)')),
          const Gap(),
          Pick(label: 'اتدفع في', value: account, items: accounts, onChanged: (v) => set(() => account = v)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('احجز')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  await ref.read(repoProvider).reserve(u, forName: name.text.trim(), deposit: toNum(dep.text), account: account, by: ref.read(meProvider)!);
  if (context.mounted) toast(context, 'اتحجز ${u.title}');
}
