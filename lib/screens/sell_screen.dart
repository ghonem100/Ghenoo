import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/printer.dart';
import '../core/report.dart';
import '../core/theme.dart';
import '../data/cart.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'unit_sheet.dart';

class SellScreen extends ConsumerStatefulWidget {
  const SellScreen({super.key});
  @override
  ConsumerState<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends ConsumerState<SellScreen> {
  Party? party;
  final _name = TextEditingController(), _phone = TextEditingController();
  final _discount = TextEditingController(), _paid = TextEditingController();
  String account = accounts.first;
  bool busy = false;

  void _setTier(String t) => ref.read(cartProvider.notifier).setTier(t,
      units: ref.read(stockUnitsProvider).valueOrNull ?? [], items: ref.read(itemsProvider).valueOrNull ?? []);

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code == null || code.isEmpty || !mounted) return;
    final repo = ref.read(repoProvider);
    final u = await repo.unitByImei(code);
    if (!mounted) return;
    if (u != null) {
      if (!u.inStock) return toast(context, '«${u.title}» اتباع قبل كده (${u.saleNo})', error: true);
      if (u.flags.isNotEmpty && !await confirm(context, '«${u.title}»: ${u.flags.join(' و ')}. تبيعه برضه؟')) return;
      final err = ref.read(cartProvider.notifier).addUnit(u);
      if (err != null && mounted) toast(context, err, error: true);
      return;
    }
    final it = await repo.itemByCode(code);
    if (!mounted) return;
    if (it != null) return ref.read(cartProvider.notifier).addItem(it);
    await handleScan(context, ref, code);   // unknown: offers to buy it in
  }

  Future<void> _pickFromStock() async {
    final units = ref.read(stockUnitsProvider).valueOrNull ?? [];
    final items = ref.read(itemsProvider).valueOrNull ?? [];
    final picked = await showModalBottomSheet<Object>(
      context: context, isScrollControlled: true,
      builder: (c) => _StockPicker(units: units, items: items),
    );
    if (!mounted || picked == null) return;
    if (picked is Unit) {
      if (picked.flags.isNotEmpty && !await confirm(context, '«${picked.title}»: ${picked.flags.join(' و ')}. تبيعه برضه؟')) return;
      final err = ref.read(cartProvider.notifier).addUnit(picked);
      if (err != null && mounted) toast(context, err, error: true);
    } else if (picked is Item) {
      ref.read(cartProvider.notifier).addItem(picked);
    }
  }

  Future<void> _addFree() async {
    final n = TextEditingController(), p = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('صنف مش متسجل في المخزن'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: const InputDecoration(labelText: 'الاسم')),
        const Gap(),
        TextField(controller: p, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر')),
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ضيف'))],
    ));
    if (ok == true && n.text.trim().isNotEmpty && toNum(p.text) > 0) {
      ref.read(cartProvider.notifier).addFree(n.text.trim(), toNum(p.text));
    }
  }

  Future<void> _pickParty() async {
    final list = (ref.read(partiesProvider).valueOrNull ?? []).where((p) => !p.isSupplier).toList();
    final p = await showModalBottomSheet<Party>(context: context, isScrollControlled: true, builder: (c) => _PartyPicker(list: list));
    if (p == null) return;
    setState(() => party = p);
    if (p.isTrader) _setTier('wholesale');
  }

  Future<void> _save(Cart cart) async {
    final me = ref.read(meProvider)!;
    if (cart.isEmpty) return toast(context, 'الفاتورة فاضية', error: true);
    if (cart.lines.any((l) => l.price <= 0)) return toast(context, 'فيه صنف من غير سعر', error: true);
    final discount = toNum(_discount.text);
    final total = (cart.subtotal - discount).clamp(0, double.infinity).toDouble();
    final deposit = cart.deposits.values.fold<double>(0, (t, d) => t + d);
    final paidNow = _paid.text.trim().isEmpty ? (total - deposit).clamp(0, total).toDouble() : toNum(_paid.text);
    final due = total - deposit - paidNow;
    final hasParty = party != null || _name.text.trim().isNotEmpty;
    if (due > 0.5 && !hasParty) return toast(context, 'فيه باقي ${money(due)} — اختار العميل أو اكتب اسمه', error: true);
    setState(() => busy = true);
    final inv = await ref.read(repoProvider).sell(
      lines: cart.lines, party: party, newName: _name.text, newPhone: _phone.text, tier: cart.tier,
      kind: cart.tier == 'wholesale' ? 'trader' : 'retail',
      discount: discount, paidNow: paidNow, account: account, by: me, deposits: cart.deposits,
    );
    if (!mounted) return;
    ref.read(cartProvider.notifier).clear();
    setState(() {
      busy = false;
      party = null;
      for (final c in [_name, _phone, _discount, _paid]) {
        c.clear();
      }
    });
    _done(inv);
  }

  void _done(Invoice inv) {
    final shop = ref.read(shopProvider).valueOrNull ?? Shop();
    showDialog(context: context, builder: (c) => AlertDialog(
      icon: const Icon(Icons.check_circle, color: AppColors.good, size: 40),
      title: Text('اتسجلت فاتورة ${inv.no}'),
      content: Text('الإجمالي ${money(inv.total)}${inv.due > 0.5 ? '\nالباقي على ${inv.partyName}: ${money(inv.due)}' : ''}',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
      actions: [
        OutlinedButton.icon(icon: const Icon(Icons.print), label: const Text('اطبع'),
            onPressed: () => ReceiptPrinter.printInvoice(shop, inv)),
        OutlinedButton.icon(icon: const Icon(Icons.send), label: const Text('واتساب'),
            onPressed: () => sendWhatsApp(invoiceText(shop, inv), phone: inv.partyPhone)),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('فاتورة جديدة')),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final n = ref.read(cartProvider.notifier);
    final discount = toNum(_discount.text);
    final total = (cart.subtotal - discount).clamp(0, double.infinity).toDouble();
    final deposit = cart.deposits.values.fold<double>(0, (t, d) => t + d);
    final paid = _paid.text.trim().isEmpty ? (total - deposit).clamp(0, total).toDouble() : toNum(_paid.text);
    final due = total - deposit - paid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('بيعة جديدة'),
        actions: [if (!cart.isEmpty) TextButton(onPressed: () async {
          if (await confirm(context, 'تفضّي الفاتورة؟')) n.clear();
        }, child: const Text('تفضية'))],
      ),
      body: PageBody(max: 760, children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'retail', label: Text('قطاعي'), icon: Icon(Icons.person_outline)),
            ButtonSegment(value: 'wholesale', label: Text('جملة للتجار'), icon: Icon(Icons.store_outlined)),
          ],
          selected: {cart.tier},
          onSelectionChanged: (s) => _setTier(s.first),
        ),
        const Gap(),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('امسح'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: _pickFromStock, icon: const Icon(Icons.search), label: const Text('من المخزن'))),
          const SizedBox(width: 8),
          IconButton.outlined(tooltip: 'صنف مش متسجل', onPressed: _addFree, icon: const Icon(Icons.add)),
        ]),
        const Gap(),
        if (cart.isEmpty)
          const EmptyNote('امسح الـ IMEI أو باركود الإكسسوار، أو اختار من المخزن.')
        else
          Card(child: Column(children: [
            for (var i = 0; i < cart.lines.length; i++) _lineTile(cart.lines[i], i, n),
          ])),

        const SectionTitle('العميل'),
        if (party != null)
          Card(child: ListTile(
            leading: const Icon(Icons.person),
            title: Text(party!.name),
            subtitle: Text('${party!.kindName}${party!.balance > 0.5 ? ' · عليه ${money(party!.balance)}' : ''}'),
            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => party = null)),
          ))
        else ...[
          OutlinedButton.icon(onPressed: _pickParty, icon: const Icon(Icons.people_outline), label: const Text('اختار عميل أو تاجر متسجل')),
          const Gap(8),
          Pair(
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'أو اسم عميل جديد'), onChanged: (_) => setState(() {})),
            TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'موبايله')),
          ),
        ],

        const SectionTitle('الدفع'),
        Pair(
          TextField(controller: _discount, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'خصم (ج.م)')),
          Pick(label: 'الدفع في', value: account, items: accounts, onChanged: (v) => setState(() => account = v)),
        ),
        TextField(controller: _paid, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'دفع دلوقتي (ج.م)', hintText: 'فاضي = دفع الكل · ٠ = آجل')),
        const Gap(14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            _sum('الإجمالي', money(total), big: true),
            if (deposit > 0) _sum('عربون مدفوع قبل كده', money(deposit)),
            if (due > 0.5) _sum('الباقي على العميل', money(due), danger: true),
          ]),
        ),
        const Gap(14),
        FilledButton.icon(
          onPressed: busy || cart.isEmpty ? null : () => _save(cart),
          icon: const Icon(Icons.check),
          label: Text('سجّل البيعة ${cart.isEmpty ? '' : '— ${money(total)}'}'),
        ),
      ]),
    );
  }

  Widget _sum(String l, String v, {bool big = false, bool danger = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(l, style: const TextStyle(color: AppColors.ink))),
          Text(v, style: TextStyle(fontSize: big ? 22 : 15, fontWeight: FontWeight.w900,
              color: danger ? AppColors.danger : AppColors.gold)),
        ]),
      );

  Widget _lineTile(Line l, int i, CartNotifier n) => ListTile(
        title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: l.imei.isNotEmpty
            ? Text(l.imei, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12))
            : (l.type == 'item'
                ? Row(children: [
                    IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_circle_outline), onPressed: () => n.update(i, qty: l.qty - 1)),
                    Text('${l.qty}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_circle_outline), onPressed: () => n.update(i, qty: l.qty + 1)),
                  ])
                : null),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: () async {
              final c = TextEditingController(text: l.price.toStringAsFixed(0));
              final v = await showDialog<String>(context: context, builder: (d) => AlertDialog(
                title: Text('سعر ${l.name}'),
                content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
                    onSubmitted: (x) => Navigator.pop(d, x)),
                actions: [FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('تمام'))],
              ));
              if (v != null && toNum(v) > 0) n.update(i, price: toNum(v));
            },
            child: Text(fmt(l.total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.danger), onPressed: () => n.remove(i)),
        ]),
      );
}

class _StockPicker extends StatefulWidget {
  const _StockPicker({required this.units, required this.items});
  final List<Unit> units;
  final List<Item> items;
  @override
  State<_StockPicker> createState() => _StockPickerState();
}

class _StockPickerState extends State<_StockPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final u = widget.units.where((x) => q.isEmpty || '${x.title} ${x.imei} ${x.color}'.toLowerCase().contains(q)).take(60).toList();
    final it = widget.items.where((x) => q.isEmpty || '${x.name} ${x.code}'.toLowerCase().contains(q)).take(60).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'اكتب الموديل أو الـ IMEI أو اسم الصنف'),
                onChanged: (v) => setState(() => q = v.trim().toLowerCase())),
          ),
          Expanded(child: ListView(children: [
            if (u.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text('أجهزة', style: TextStyle(fontWeight: FontWeight.w800))),
            for (final x in u)
              ListTile(
                title: Text(x.title),
                subtitle: Text('${x.imei}${x.status == 'reserved' ? ' · محجوز لـ ${x.reservedFor}' : ''}'),
                trailing: Text(fmt(x.retail), style: const TextStyle(fontWeight: FontWeight.w800)),
                onTap: () => Navigator.pop(context, x),
              ),
            if (it.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('إكسسوارات', style: TextStyle(fontWeight: FontWeight.w800))),
            for (final x in it)
              ListTile(
                title: Text(x.name),
                subtitle: Text('في المخزن ${fmt(x.qty)}'),
                trailing: Text(fmt(x.retail), style: const TextStyle(fontWeight: FontWeight.w800)),
                onTap: () => Navigator.pop(context, x),
              ),
          ])),
        ]),
      ),
    );
  }
}

class _PartyPicker extends StatefulWidget {
  const _PartyPicker({required this.list});
  final List<Party> list;
  @override
  State<_PartyPicker> createState() => _PartyPickerState();
}

class _PartyPickerState extends State<_PartyPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final rows = widget.list.where((p) => q.isEmpty || '${p.name} ${p.phone}'.toLowerCase().contains(q)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'اسم أو موبايل'),
                onChanged: (v) => setState(() => q = v.trim().toLowerCase())),
          ),
          Expanded(child: ListView(children: [
            for (final p in rows)
              ListTile(
                leading: Icon(p.isTrader ? Icons.store : Icons.person_outline),
                title: Text(p.name),
                subtitle: Text('${p.kindName}${p.phone.isEmpty ? '' : ' · ${p.phone}'}'),
                trailing: p.balance > 0.5 ? Text('عليه ${fmt(p.balance)}', style: const TextStyle(color: AppColors.danger)) : null,
                onTap: () => Navigator.pop(context, p),
              ),
          ])),
        ]),
      ),
    );
  }
}
