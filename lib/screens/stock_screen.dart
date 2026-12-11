import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/cart.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'unit_form.dart';
import 'unit_sheet.dart';
import 'labels_ui.dart';
import '../core/labels.dart';

class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key, this.onlyOld = false});
  final bool onlyOld;
  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  String q = '', filter = 'الكل';

  @override
  void initState() {
    super.initState();
    if (widget.onlyOld) filter = 'قديم';
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider)!;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المخزن'),
          bottom: const TabBar(tabs: [Tab(text: 'الأجهزة'), Tab(text: 'الإكسسوارات وقطع الغيار')]),
          actions: [IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: () async => handleScan(context, ref, await scanCode(context)))],
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'دوّر بالموديل أو اللون أو الـ IMEI أو اسم الصنف'),
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
            ),
          ),
          Expanded(child: TabBarView(children: [_phones(me), _items(me)])),
        ]),
        floatingActionButton: me.role.manageStock
            ? Builder(builder: (c) => FloatingActionButton.extended(
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'),
                  onPressed: () => DefaultTabController.of(c).index == 0
                      ? Navigator.push(context, MaterialPageRoute(builder: (_) => const ReceiveUnitsScreen()))
                      : itemDialog(context, ref, null),
                ))
            : null,
      ),
    );
  }

  Widget _phones(Staff me) {
    final all = ref.watch(stockUnitsProvider);
    return all.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyNote('$e'),
      data: (list) {
        final rows = list.where((u) {
          if (filter == 'آيفون' && !u.isApple) return false;
          if (filter == 'أندرويد' && u.isApple) return false;
          if (filter == 'محجوز' && u.status != 'reserved') return false;
          if (filter == 'قديم' && u.daysInStock < 30) return false;
          return q.isEmpty || '${u.title} ${u.imei} ${u.imei2} ${u.color}'.toLowerCase().contains(q);
        }).toList();
        final value = rows.fold<double>(0, (t, u) => t + u.cost);
        return Column(children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              for (final f in ['الكل', 'آيفون', 'أندرويد', 'محجوز', 'قديم'])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(f == 'قديم' ? 'أكتر من ٣٠ يوم' : f),
                    selected: filter == f,
                    onSelected: (_) => setState(() => filter = f),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('${fmt(rows.length)} جهاز${me.role.seeCost ? ' · بسعر الشراء ${money(value)}' : ''}',
                  style: TextStyle(color: Theme.of(context).hintColor)),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? const EmptyNote('مفيش أجهزة هنا. استلم أجهزة من مورد بالـ IMEI، أو اشتري تلفون من عميل.')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 96),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (c, i) {
                      final u = rows[i];
                      return ListTile(
                        onTap: () => showUnitSheet(context, ref, u),
                        title: Text(u.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(u.imei, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12)),
                          Wrap(children: [
                            if (u.specs.isNotEmpty) Pill(u.specs),
                            for (final f in u.flags) Pill(f, danger: true),
                            if (u.status == 'reserved') Pill('محجوز — ${u.reservedFor}'),
                            if (u.daysInStock >= 30) Pill('من ${fmt(u.daysInStock)} يوم', danger: true),
                          ]),
                        ]),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(fmt(u.retail), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          if (u.wholesale > 0) Text('جملة ${fmt(u.wholesale)}', style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                        ]),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }

  Widget _items(Staff me) {
    final all = ref.watch(itemsProvider);
    return all.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyNote('$e'),
      data: (list) {
        final rows = list.where((i) => q.isEmpty || '${i.name} ${i.code} ${i.cat}'.toLowerCase().contains(q)).toList()
          ..sort((a, b) => (b.low ? 1 : 0) - (a.low ? 1 : 0));
        if (rows.isEmpty) return const EmptyNote('مفيش أصناف. ضيف الجرابات والشواحن والسماعات بالكمية.');
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 96),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (c, i) {
            final it = rows[i];
            return ListTile(
              onTap: () => _itemSheet(context, ref, it, me),
              title: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Wrap(children: [Pill(it.cat), if (it.code.isNotEmpty) Pill(it.code), if (it.low) const Pill('ناقص', danger: true)]),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${fmt(it.qty)} قطعة', style: TextStyle(fontWeight: FontWeight.w800, color: it.low ? AppColors.danger : null)),
                Text(money(it.retail), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            );
          },
        );
      },
    );
  }
}

void _itemSheet(BuildContext context, WidgetRef ref, Item it, Staff me) {
  showModalBottomSheet(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(it.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('في المخزن ${fmt(it.qty)} · قطاعي ${money(it.retail)}${it.wholesale > 0 ? ' · جملة ${money(it.wholesale)}' : ''}'
              '${me.role.seeCost ? ' · شراء ${money(it.cost)}' : ''}', style: TextStyle(color: Theme.of(c).hintColor)),
          const Gap(16),
          FilledButton.icon(icon: const Icon(Icons.add_shopping_cart), label: const Text('ضيفه للفاتورة'), onPressed: () {
            ref.read(cartProvider.notifier).addItem(it);
            Navigator.pop(c);
            ref.read(navProvider.notifier).state = 2;
          }),
          const Gap(8),
          OutlinedButton.icon(icon: const Icon(Icons.qr_code_2), label: const Text('اطبع ملصقات باركود'),
              onPressed: () => printLabelsUi(context, ref, [LabelData.item(it)], askCopies: it.qty)),
          if (me.role.manageStock) ...[
            const Gap(8),
            OutlinedButton.icon(icon: const Icon(Icons.local_shipping_outlined), label: const Text('توريد كمية جديدة'),
                onPressed: () { Navigator.pop(c); _restock(context, ref, it); }),
            const Gap(8),
            OutlinedButton.icon(icon: const Icon(Icons.fact_check_outlined), label: const Text('جرد — اكتب العدد الفعلي'),
                onPressed: () { Navigator.pop(c); _count(context, ref, it); }),
            TextButton.icon(icon: const Icon(Icons.edit_outlined), label: const Text('تعديل'),
                onPressed: () { Navigator.pop(c); itemDialog(context, ref, it); }),
          ],
        ]),
      ),
    ),
  );
}

Future<void> itemDialog(BuildContext context, WidgetRef ref, Item? it) async {
  final name = TextEditingController(text: it?.name), code = TextEditingController(text: it?.code);
  final cost = TextEditingController(text: it == null ? '' : fmtPlain(it.cost));
  final retail = TextEditingController(text: it == null ? '' : fmtPlain(it.retail));
  final whole = TextEditingController(text: it == null || it.wholesale == 0 ? '' : fmtPlain(it.wholesale));
  final qty = TextEditingController(), min = TextEditingController(text: '${it?.min ?? 2}');
  var cat = it?.cat ?? itemCats.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: Text(it == null ? 'صنف جديد' : 'تعديل ${it.name}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الصنف', hintText: 'مثلاً: جراب iPhone 13 سيليكون')),
          const Gap(),
          Row(children: [
            Expanded(child: TextField(controller: code, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'الباركود (اختياري)'))),
            IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: () async {
              final v = await scanCode(c);
              if (v != null) code.text = v;
            }),
          ]),
          const Gap(),
          Pick(label: 'القسم', value: cat, items: itemCats, onChanged: (v) => set(() => cat = v)),
          const Gap(),
          Pair(
            TextField(controller: cost, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الشراء')),
            TextField(controller: retail, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر القطاعي')),
          ),
          Pair(
            TextField(controller: whole, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الجملة')),
            TextField(controller: min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'نبّهني لما يوصل لـ')),
          ),
          if (it == null)
            TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية الموجودة دلوقتي')),
        ])),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
      ],
    )),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  ref.read(repoProvider).saveItem(
    Item(id: it?.id ?? '', name: name.text.trim(), code: code.text.trim(), cat: cat, qty: toNum(qty.text).toInt(),
        cost: toNum(cost.text), retail: toNum(retail.text), wholesale: toNum(whole.text), min: toNum(min.text).toInt()),
    isNew: it == null,
  );
  if (context.mounted) toast(context, 'اتحفظ');
}

Future<void> _restock(BuildContext context, WidgetRef ref, Item it) async {
  final qty = TextEditingController(), cost = TextEditingController(text: fmtPlain(it.cost)), paid = TextEditingController();
  Party? sup;
  var account = accounts.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: Text('توريد ${it.name}'),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        Pair(
          TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية')),
          TextField(controller: cost, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر القطعة')),
        ),
        SupplierPick(value: sup, onChanged: (p) => set(() => sup = p)),
        const Gap(),
        Pair(
          TextField(controller: paid, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'اتدفع', hintText: 'فاضي = الكل')),
          Pick(label: 'من', value: account, items: accounts, onChanged: (v) => set(() => account = v)),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ضيف للمخزن')),
      ],
    )),
  );
  final n = toNum(qty.text).toInt();
  if (ok != true || n <= 0) return;
  final total = n * toNum(cost.text);
  await ref.read(repoProvider).restockItem(item: it, qty: n, cost: toNum(cost.text), supplier: sup,
      paid: paid.text.trim().isEmpty ? total : toNum(paid.text), account: account, by: ref.read(meProvider)!);
  if (context.mounted) toast(context, 'اتضاف ${fmt(n)} من ${it.name}');
}

Future<void> _count(BuildContext context, WidgetRef ref, Item it) async {
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('جرد ${it.name}'),
      content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'العدد الفعلي على الرف', helperText: 'السيستم شايف ${fmt(it.qty)}')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('اعتمد')),
      ],
    ),
  );
  if (ok != true || c.text.trim().isEmpty) return;
  ref.read(repoProvider).countItem(it, toNum(c.text).toInt());
  if (context.mounted) toast(context, 'اتعدّل العدد');
}
