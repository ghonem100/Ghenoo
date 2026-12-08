import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';

/// Return some or all of a sale. A seller can undo their own sale the same day;
/// anything older, or someone else's sale, needs a manager.
Future<void> returnDialog(BuildContext context, WidgetRef ref, Invoice inv, {String? onlyRefId}) async {
  final me = ref.read(meProvider)!;
  final sameDay = DateUtils.isSameDay(inv.createdAt, DateTime.now());
  if (me.role == Role.seller && !(inv.staffId == me.id && sameDay)) {
    toast(context, 'المرتجع بعد يوم البيع أو لفاتورة بايع تاني بيعمله المدير', error: true);
    return;
  }
  final open = [for (var i = 0; i < inv.lines.length; i++) if (!inv.returned.contains(i)) i];
  if (open.isEmpty) {
    toast(context, 'الفاتورة دي اترجعت كلها قبل كده', error: true);
    return;
  }
  final sel = <int>{for (final i in open) if (onlyRefId == null || inv.lines[i].refId == onlyRefId) i};
  // a sale still owed comes off the debt first, instead of paying out money never received
  var toAccount = inv.partyId.isNotEmpty && inv.due > 0.5;
  var account = accounts.first;
  final reason = TextEditingController();

  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final value = sel.fold<double>(0, (t, i) => t + inv.lineValue(i));
      return AlertDialog(
        title: Text('مرتجع من فاتورة ${inv.no}'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final i in open)
              CheckboxListTile(
                value: sel.contains(i),
                onChanged: (v) => set(() => v == true ? sel.add(i) : sel.remove(i)),
                title: Text(inv.lines[i].name),
                subtitle: Text([
                  if (inv.lines[i].imei.isNotEmpty) inv.lines[i].imei,
                  if (inv.lines[i].qty > 1) '${fmt(inv.lines[i].qty)} قطعة',
                  money(inv.lineValue(i)),
                ].join(' · ')),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
            const Gap(8),
            if (inv.partyId.isNotEmpty)
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('رجّع فلوس')),
                  ButtonSegment(value: true, label: Text('يتخصم من حسابه')),
                ],
                selected: {toAccount},
                onSelectionChanged: (s) => set(() => toAccount = s.first),
              ),
            if (!toAccount) ...[
              const Gap(),
              Pick(label: 'الفلوس هتطلع من', value: account, items: accounts, onChanged: (v) => set(() => account = v)),
            ],
            const Gap(),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'السبب', hintText: 'مثلاً: عيب في الشاشة، العميل غيّر رأيه')),
            const Gap(14),
            Text(
              toAccount
                  ? 'هيتخصم ${money(value)} من حساب ${inv.partyName}'
                  : 'هيرجع للعميل ${money(value)} من $account',
              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger),
            ),
            const Text('الأجهزة هترجع المخزن والإكسسوارات هتتزود، وأرقام النهارده هتقل بقيمة المرتجع.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ])),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: sel.isEmpty ? null : () => Navigator.pop(c, true),
              child: Text(sel.length == open.length ? 'ارجع الفاتورة كلها' : 'سجّل المرتجع')),
        ],
      );
    }),
  );
  if (ok != true || sel.isEmpty) return;
  final v = await ref.read(repoProvider).returnLines(inv, sel.toList(), toAccount: toAccount, account: account,
      reason: reason.text.trim(), by: me);
  if (context.mounted) toast(context, 'اتسجل المرتجع — ${money(v)}');
}
