import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'unit_form.dart';

/// A used phone bought over the counter: who sold it, what it is, what we paid.
class BuyScreen extends ConsumerStatefulWidget {
  const BuyScreen({super.key, this.imei});
  final String? imei;
  @override
  ConsumerState<BuyScreen> createState() => _BuyScreenState();
}

class _BuyScreenState extends ConsumerState<BuyScreen> {
  final f = DevForm()..cond = 'مستعمل';
  late final _imei = TextEditingController(text: widget.imei);
  final _seller = TextEditingController(), _phone = TextEditingController(), _nid = TextEditingController();
  final _price = TextEditingController();
  String account = accounts.first;
  bool busy = false;

  Future<void> _save() async {
    final me = ref.read(meProvider)!;
    final imei = _imei.text.trim(), price = toNum(_price.text);
    if (f.model.text.trim().isEmpty) return toast(context, 'اكتب الموديل', error: true);
    if (imei.isEmpty) return toast(context, 'امسح أو اكتب الـ IMEI', error: true);
    if (_seller.text.trim().isEmpty) return toast(context, 'اكتب اسم اللي بايع الجهاز', error: true);
    if (price <= 0) return toast(context, 'اكتب المبلغ اللي هتدفعه', error: true);
    setState(() => busy = true);
    final dup = await ref.read(repoProvider).unitByImei(imei);
    if (!mounted) return;
    if (dup != null && dup.inStock) {
      setState(() => busy = false);
      return toast(context, 'الـ IMEI ده موجود في المخزن بالفعل (${dup.title})', error: true);
    }
    final warn = [
      if (f.lock != 'مفتوح') 'الجهاز ${f.lock} — ممكن مايتباعش أو يطلع مسروق.',
      if (f.tax == 'مش مسجّل') 'الجهاز مش مسجّل جمارك.',
      if (_nid.text.trim().isEmpty) 'مفيش رقم بطاقة للبايع — لو طلع الجهاز مسروق مش هتعرف توصله.',
      if (dup != null) 'الجهاز ده اتباع من المحل قبل كده (${dup.saleNo}) — اتأكد إنه نفس العميل.',
    ];
    if (warn.isNotEmpty && !await confirm(context, '${warn.join('\n')}\n\nتشتريه برضه؟')) {
      setState(() => busy = false);
      return;
    }
    await ref.read(repoProvider).buyFromCustomer(
      unit: f.toUnit(imei: imei, costOverride: price), sellerName: _seller.text.trim(), sellerPhone: _phone.text.trim(),
      sellerNid: _nid.text.trim(), price: price, account: account, by: me,
    );
    if (!mounted) return;
    toast(context, 'اتشرى بـ ${money(price)} ودخل المخزن');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('شراء تلفون من عميل')),
        body: PageBody(max: 720, children: [
          Row(children: [
            Expanded(child: TextField(controller: _imei, textDirection: TextDirection.ltr, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'IMEI'))),
            const SizedBox(width: 8),
            IconButton.filled(icon: const Icon(Icons.qr_code_scanner), onPressed: () async {
              final v = await scanCode(context);
              if (v != null) setState(() => _imei.text = v);
            }),
          ]),
          const Gap(),
          ...f.fields(setState, showCost: false),
          const SectionTitle('البايع'),
          Pair(
            TextField(controller: _seller, decoration: const InputDecoration(labelText: 'اسمه')),
            TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'موبايله')),
          ),
          TextField(controller: _nid, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الرقم القومي (من البطاقة)', helperText: 'بيحميك لو الجهاز طلع مسروق')),
          const SectionTitle('الدفع'),
          Pair(
            TextField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'اللي هتدفعه (ج.م)')),
            Pick(label: 'من', value: account, items: accounts, onChanged: (v) => setState(() => account = v)),
          ),
          const Gap(8),
          FilledButton(onPressed: busy ? null : _save, child: const Text('اشتريه وضيفه للمخزن')),
        ]),
      );
}
