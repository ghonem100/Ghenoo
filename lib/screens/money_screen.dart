import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';

/// The tills: what's in each one now, and every pound in and out.
class MoneyScreen extends ConsumerStatefulWidget {
  const MoneyScreen({super.key, this.openExpense = false});
  final bool openExpense;
  @override
  ConsumerState<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends ConsumerState<MoneyScreen> {
  Period period = Period.today;

  @override
  void initState() {
    super.initState();
    if (widget.openExpense) WidgetsBinding.instance.addPostFrameCallback((_) => _entry('out'));
  }

  Future<void> _entry(String kind) async {
    final amt = TextEditingController(), note = TextEditingController();
    var account = accounts.first, to = accounts[1], cat = expenseCats.first;
    final title = {'out': 'مصروف', 'in': 'إيداع في الخزنة', 'move': 'تحويل بين الخزن'}[kind]!;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (kind == 'out') ...[Pick(label: 'البند', value: cat, items: expenseCats, onChanged: (v) => set(() => cat = v)), const Gap()],
            TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ (ج.م)')),
            const Gap(),
            Pick(label: kind == 'move' ? 'من' : kind == 'out' ? 'خارج من' : 'داخل في', value: account, items: accounts, onChanged: (v) => set(() => account = v)),
            if (kind == 'move') ...[const Gap(), Pick(label: 'إلى', value: to, items: accounts, onChanged: (v) => set(() => to = v))],
            if (kind != 'move') ...[const Gap(), TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة'))],
            if (kind == 'move') const Padding(padding: EdgeInsets.only(top: 10),
                child: Text('التحويل مش مصروف — الفلوس بتنقل مكانها بس، والمكسب مش بيتأثر.', style: TextStyle(color: AppColors.muted))),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('سجّل')),
          ],
        )));
    final a = toNum(amt.text);
    if (ok != true || a <= 0 || !mounted) return;
    final repo = ref.read(repoProvider), me = ref.read(meProvider)!;
    if (kind == 'out') await repo.expense(cat: cat, amount: a, account: account, note: note.text.trim(), by: me);
    if (kind == 'in') await repo.deposit(amount: a, account: account, note: note.text.trim(), by: me);
    if (kind == 'move') {
      if (account == to) return toast(context, 'اختار خزنتين مختلفين', error: true);
      await repo.transfer(from: account, to: to, amount: a, by: me);
    }
    if (mounted) toast(context, 'اتسجل');
  }

  @override
  Widget build(BuildContext context) {
    final tills = ref.watch(accountsProvider).valueOrNull ?? const <String, double>{};
    final total = tills.values.fold<double>(0, (t, v) => t + v);
    final entries = ref.watch(moneyProvider(periodRange(period)));
    return Scaffold(
      appBar: AppBar(title: const Text('الخزن والمصروفات')),
      body: PageBody(max: 900, children: [
        TileGrid(children: [
          for (final a in accounts)
            StatTile(value: fmt(tills[a] ?? 0), label: a, color: (tills[a] ?? 0) < 0 ? AppColors.danger : AppColors.gold),
          StatTile(value: fmt(total), label: 'إجمالي فلوسك في كل الخزن', icon: Icons.account_balance_wallet_outlined),
        ]),
        const Gap(),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: () => _entry('out'), icon: const Icon(Icons.remove_circle_outline), label: const Text('مصروف')),
          FilledButton.tonalIcon(onPressed: () => _entry('in'), icon: const Icon(Icons.add_circle_outline), label: const Text('إيداع / رصيد بداية')),
          FilledButton.tonalIcon(onPressed: () => _entry('move'), icon: const Icon(Icons.swap_horiz), label: const Text('تحويل')),
        ]),
        SectionTitle('الحركة', trailing: DropdownButton<Period>(
          value: period, underline: const SizedBox(),
          items: [for (final p in Period.values) DropdownMenuItem(value: p, child: Text(periodNames[p]!))],
          onChanged: (p) => setState(() => period = p ?? Period.today),
        )),
        entries.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyNote('$e'),
          data: (list) {
            if (list.isEmpty) return const EmptyNote('مفيش حركة فلوس في الفترة دي.');
            final inn = list.where((e) => e.amount > 0).fold<double>(0, (t, e) => t + e.amount);
            final out = list.where((e) => e.amount < 0).fold<double>(0, (t, e) => t - e.amount);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('داخل ${money(inn)} · خارج ${money(out)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const Gap(8),
              Card(child: Column(children: [
                for (final e in list)
                  ListTile(
                    dense: true,
                    title: Text('${e.cat}${e.note.isEmpty ? '' : ' — ${e.note}'}'),
                    subtitle: Text('${fmtTime(e.createdAt)} · ${e.account}${e.staffName.isEmpty ? '' : ' · ${e.staffName}'}'),
                    trailing: Text('${e.amount > 0 ? '+' : '−'}${fmt(e.amount.abs())}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: e.amount > 0 ? AppColors.good : AppColors.danger)),
                  ),
              ])),
            ]);
          },
        ),
      ]),
    );
  }
}
