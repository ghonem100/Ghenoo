import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';

/// The sale being built. It lives outside the sell screen, so scanning a phone from the
/// home screen or the stock list drops it straight into the cart.
class Cart {
  const Cart({this.lines = const [], this.tier = 'retail', this.deposits = const {}});
  final List<Line> lines;
  final String tier;
  /// deposits already paid on reserved phones: unitId -> amount
  final Map<String, double> deposits;
  double get subtotal => lines.fold(0, (t, l) => t + l.total);
  bool get isEmpty => lines.isEmpty;
  Cart copy({List<Line>? lines, String? tier, Map<String, double>? deposits}) =>
      Cart(lines: lines ?? this.lines, tier: tier ?? this.tier, deposits: deposits ?? this.deposits);
}

class CartNotifier extends StateNotifier<Cart> {
  CartNotifier() : super(const Cart());

  /// Returns a message when the phone can't go in (already there).
  String? addUnit(Unit u) {
    if (state.lines.any((l) => l.type == 'unit' && l.refId == u.id)) return 'الجهاز ده في الفاتورة بالفعل';
    state = state.copy(
      lines: [...state.lines, Line(type: 'unit', refId: u.id, name: u.title, imei: u.imei, price: u.priceFor(state.tier),
          cost: u.cost, isApple: u.isApple, warrantyDays: u.warrantyDays)],
      deposits: u.status == 'reserved' && u.deposit > 0 ? {...state.deposits, u.id: u.deposit} : state.deposits,
    );
    return null;
  }

  void addItem(Item it) {
    final i = state.lines.indexWhere((l) => l.type == 'item' && l.refId == it.id);
    if (i >= 0) {
      final ls = [...state.lines];
      ls[i].qty += 1;
      state = state.copy(lines: ls);
      return;
    }
    state = state.copy(lines: [...state.lines, Line(type: 'item', refId: it.id, name: it.name, price: it.priceFor(state.tier), cost: it.cost)]);
  }

  void addFree(String name, double price) =>
      state = state.copy(lines: [...state.lines, Line(type: 'free', name: name, price: price)]);

  void update(int i, {int? qty, double? price}) {
    final ls = [...state.lines];
    if (qty != null) ls[i].qty = qty.clamp(1, 9999);
    if (price != null) ls[i].price = price;
    state = state.copy(lines: ls);
  }

  void remove(int i) {
    final l = state.lines[i];
    final d = {...state.deposits}..remove(l.refId);
    state = state.copy(lines: [...state.lines]..removeAt(i), deposits: d);
  }

  /// Switching retail / wholesale reprices everything already in the cart.
  void setTier(String tier, {required List<Unit> units, required List<Item> items}) {
    final ls = [
      for (final l in state.lines)
        if (l.type == 'unit')
          (l..price = units.where((u) => u.id == l.refId).map((u) => u.priceFor(tier)).fold(l.price, (_, p) => p))
        else if (l.type == 'item')
          (l..price = items.where((x) => x.id == l.refId).map((x) => x.priceFor(tier)).fold(l.price, (_, p) => p))
        else
          l,
    ];
    state = state.copy(lines: ls, tier: tier);
  }

  void clear() => state = const Cart();
}

final cartProvider = StateNotifierProvider<CartNotifier, Cart>((_) => CartNotifier());

/// The bottom tab that is showing.
final navProvider = StateProvider<int>((_) => 0);
