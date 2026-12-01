import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/cart.dart';
import '../data/providers.dart';
import 'dashboard_screen.dart';
import 'more_screen.dart';
import 'parties_screen.dart';
import 'sell_screen.dart';
import 'stock_screen.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  static const _tabs = [
    (icon: Icons.dashboard_outlined, on: Icons.dashboard, label: 'الرئيسية'),
    (icon: Icons.inventory_2_outlined, on: Icons.inventory_2, label: 'المخزن'),
    (icon: Icons.point_of_sale_outlined, on: Icons.point_of_sale, label: 'بيع'),
    (icon: Icons.people_alt_outlined, on: Icons.people_alt, label: 'العملاء'),
    (icon: Icons.menu, on: Icons.menu_open, label: 'المزيد'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = ref.watch(navProvider);
    final cartN = ref.watch(cartProvider).lines.length;
    final repo = ref.watch(repoProvider);
    final wide = MediaQuery.sizeOf(context).width >= 900;   // the shop computer

    final pages = const [DashboardScreen(), StockScreen(), SellScreen(), PartiesScreen(), MoreScreen()];
    final body = Column(children: [
      // a write the server refused is never silent
      ValueListenableBuilder<String?>(
        valueListenable: repo.lastError,
        builder: (_, err, __) => err == null
            ? const SizedBox.shrink()
            : MaterialBanner(
                backgroundColor: AppColors.dangerSoft,
                content: Text(err, style: const TextStyle(color: AppColors.danger)),
                actions: [TextButton(onPressed: () => repo.lastError.value = null, child: const Text('تمام'))],
              ),
      ),
      Expanded(child: IndexedStack(index: i, children: pages)),
    ]);

    Widget icon(int k, bool sel) {
      final t = _tabs[k];
      final ic = Icon(sel ? t.on : t.icon);
      return k == 2 && cartN > 0 ? Badge(label: Text('$cartN'), child: ic) : ic;
    }

    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: i,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (k) => ref.read(navProvider.notifier).state = k,
            destinations: [
              for (var k = 0; k < _tabs.length; k++)
                NavigationRailDestination(icon: icon(k, false), selectedIcon: icon(k, true), label: Text(_tabs[k].label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      body: SafeArea(bottom: false, child: body),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (k) => ref.read(navProvider.notifier).state = k,
        destinations: [
          for (var k = 0; k < _tabs.length; k++)
            NavigationDestination(icon: icon(k, false), selectedIcon: icon(k, true), label: _tabs[k].label),
        ],
      ),
    );
  }
}
