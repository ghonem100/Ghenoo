import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/printer.dart';
import '../core/labels.dart';
import 'labels_ui.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'buy_screen.dart';
import 'invoices_screen.dart';
import 'money_screen.dart';
import 'unit_form.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider)!;
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    Widget tile(IconData i, String t, String s, VoidCallback on) =>
        Card(child: ListTile(leading: Icon(i), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(s), onTap: on));
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: PageBody(max: 700, children: [
        tile(Icons.receipt_long, 'الفواتير', 'بيع وشراء من موردين وشراء من عملاء', () => push(const InvoicesScreen())),
        const Gap(8),
        tile(Icons.shopping_bag_outlined, 'شراء تلفون من عميل', 'بالـ IMEI وبيانات البايع', () => push(const BuyScreen())),
        if (me.role.manageStock) ...[
          const Gap(8),
          tile(Icons.add_box_outlined, 'استلام أجهزة من مورد', 'موديل واحد وكذا IMEI', () => push(const ReceiveUnitsScreen())),
        ],
        if (me.role.accounts) ...[
          const Gap(8),
          tile(Icons.account_balance_wallet_outlined, 'الخزن والمصروفات', 'الكاش والمحافظ والتحويلات', () => push(const MoneyScreen())),
        ],
        const Gap(8),
        tile(Icons.print_outlined, 'الطابعة', 'طابعة الإيصالات ومقاس الورق على الجهاز ده', () => push(const PrinterScreen())),
        if (me.role.manageStaff) ...[
          const Gap(8),
          tile(Icons.badge_outlined, 'الموظفين والصلاحيات', 'إضافة موظف ورقمه السري', () => push(const StaffScreen())),
          const Gap(8),
          tile(Icons.storefront_outlined, 'بيانات المحل', 'الاسم والتليفون ورقم واتساب التقرير', () => push(const ShopScreen())),
        ],
        const Gap(20),
        OutlinedButton.icon(icon: const Icon(Icons.switch_account), label: Text('خروج (${me.name})'),
            onPressed: () => ref.read(sessionProvider.notifier).signOut()),
        const Gap(8),
        TextButton(
          onPressed: () async {
            if (await confirm(context, 'تخرج من حساب المحل على الجهاز ده؟ هتحتاج الإيميل والباسورد تاني.')) {
              await ref.read(sessionProvider.notifier).signOut();
              await FirebaseAuth.instance.signOut();
            }
          },
          child: const Text('خروج من حساب المحل على الجهاز ده'),
        ),
      ]),
    );
  }
}

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(staffListProvider).valueOrNull ?? const <Staff>[];
    final me = ref.watch(meProvider)!;
    return Scaffold(
      appBar: AppBar(title: const Text('الموظفين')),
      floatingActionButton: FloatingActionButton.extended(icon: const Icon(Icons.person_add), label: const Text('موظف جديد'),
          onPressed: () => _staffDialog(context, ref, null)),
      body: PageBody(max: 700, children: [
        const Text('البايع: بيبيع ويشتري ويشوف المخزن من غير أسعار الشراء والمكسب.\n'
            'المدير: كمان بيستلم أجهزة ويعدّل الأسعار ويشوف المكسب والخزن والموردين.\n'
            'صاحب المحل: كل حاجة، وإدارة الموظفين.'),
        const Gap(),
        for (final s in list)
          Card(child: ListTile(
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${roleNames[s.role]}${s.active ? '' : ' · موقوف'}'),
            trailing: s.id == me.id ? const Pill('إنت') : null,
            onTap: () => _staffDialog(context, ref, s),
          )),
      ]),
    );
  }

  Future<void> _staffDialog(BuildContext context, WidgetRef ref, Staff? s) async {
    final name = TextEditingController(text: s?.name), pin = TextEditingController();
    var role = s?.role ?? Role.seller;
    var active = s?.active ?? true;
    final self = s?.id == ref.read(meProvider)?.id;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
          title: Text(s == null ? 'موظف جديد' : 'تعديل ${s.name}'),
          content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
            const Gap(),
            TextField(controller: pin, keyboardType: TextInputType.number, obscureText: true,
                decoration: InputDecoration(labelText: s == null ? 'الرقم السري (٤ أرقام أو أكتر)' : 'رقم سري جديد (فاضي = زي ما هو)')),
            const Gap(),
            if (!self) ...[
              SegmentedButton<Role>(
                segments: [for (final r in Role.values) ButtonSegment(value: r, label: Text(roleNames[r]!))],
                selected: {role},
                onSelectionChanged: (x) => set(() => role = x.first),
              ),
              if (s != null) SwitchListTile(value: active, onChanged: (v) => set(() => active = v), title: const Text('شغال')),
            ],
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        )));
    if (ok != true || name.text.trim().isEmpty) return;
    if ((s == null || pin.text.isNotEmpty) && !RegExp(r'^\d{4,8}$').hasMatch(pin.text.trim())) {
      if (context.mounted) toast(context, 'الرقم السري من ٤ لـ ٨ أرقام', error: true);
      return;
    }
    ref.read(repoProvider).saveStaff(id: s?.id, name: name.text, role: self ? s!.role : role, pin: pin.text.trim(), active: self || active);
    if (context.mounted) toast(context, 'اتحفظ');
  }
}

class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});
  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  late final Shop s0 = ref.read(shopProvider).valueOrNull ?? Shop();
  late final name = TextEditingController(text: s0.name), phone = TextEditingController(text: s0.phone),
      addr = TextEditingController(text: s0.addr), wa = TextEditingController(text: s0.wa), terms = TextEditingController(text: s0.terms);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('بيانات المحل')),
        body: PageBody(max: 600, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المحل')),
          const Gap(),
          TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'تليفون المحل')),
          const Gap(),
          TextField(controller: addr, decoration: const InputDecoration(labelText: 'العنوان')),
          const Gap(),
          TextField(controller: wa, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'واتساب صاحب المحل (يوصله تقرير اليوم)')),
          const Gap(),
          TextField(controller: terms, maxLines: 3, decoration: const InputDecoration(labelText: 'الشروط اللي تتكتب في الفاتورة')),
          const Gap(16),
          FilledButton(
            onPressed: () {
              ref.read(repoProvider).saveShop(Shop(name: name.text.trim(), phone: phone.text.trim(), addr: addr.text.trim(),
                  wa: wa.text.trim(), terms: terms.text.trim()));
              toast(context, 'اتحفظ');
              Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ]),
      );
}

/// Which printer gets the receipts on this device, and the roll width.
class PrinterScreen extends ConsumerStatefulWidget {
  const PrinterScreen({super.key});
  @override
  ConsumerState<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends ConsumerState<PrinterScreen> {
  int mm = 80;
  String? url;
  bool canChoose = false;
  List<({String name, String url})> list = [];
  (int, int) labelSize = (50, 25);
  String? labelUrl;
  bool labelPrice = true, labelShop = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await ReceiptPrinter.paperMm(), u = await ReceiptPrinter.printerUrl(), c = await ReceiptPrinter.canChoosePrinter();
    final ps = c ? await ReceiptPrinter.printers() : const [];
    final ls = await LabelPrinter.size(), lu = await LabelPrinter.printerUrl();
    final lp = await LabelPrinter.showPrice(), lsh = await LabelPrinter.showShop();
    if (!mounted) return;
    setState(() {
      mm = m; url = u; canChoose = c;
      labelSize = ls; labelUrl = lu; labelPrice = lp; labelShop = lsh;
      list = [for (final p in ps) (name: p.name, url: p.url)];
    });
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(shopProvider).valueOrNull ?? Shop();
    return Scaffold(
      appBar: AppBar(title: const Text('الطابعة')),
      body: PageBody(max: 600, children: [
        const Text('مقاس ورق الإيصال', style: TextStyle(fontWeight: FontWeight.w800)),
        const Gap(8),
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 80, label: Text('٨٠ مم')), ButtonSegment(value: 58, label: Text('٥٨ مم'))],
          selected: {mm},
          onSelectionChanged: (s) { setState(() => mm = s.first); ReceiptPrinter.setPaperMm(s.first); },
        ),
        const Gap(18),
        if (canChoose) ...[
          const Text('طابعة الإيصالات', style: TextStyle(fontWeight: FontWeight.w800)),
          const Text('لو اخترت طابعة، الإيصال بيطبع عليها على طول من غير ما يسألك.'),
          const Gap(8),
          DropdownButtonFormField<String>(
            value: list.any((p) => p.url == url) ? url : '',
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('— اسألني كل مرة —')),
              for (final p in list) DropdownMenuItem(value: p.url, child: Text(p.name)),
            ],
            onChanged: (v) { setState(() => url = (v ?? '').isEmpty ? null : v); ReceiptPrinter.setPrinterUrl(url); },
          ),
        ] else
          const Text('على الموبايل الإيصال بيفتح شاشة الطباعة بتاعة الموبايل، ومنها تختار طابعة بلوتوث أو تحفظه PDF وتبعته.'),
        const Gap(18),
        FilledButton.icon(
          icon: const Icon(Icons.receipt_long),
          label: const Text('اطبع إيصال تجربة'),
          onPressed: () => ReceiptPrinter.printInvoice(shop, Invoice(
            id: 'test', no: 'F-تجربة', kind: 'sale', partyName: 'عميل تجربة', staffName: ref.read(meProvider)?.name ?? '',
            lines: [Line(type: 'unit', name: 'iPhone 13 128GB أزرق', imei: '356789012345671', price: 23000, warrantyDays: 30),
                    Line(type: 'item', name: 'جراب سيليكون', qty: 2, price: 150)],
            total: 23300, paid: 23300,
          )),
        ),
        const Gap(8),
        const Text('لو الإيصال طالع صغير أو مقطوع من الجنب: غيّر المقاس فوق، واتأكد إن مقاس الورق في إعدادات الطابعة على الويندوز هو نفسه.',
            style: TextStyle(fontSize: 12.5)),
        const Divider(height: 40),
        const Text('ملصقات الباركود', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const Text('مقاس الملصق (العرض × الطول بالمللي) — بص على بكرة الملصقات.'),
        const Gap(8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final z in LabelPrinter.sizes)
            ChoiceChip(
              label: Text('${z.$1} × ${z.$2}', textDirection: TextDirection.ltr),
              selected: labelSize == z,
              onSelected: (_) { setState(() => labelSize = z); LabelPrinter.setSize(z.$1, z.$2); },
            ),
        ]),
        const Gap(12),
        if (canChoose) ...[
          const Text('طابعة الملصقات', style: TextStyle(fontWeight: FontWeight.w800)),
          const Gap(8),
          DropdownButtonFormField<String>(
            value: list.any((p) => p.url == labelUrl) ? labelUrl : '',
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('— اسألني كل مرة —')),
              for (final p in list) DropdownMenuItem(value: p.url, child: Text(p.name)),
            ],
            onChanged: (v) { setState(() => labelUrl = (v ?? '').isEmpty ? null : v); LabelPrinter.setPrinterUrl(labelUrl); },
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اطبع السعر على الملصق'),
          value: labelPrice,
          onChanged: (v) { setState(() => labelPrice = v); LabelPrinter.setShowPrice(v); },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اطبع اسم المحل'),
          value: labelShop,
          onChanged: (v) { setState(() => labelShop = v); LabelPrinter.setShowShop(v); },
        ),
        const Gap(8),
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_2),
          label: const Text('اطبع ملصق تجربة'),
          onPressed: () => printLabelsUi(context, ref, const [
            LabelData(title: 'iPhone 13 128GB', sub: 'أزرق · بطارية 88%', code: '356789012345671', price: 23000),
          ]),
        ),
        const Gap(8),
        const Text('لو الملصق طالع مقلوب أو على ملصقين: من الويندوز افتح Printers & scanners ← طابعة الملصقات ← Printing preferences، '
            'وخلّي مقاس الورق نفس المقاس اللي اخترته هنا.',
            style: TextStyle(fontSize: 12.5)),
      ]),
    );
  }
}
