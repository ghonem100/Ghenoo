import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import '../core/labels.dart';
import 'labels_ui.dart';

/// The phone spec fields, shared by receiving, buying and editing.
/// Battery health shows for iPhone only; Android shows RAM instead.
class DevForm {
  DevForm([Unit? u])
      : brand = u?.brand ?? 'Apple',
        cond = u?.cond ?? conditions.first,
        lock = u?.lock ?? locks.first,
        tax = u?.tax ?? taxes.first,
        box = u?.box ?? false,
        model = TextEditingController(text: u?.model),
        storage = TextEditingController(text: u?.storage),
        ram = TextEditingController(text: u?.ram),
        color = TextEditingController(text: u?.color),
        batt = TextEditingController(text: u?.batt),
        parts = TextEditingController(text: u?.parts),
        imei2 = TextEditingController(text: u?.imei2),
        warranty = TextEditingController(text: (u?.warrantyDays ?? 0) > 0 ? '${u!.warrantyDays}' : ''),
        retail = TextEditingController(text: (u?.retail ?? 0) > 0 ? fmtPlain(u!.retail) : ''),
        wholesale = TextEditingController(text: (u?.wholesale ?? 0) > 0 ? fmtPlain(u!.wholesale) : ''),
        cost = TextEditingController(text: (u?.cost ?? 0) > 0 ? fmtPlain(u!.cost) : '');

  String brand, cond, lock, tax;
  bool box;
  final TextEditingController model, storage, ram, color, batt, parts, imei2, warranty, retail, wholesale, cost;

  bool get isApple => brand == 'Apple';

  Unit toUnit({String id = '', String imei = '', double? costOverride}) => Unit(
        id: id, imei: imei, imei2: imei2.text.trim(), brand: brand, model: model.text.trim(),
        storage: digits(storage.text), ram: isApple ? '' : digits(ram.text), color: color.text.trim(), cond: cond,
        batt: isApple ? digits(batt.text) : '', lock: lock, tax: tax, box: box, parts: parts.text.trim(),
        cost: costOverride ?? toNum(cost.text), retail: toNum(retail.text), wholesale: toNum(wholesale.text),
        warrantyDays: toNum(warranty.text).toInt(),
      );

  List<Widget> fields(void Function(VoidCallback) set, {bool prices = true, bool showCost = true, bool showImei2 = true}) => [
        Pair(
          Pick(label: 'الماركة', value: brand, items: brands, onChanged: (v) => set(() => brand = v)),
          TextField(controller: model, decoration: InputDecoration(labelText: 'الموديل', hintText: 'مثلاً: ${modelHints[brand] ?? 'اسم الموديل'}')),
        ),
        Pair(
          TextField(controller: storage, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المساحة (GB)', hintText: '128')),
          isApple
              ? TextField(controller: batt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'صحة البطارية %', hintText: '85'))
              : TextField(controller: ram, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الرامات (GB)', hintText: '8')),
        ),
        Pair(
          TextField(controller: color, decoration: const InputDecoration(labelText: 'اللون')),
          Pick(label: 'الحالة', value: cond, items: conditions, onChanged: (v) => set(() => cond = v)),
        ),
        Pair(
          Pick(label: isApple ? 'iCloud' : 'حساب جوجل (FRP)', value: lock, items: locks, onChanged: (v) => set(() => lock = v)),
          Pick(label: 'الجمارك / التسجيل', value: tax, items: taxes, onChanged: (v) => set(() => tax = v)),
        ),
        if (lock != 'مفتوح')
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('⚠️ جهاز مقفول ممكن مايتباعش أو يطلع مسروق — اتأكد قبل ما تكمّل.',
                style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
          ),
        Pair(
          showImei2
              ? TextField(controller: imei2, textDirection: TextDirection.ltr, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'IMEI التاني (لو خطين)'))
              : TextField(controller: warranty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الضمان (يوم)')),
          CheckboxListTile(value: box, onChanged: (v) => set(() => box = v ?? false), title: const Text('بالعلبة والشاحن'),
              contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(controller: parts, decoration: const InputDecoration(labelText: 'قطع متغيّرة / عيوب', hintText: 'مثلاً: شاشة متغيرة')),
        ),
        if (showImei2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(controller: warranty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الضمان (يوم) — فاضي = من غير ضمان')),
          ),
        if (prices) ...[
          if (showCost)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(controller: cost, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الشراء للجهاز (ج.م)')),
            ),
          Pair(
            TextField(controller: retail, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر القطاعي (ج.م)')),
            TextField(controller: wholesale, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الجملة للتجار (ج.م)')),
          ),
        ],
      ];
}

String fmtPlain(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Pick an existing supplier (or none).
class SupplierPick extends ConsumerWidget {
  const SupplierPick({super.key, required this.value, required this.onChanged});
  final Party? value;
  final ValueChanged<Party?> onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sups = (ref.watch(partiesProvider).valueOrNull ?? []).where((p) => p.isSupplier && p.kind != 'repair').toList();
    return DropdownButtonFormField<String>(
      value: value?.id ?? '',
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'المورد'),
      items: [
        const DropdownMenuItem(value: '', child: Text('— من غير مورد —')),
        for (final s in sups) DropdownMenuItem(value: s.id, child: Text(s.name)),
      ],
      onChanged: (id) => onChanged(sups.cast<Party?>().firstWhere((s) => s!.id == id, orElse: () => null)),
    );
  }
}

// ---------------------------------------------------------------- receive phones
class ReceiveUnitsScreen extends ConsumerStatefulWidget {
  const ReceiveUnitsScreen({super.key, this.firstImei});
  final String? firstImei;
  @override
  ConsumerState<ReceiveUnitsScreen> createState() => _ReceiveUnitsScreenState();
}

class _ReceiveUnitsScreenState extends ConsumerState<ReceiveUnitsScreen> {
  final f = DevForm();
  final imeis = <String>[];
  final _typed = TextEditingController(), _paid = TextEditingController();
  final _imeiFocus = FocusNode();
  Party? sup;
  String account = accounts.first;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.firstImei != null) imeis.add(widget.firstImei!);
  }

  void _add(String? code) {
    final c = (code ?? '').trim();
    if (c.isEmpty) return;
    if (imeis.contains(c)) return toast(context, 'الرقم ده متضاف بالفعل', error: true);
    setState(() => imeis.add(c));
    _typed.clear();
    _imeiFocus.requestFocus();
  }

  @override
  void dispose() {
    _typed.dispose();
    _paid.dispose();
    _imeiFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final me = ref.read(meProvider)!;
    if (f.model.text.trim().isEmpty) return toast(context, 'اكتب الموديل', error: true);
    final pending = digits(_typed.text);
    if (pending.isNotEmpty && !imeis.contains(pending)) {
      setState(() => imeis.add(pending));
      _typed.clear();
    }
    if (imeis.isEmpty) return toast(context, 'امسح IMEI جهاز واحد على الأقل', error: true);
    final cost = toNum(f.cost.text);
    if (cost <= 0) return toast(context, 'اكتب سعر الشراء', error: true);
    setState(() => busy = true);
    final dup = await ref.read(repoProvider).existingImeis(imeis);
    if (!mounted) return;
    if (dup.isNotEmpty) {
      setState(() => busy = false);
      return toast(context, 'متسجل قبل كده: ${dup.join('، ')}', error: true);
    }
    final total = cost * imeis.length;
    final paid = _paid.text.trim().isEmpty ? total : toNum(_paid.text).clamp(0, total).toDouble();
    if (f.lock != 'مفتوح' && !await confirm(context, 'الأجهزة ${f.lock}. تستلمها برضه؟')) {
      setState(() => busy = false);
      return;
    }
    await ref.read(repoProvider).receiveUnits(template: f.toUnit(), imeis: imeis, supplier: sup, paid: paid, account: account, by: me);
    if (!mounted) return;
    toast(context, 'اتضاف ${fmt(imeis.length)} جهاز للمخزن');
    if (await confirm(context, 'تطبع ملصقات باركود للأجهزة دي (${fmt(imeis.length)})؟', yes: 'اطبع')) {
      final t = f.toUnit();
      if (!mounted) return;
      await printLabelsUi(context, ref, [
        for (final i in imeis) LabelData(title: t.title, sub: t.specs, code: i, price: t.retail),
      ]);
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cost = toNum(f.cost.text), total = cost * imeis.length;
    return Scaffold(
      appBar: AppBar(title: const Text('استلام أجهزة بالـ IMEI')),
      body: PageBody(max: 720, children: [
        Text('املا مواصفات الموديل مرة واحدة، وبعدين امسح IMEI كل جهاز. كل جهاز بيتسجل لوحده.',
            style: TextStyle(color: Theme.of(context).hintColor)),
        const Gap(14),
        ...f.fields(setState, showImei2: false),
        const SectionTitle('الأجهزة'),
        Row(children: [
          Expanded(child: TextField(controller: _typed, focusNode: _imeiFocus, textDirection: TextDirection.ltr,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'IMEI', hintText: 'امسح أو اكتب وادوس Enter أو +'),
              onSubmitted: (v) => _add(digits(v)))),
          const SizedBox(width: 8),
          IconButton.filledTonal(tooltip: 'ضيف الرقم', icon: const Icon(Icons.add), onPressed: () => _add(digits(_typed.text))),
          const SizedBox(width: 4),
          IconButton.filled(icon: const Icon(Icons.qr_code_scanner), onPressed: () async => _add(await scanCode(context))),
        ]),
        const Gap(8),
        Wrap(children: [
          for (final c in imeis)
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 6),
              child: InputChip(label: Text(c, textDirection: TextDirection.ltr), onDeleted: () => setState(() => imeis.remove(c)),
                  backgroundColor: c.length == 15 ? null : AppColors.dangerSoft),
            ),
        ]),
        if (imeis.any((c) => c.length != 15))
          const Text('فيه رقم مش ١٥ رقم — اتأكد إنه IMEI مش رقم تاني من على العلبة.', style: TextStyle(color: AppColors.danger)),
        const SectionTitle('الحساب'),
        SupplierPick(value: sup, onChanged: (p) => setState(() => sup = p)),
        const Gap(),
        Pair(
          TextField(controller: _paid, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'اتدفع دلوقتي', hintText: 'فاضي = اتدفع الكل')),
          Pick(label: 'اتدفع من', value: account, items: accounts, onChanged: (v) => setState(() => account = v)),
        ),
        Text('${fmt(imeis.length)} جهاز × ${fmt(cost)} = ${money(total)}'
            '${sup != null && _paid.text.trim().isNotEmpty && toNum(_paid.text) < total ? ' · الباقي ${money(total - toNum(_paid.text))} على حساب ${sup!.name}' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        const Gap(16),
        FilledButton(onPressed: busy ? null : _save, child: const Text('ضيف الأجهزة للمخزن')),
      ]),
    );
  }
}

// ---------------------------------------------------------------- edit one phone
class EditUnitScreen extends ConsumerStatefulWidget {
  const EditUnitScreen({super.key, required this.unit});
  final Unit unit;
  @override
  ConsumerState<EditUnitScreen> createState() => _EditUnitScreenState();
}

class _EditUnitScreenState extends ConsumerState<EditUnitScreen> {
  late final f = DevForm(widget.unit);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('تعديل ${widget.unit.title}')),
        body: PageBody(max: 720, children: [
          Text('IMEI ${widget.unit.imei}', textDirection: TextDirection.ltr, textAlign: TextAlign.end),
          const Gap(),
          ...f.fields(setState),
          FilledButton(
            onPressed: () {
              ref.read(repoProvider).saveUnit(f.toUnit(id: widget.unit.id, imei: widget.unit.imei));
              toast(context, 'اتحفظ');
              Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ]),
      );
}
