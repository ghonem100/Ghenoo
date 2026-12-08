import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/report.dart';
import '../core/theme.dart';
import '../data/cart.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';
import 'buy_screen.dart';
import 'money_screen.dart';
import 'stock_screen.dart';
import 'unit_form.dart';
import 'unit_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider)!;
    final shop = ref.watch(shopProvider).valueOrNull ?? Shop();
    final d = ref.watch(todayProvider).valueOrNull ?? DayStats({});
    final shelf = ref.watch(stockUnitsProvider).valueOrNull ?? const <Unit>[];
    final items = ref.watch(itemsProvider).valueOrNull ?? const <Item>[];
    final parties = ref.watch(partiesProvider).valueOrNull ?? const <Party>[];
    final tills = ref.watch(accountsProvider).valueOrNull ?? const <String, double>{};
    final money_ = me.role.seeCost;

    final iShelf = shelf.where((u) => u.isApple).length;
    final shelfVal = shelf.fold<double>(0, (t, u) => t + u.cost);
    final old = shelf.where((u) => u.daysInStock >= 30).toList();
    final reserved = shelf.where((u) => u.status == 'reserved').length;
    final low = items.where((i) => i.low).length;
    final owed = parties.where((p) => !p.isSupplier && p.balance > 0).fold<double>(0, (t, p) => t + p.balance);
    final due = parties.where((p) => p.isSupplier && p.balance > 0).fold<double>(0, (t, p) => t + p.balance);
    final cash = tills.values.fold<double>(0, (t, v) => t + v);

    void go(int tab) => ref.read(navProvider.notifier).state = tab;
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(shop.title, style: const TextStyle(fontWeight: FontWeight.w900)),
          Text('${me.name} · ${roleNames[me.role]}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        ]),
        actions: [
          IconButton(
            tooltip: 'امسح IMEI',
            icon: const Icon(Icons.qr_code_scanner, size: 28),
            onPressed: () async => handleScan(context, ref, await scanCode(context)),
          ),
        ],
      ),
      body: PageBody(max: 1100, children: [
        // ---- the things done twenty times a day, one tap each
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('امسح جهاز'),
            onPressed: () async => handleScan(context, ref, await scanCode(context)),
          ),
          FilledButton.tonalIcon(icon: const Icon(Icons.point_of_sale), label: const Text('بيعة جديدة'), onPressed: () => go(2)),
          FilledButton.tonalIcon(icon: const Icon(Icons.shopping_bag_outlined), label: const Text('شراء من عميل'),
              onPressed: () => push(const BuyScreen())),
          if (me.role.manageStock)
            FilledButton.tonalIcon(icon: const Icon(Icons.add_box_outlined), label: const Text('استلام أجهزة'),
                onPressed: () => push(const ReceiveUnitsScreen())),
          FilledButton.tonalIcon(icon: const Icon(Icons.payments_outlined), label: const Text('تحصيل'), onPressed: () => go(3)),
          if (me.role.accounts)
            FilledButton.tonalIcon(icon: const Icon(Icons.receipt_long_outlined), label: const Text('مصروف'),
                onPressed: () => push(const MoneyScreen(openExpense: true))),
        ]),

        SectionTitle('النهارده', trailing: TextButton.icon(
          icon: const Icon(Icons.send, size: 18),
          label: const Text('ابعت التقرير واتساب'),
          onPressed: () => sendWhatsApp(
            dailyReport(shop: shop, d: d, shelf: shelf, items: items, parties: parties, tills: tills),
            phone: shop.wa,
          ),
        )),
        TileGrid(children: [
          StatTile(value: fmt(d.sales), label: 'ج.م مبيعات · ${fmt(d.invoices)} فاتورة', color: AppColors.gold, icon: Icons.trending_up),
          if (money_) StatTile(value: fmt(d.profit), label: 'ج.م المكسب', color: d.profit < 0 ? AppColors.danger : AppColors.good),
          StatTile(value: fmt(d.phones), label: 'تلفون اتباع · آيفون ${fmt(d.iphone)} · أندرويد ${fmt(d.android)}', icon: Icons.smartphone),
          if (d.items > 0) StatTile(value: fmt(d.items), label: 'قطعة إكسسوار اتباعت'),
          if (d.bought > 0) StatTile(value: fmt(d.bought), label: 'تلفون اتشرى${money_ ? ' بـ ${money(d.boughtCost)}' : ''}'),
          if (d.creditGiven > 0) StatTile(value: fmt(d.creditGiven), label: 'ج.م آجل اتدّى للعملاء', color: AppColors.danger),
          if (d.collected > 0) StatTile(value: fmt(d.collected), label: 'ج.م اتحصّل من العملاء', color: AppColors.good),
          if (me.role.accounts && d.expenses > 0) StatTile(value: fmt(d.expenses), label: 'ج.م مصروفات'),
        ]),

        const SectionTitle('المحل دلوقتي'),
        TileGrid(children: [
          StatTile(
            value: fmt(shelf.length),
            label: 'تلفون في المخزن · آيفون ${fmt(iShelf)} · أندرويد ${fmt(shelf.length - iShelf)}${money_ ? ' · بـ ${money(shelfVal)}' : ''}',
            color: AppColors.gold, icon: Icons.inventory_2_outlined,
            onTap: () => go(1),
          ),
          if (old.isNotEmpty)
            StatTile(value: fmt(old.length), label: 'تلفون قاعد أكتر من ٣٠ يوم — راجع سعره', color: AppColors.danger,
                onTap: () => push(const StockScreen(onlyOld: true))),
          if (reserved > 0) StatTile(value: fmt(reserved), label: 'تلفون محجوز بعربون', onTap: () => go(1)),
          if (low > 0) StatTile(value: fmt(low), label: 'صنف إكسسوار ناقص', color: AppColors.danger, onTap: () => go(1)),
          if (owed > 0) StatTile(value: fmt(owed), label: 'ج.م فلوس عند العملاء والتجار', color: AppColors.danger, onTap: () => go(3)),
          if (me.role.accounts && due > 0) StatTile(value: fmt(due), label: 'ج.م مستحق للموردين', onTap: () => go(3)),
          if (me.role.accounts)
            StatTile(value: fmt(cash), label: 'ج.م في الخزن · كاش ${fmt(tills['كاش'] ?? 0)}', color: AppColors.gold,
                icon: Icons.account_balance_wallet_outlined, onTap: () => push(const MoneyScreen())),
        ]),

        if (me.role.seeCost && d.byStaff.isNotEmpty) ...[
          const SectionTitle('الموظفين النهارده'),
          Card(
            child: Column(children: [
              for (final e in d.byStaff.entries)
                ListTile(
                  title: Text('${(e.value as Map)['name'] ?? ''}'),
                  subtitle: Text('${fmt(((e.value as Map)['invoices'] as num?) ?? 0)} فاتورة · ${fmt(((e.value as Map)['phones'] as num?) ?? 0)} تلفون'),
                  trailing: Text(money(((e.value as Map)['sales'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        ],

        if (old.isNotEmpty) ...[
          const SectionTitle('أقدم تلفونات في المخزن'),
          Card(
            child: Column(children: [
              for (final u in (old..sort((a, b) => b.daysInStock.compareTo(a.daysInStock))).take(5))
                ListTile(
                  title: Text(u.title),
                  subtitle: Text('من ${fmt(u.daysInStock)} يوم · ${u.imei}'),
                  trailing: Text(money(u.retail)),
                  onTap: () => showUnitSheet(context, ref, u),
                ),
            ]),
          ),
        ],
      ]),
    );
  }
}
