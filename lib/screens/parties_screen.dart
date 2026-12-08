import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';
import '../core/report.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';

/// Customers & traders on one tab, suppliers & workshops on the other — each with a statement.
class PartiesScreen extends ConsumerStatefulWidget {
  const PartiesScreen({super.key});
  @override
  ConsumerState<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends ConsumerState<PartiesScreen> {
  String q = '';
  bool onlyOwing = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider)!;
    final all = ref.watch(partiesProvider).valueOrNull ?? const <Party>[];
    final tabs = me.role.accounts ? 2 : 1;
    return DefaultTabController(
      length: tabs,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('العملاء والموردين'),
          bottom: TabBar(tabs: [const Tab(text: 'العملاء والتجار'), if (tabs == 2) const Tab(text: 'الموردين')]),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Row(children: [
              Expanded(child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'اسم أو موبايل'),
                onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              )),
              const SizedBox(width: 8),
              FilterChip(label: const Text('اللي عليهم فلوس'), selected: onlyOwing, onSelected: (v) => setState(() => onlyOwing = v)),
            ]),
          ),
          Expanded(child: TabBarView(children: [
            _list(all.where((p) => !p.isSupplier).toList(), supplier: false),
            if (tabs == 2) _list(all.where((p) => p.isSupplier).toList(), supplier: true),
          ])),
        ]),
        floatingActionButton: Builder(builder: (c) => FloatingActionButton.extended(
              icon: const Icon(Icons.person_add_alt),
              label: const Text('إضافة'),
              onPressed: () => partyDialog(context, ref, supplier: DefaultTabController.of(c).index == 1),
            )),
      ),
    );
  }

  Widget _list(List<Party> list, {required bool supplier}) {
    final rows = list.where((p) => (!onlyOwing || p.balance > 0.5) && (q.isEmpty || '${p.name} ${p.phone}'.toLowerCase().contains(q))).toList()
      ..sort((a, b) => b.balance.compareTo(a.balance));
    final total = list.where((p) => p.balance > 0).fold<double>(0, (t, p) => t + p.balance);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Row(children: [
          Expanded(child: Text('${fmt(list.length)} ${supplier ? 'مورد' : 'عميل'}', style: TextStyle(color: Theme.of(context).hintColor))),
          Text('${supplier ? 'مستحق ليهم' : 'عندهم'} ${money(total)}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger)),
        ]),
      ),
      Expanded(
        child: rows.isEmpty
            ? EmptyNote(supplier ? 'لسه مفيش موردين.' : 'لسه مفيش عملاء. العميل بيتسجل لوحده أول ما تكتب اسمه في بيعة.')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 96),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (c, i) {
                  final p = rows[i];
                  return ListTile(
                    leading: CircleAvatar(child: Icon(p.isTrader ? Icons.store : supplier ? Icons.local_shipping_outlined : Icons.person_outline)),
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${p.kindName}${p.phone.isEmpty ? '' : ' · ${p.phone}'}'),
                    trailing: Text(p.balance.abs() < 0.5 ? 'خالص' : money(p.balance),
                        style: TextStyle(fontWeight: FontWeight.w800, color: p.balance > 0.5 ? AppColors.danger : AppColors.good)),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyId: p.id))),
                  );
                },
              ),
      ),
    ]);
  }
}

Future<void> partyDialog(BuildContext context, WidgetRef ref, {required bool supplier, Party? p}) async {
  final name = TextEditingController(text: p?.name), phone = TextEditingController(text: p?.phone);
  final note = TextEditingController(text: p?.note), opening = TextEditingController();
  var kind = p?.kind.isNotEmpty == true ? p!.kind : (supplier ? 'goods' : 'retail');
  final kinds = supplier ? const {'goods': 'مورد بضاعة', 'repair': 'ورشة صيانة'} : const {'retail': 'عميل قطاعي', 'trader': 'تاجر (جملة)'};
  final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
        title: Text(p != null ? 'تعديل ${p.name}' : supplier ? 'مورد جديد' : 'عميل جديد'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<String>(
            segments: [for (final e in kinds.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {kind},
            onSelectionChanged: (s) => set(() => kind = s.first),
          ),
          const Gap(),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
          const Gap(),
          TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'الموبايل')),
          const Gap(),
          if (p == null) ...[
            TextField(controller: opening, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: supplier ? 'مستحق له قديم (مرحّل)' : 'رصيد قديم عليه (مرحّل)')),
            const Gap(),
          ],
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (عنوان، نوع التعامل…)')),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      )));
  if (ok != true || name.text.trim().isEmpty) return;
  await ref.read(repoProvider).saveParty(id: p?.id, type: supplier ? 'supplier' : 'customer', kind: kind, name: name.text,
      phone: phone.text, note: note.text, opening: toNum(opening.text), by: ref.read(meProvider)!);
  if (context.mounted) toast(context, 'اتحفظ');
}

/// Statement: every invoice, payment and collection in order, with what's owed now.
class PartyScreen extends ConsumerWidget {
  const PartyScreen({super.key, required this.partyId});
  final String partyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = (ref.watch(partiesProvider).valueOrNull ?? const <Party>[]).cast<Party?>()
        .firstWhere((x) => x!.id == partyId, orElse: () => null);
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final led = ref.watch(ledgerProvider(partyId));
    final shop = ref.watch(shopProvider).valueOrNull ?? Shop();
    return Scaffold(
      appBar: AppBar(
        title: Text(p.name),
        actions: [
          if (p.phone.isNotEmpty) IconButton(icon: const Icon(Icons.call), onPressed: () => launchUrl(Uri.parse('tel:${p.phone}'))),
          IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => partyDialog(context, ref, supplier: p.isSupplier, p: p)),
        ],
      ),
      body: PageBody(max: 800, children: [
        TileGrid(children: [
          StatTile(
            value: money(p.balance),
            label: p.isSupplier ? 'مستحق له دلوقتي' : 'عليه دلوقتي',
            color: p.balance > 0.5 ? AppColors.danger : AppColors.good,
          ),
          StatTile(value: p.kindName, label: p.phone.isEmpty ? 'من غير رقم' : p.phone),
        ]),
        const Gap(),
        Row(children: [
          Expanded(child: FilledButton.icon(
            icon: Icon(p.isSupplier ? Icons.outbox : Icons.move_to_inbox),
            label: Text(p.isSupplier ? 'دفع للمورد' : 'تحصيل'),
            onPressed: () => _collect(context, ref, p),
          )),
          if (!p.isSupplier && p.phone.isNotEmpty && p.balance > 0.5) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              icon: const Icon(Icons.send),
              label: const Text('فكّره على واتساب'),
              onPressed: () => sendWhatsApp('أهلاً ${p.name}، ده تذكير من ${shop.title} — الحساب اللي عليك ${money(p.balance)}. شكراً ليك 🌟', phone: p.phone),
            )),
          ],
        ]),
        const SectionTitle('كشف الحساب'),
        led.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyNote('$e'),
          data: (list) {
            if (list.isEmpty) return const EmptyNote('لسه مفيش حركات.');
            // running balance, newest first: start from today's balance and walk back
            final bals = <double>[];
            var run = p.balance;
            for (final e in list) {
              bals.add(run);
              run -= e.amount;
            }
            return Card(child: Column(children: [
              for (var i = 0; i < list.length; i++)
                ListTile(
                  dense: true,
                  title: Text(list[i].what, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${fmtTime(list[i].createdAt)}${list[i].staffName.isEmpty ? '' : ' · ${list[i].staffName}'}'),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${list[i].amount > 0 ? '+' : '−'}${fmt(list[i].amount.abs())}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: list[i].amount > 0 ? AppColors.danger : AppColors.good)),
                    Text('الرصيد ${fmt(bals[i])}', style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ]),
                ),
            ]));
          },
        ),
      ]),
    );
  }
}

Future<void> _collect(BuildContext context, WidgetRef ref, Party p) async {
  final amt = TextEditingController(text: p.balance > 0 ? p.balance.toStringAsFixed(0) : ''), note = TextEditingController();
  var account = accounts.first;
  final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
        title: Text(p.isSupplier ? 'دفع لـ ${p.name}' : 'تحصيل من ${p.name}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ (ج.م)')),
          const Gap(),
          Pick(label: 'الطريقة', value: account, items: accounts, onChanged: (v) => set(() => account = v)),
          const Gap(),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('سجّل')),
        ],
      )));
  final a = toNum(amt.text);
  if (ok != true || a <= 0) return;
  await ref.read(repoProvider).collect(p, a, account, ref.read(meProvider)!, note: note.text.trim());
  if (context.mounted) toast(context, p.isSupplier ? 'اتدفع ${money(a)}' : 'اتحصّل ${money(a)}');
}
