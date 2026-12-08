import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/format.dart';
import 'models.dart';

/// Every write in the app goes through here. Each operation is one atomic batch:
/// the stock, the invoice, the customer's balance, the till and the day's totals
/// change together or not at all. Batches also work with no internet — they land on
/// the device at once and reach the other devices when the connection is back.
class Repo {
  Repo(this.db);
  final FirebaseFirestore db;

  /// The last write the server refused (shown as a banner), so nothing fails silently.
  final lastError = ValueNotifier<String?>(null);

  CollectionReference<Map<String, dynamic>> get units => db.collection('units');
  CollectionReference<Map<String, dynamic>> get items => db.collection('items');
  CollectionReference<Map<String, dynamic>> get parties => db.collection('parties');
  CollectionReference<Map<String, dynamic>> get invoices => db.collection('invoices');
  CollectionReference<Map<String, dynamic>> get money => db.collection('money');
  CollectionReference<Map<String, dynamic>> get staff => db.collection('staff');
  DocumentReference<Map<String, dynamic>> get shopDoc => db.doc('meta/shop');
  DocumentReference<Map<String, dynamic>> get accountsDoc => db.doc('meta/accounts');
  DocumentReference<Map<String, dynamic>> dayDoc([DateTime? d]) => db.doc('days/${dayKey(d)}');
  CollectionReference<Map<String, dynamic>> ledger(String partyId) => parties.doc(partyId).collection('ledger');

  // Don't wait for the server: offline the future would hang until the internet returns.
  void _commit(WriteBatch b) {
    unawaited(b.commit().catchError((Object e) {
      lastError.value = 'ماتسجلش على السيرفر: $e';
      debugPrint('commit failed: $e');
    }));
  }

  Timestamp get _now => Timestamp.now();

  // ---------------------------------------------------------------- shared steps
  void _money(WriteBatch b, {required String account, required double amount, required String cat,
      String note = '', required Staff by, String ref = ''}) {
    if (amount == 0) return;
    b.set(money.doc(), {
      'account': account, 'amount': amount, 'cat': cat, 'note': note, 'ref': ref,
      'staffId': by.id, 'staffName': by.name, 'createdAt': _now,
    });
    b.set(accountsDoc, {account: FieldValue.increment(amount)}, SetOptions(merge: true));
  }

  void _ledger(WriteBatch b, String partyId, {required String what, required double amount, required Staff by, String ref = ''}) {
    if (partyId.isEmpty || amount == 0) return;
    b.set(ledger(partyId).doc(), {'what': what, 'amount': amount, 'ref': ref, 'staffName': by.name, 'createdAt': _now});
    b.set(parties.doc(partyId), {'balance': FieldValue.increment(amount)}, SetOptions(merge: true));
  }

  void _day(WriteBatch b, Map<String, num> inc, {Staff? by, Map<String, num>? staffInc}) {
    final data = <String, dynamic>{for (final e in inc.entries) e.key: FieldValue.increment(e.value)};
    if (by != null && staffInc != null) {
      data['byStaff'] = {
        by.id: {'name': by.name, for (final e in staffInc.entries) e.key: FieldValue.increment(e.value)},
      };
    }
    b.set(dayDoc(), data, SetOptions(merge: true));
  }

  /// A name typed for the first time becomes a customer record in the same batch,
  /// so a debt always has an owner.
  String _ensureParty(WriteBatch b, {Party? party, String name = '', String phone = '', String type = 'customer', String kind = 'retail'}) {
    if (party != null) return party.id;
    if (name.trim().isEmpty) return '';
    final ref = parties.doc();
    b.set(ref, {
      'type': type, 'kind': kind, 'name': name.trim(), 'phone': phone.trim(), 'balance': 0,
      'note': '', 'createdAt': _now, 'search': '${name.trim()} ${phone.trim()}'.toLowerCase(),
    });
    return ref.id;
  }

  // ---------------------------------------------------------------- lookups
  Future<Unit?> unitByImei(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    // a phone can come back (sold, then bought again): the one on the shelf wins, else the latest
    for (final f in ['imei', 'imei2']) {
      final q = await units.where(f, isEqualTo: c).limit(10).get();
      if (q.docs.isEmpty) continue;
      final all = q.docs.map(Unit.fromDoc).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return all.firstWhere((u) => u.inStock, orElse: () => all.first);
    }
    return null;
  }

  Future<Item?> itemByCode(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    final q = await items.where('code', isEqualTo: c).limit(1).get();
    return q.docs.isEmpty ? null : Item.fromDoc(q.docs.first);
  }

  Future<List<String>> existingImeis(List<String> list) async {
    final found = <String>[];
    for (final c in list) {
      if (await unitByImei(c) != null) found.add(c);
    }
    return found;
  }

  // ---------------------------------------------------------------- stock in
  /// Several phones of one model from a supplier (or without one): specs once, one IMEI each.
  Future<void> receiveUnits({
    required Unit template, required List<String> imeis, Party? supplier, required double paid,
    required String account, required Staff by,
  }) async {
    final b = db.batch();
    final no = docNo('P');
    final lines = <Line>[];
    for (final imei in imeis) {
      final ref = units.doc();
      final u = Unit(
        id: ref.id, imei: imei, brand: template.brand, model: template.model, storage: template.storage,
        ram: template.ram, color: template.color, cond: template.cond, batt: template.batt,
        lock: template.lock, tax: template.tax, box: template.box, parts: template.parts,
        cost: template.cost, retail: template.retail, wholesale: template.wholesale,
        warrantyDays: template.warrantyDays, source: 'supplier', partyId: supplier?.id ?? '',
        partyName: supplier?.name ?? '',
      );
      b.set(ref, u.toMap());
      lines.add(Line(type: 'unit', refId: ref.id, name: u.title, imei: imei, price: template.cost, cost: template.cost, isApple: u.isApple));
    }
    final total = template.cost * imeis.length;
    _purchase(b, no: no, lines: lines, total: total, paid: paid, account: account, supplier: supplier, by: by);
    _day(b, {'bought': imeis.length, 'boughtCost': total});
    _commit(b);
  }

  void _fire(Future<void> f) => unawaited(f.catchError((Object e) {
        lastError.value = 'ماتسجلش على السيرفر: $e';
      }));

  void saveItem(Item it, {bool isNew = false}) {
    final ref = isNew ? items.doc() : items.doc(it.id);
    final m = it.toMap();
    if (!isNew) m.remove('qty'); // quantity only changes through restock, sale or count
    _fire(ref.set(m, SetOptions(merge: true)));
  }

  Future<void> restockItem({required Item item, required int qty, required double cost, Party? supplier,
      required double paid, required String account, required Staff by}) async {
    final b = db.batch();
    b.set(items.doc(item.id), {'qty': FieldValue.increment(qty), if (cost > 0) 'cost': cost}, SetOptions(merge: true));
    final total = cost * qty;
    _purchase(b, no: docNo('P'), lines: [Line(type: 'item', refId: item.id, name: item.name, qty: qty, price: cost, cost: cost)],
        total: total, paid: paid, account: account, supplier: supplier, by: by);
    _commit(b);
  }

  /// Set the real shelf count after counting by hand.
  void countItem(Item item, int actual) =>
      _fire(items.doc(item.id).set({'qty': actual, 'countedAt': _now}, SetOptions(merge: true)));

  void _purchase(WriteBatch b, {required String no, required List<Line> lines, required double total,
      required double paid, required String account, Party? supplier, required Staff by}) {
    final ref = invoices.doc();
    b.set(ref, {
      'no': no, 'kind': 'purchase', 'partyId': supplier?.id ?? '', 'partyName': supplier?.name ?? 'بدون مورد',
      'lines': lines.map((l) => l.toMap()).toList(), 'discount': 0, 'total': total, 'paid': paid,
      'pay': account, 'staffId': by.id, 'staffName': by.name, 'createdAt': _now,
    });
    if (supplier != null) {
      _ledger(b, supplier.id, what: 'فاتورة شراء $no', amount: total, by: by, ref: ref.id);
      _ledger(b, supplier.id, what: 'مدفوع مع الفاتورة ($account)', amount: -paid, by: by, ref: ref.id);
    }
    _money(b, account: account, amount: -paid, cat: 'مشتريات بضاعة', note: '$no${supplier != null ? ' — ${supplier.name}' : ''}', by: by, ref: ref.id);
  }

  /// A used phone bought over the counter.
  Future<void> buyFromCustomer({required Unit unit, required String sellerName, required String sellerPhone,
      required String sellerNid, required double price, required String account, required Staff by}) async {
    final b = db.batch();
    final ref = units.doc();
    final u = Unit(
      id: ref.id, imei: unit.imei, imei2: unit.imei2, brand: unit.brand, model: unit.model, storage: unit.storage,
      ram: unit.ram, color: unit.color, cond: unit.cond, batt: unit.batt, lock: unit.lock, tax: unit.tax,
      box: unit.box, parts: unit.parts, cost: price, retail: unit.retail, wholesale: unit.wholesale,
      source: 'customer', partyName: sellerName, sellerNid: sellerNid,
    );
    b.set(ref, {...u.toMap(), 'sellerPhone': sellerPhone});
    final no = docNo('B');
    b.set(invoices.doc(), {
      'no': no, 'kind': 'buy', 'partyName': sellerName, 'partyPhone': sellerPhone, 'sellerNid': sellerNid,
      'lines': [Line(type: 'unit', refId: ref.id, name: u.title, imei: u.imei, price: price, cost: price, isApple: u.isApple).toMap()],
      'discount': 0, 'total': price, 'paid': price, 'pay': account, 'staffId': by.id, 'staffName': by.name, 'createdAt': _now,
    });
    _money(b, account: account, amount: -price, cat: 'شراء تلفون من عميل', note: '${u.title} — $sellerName', by: by);
    _day(b, {'bought': 1, 'boughtCost': price});
    _commit(b);
  }

  /// Specs and prices only — where it came from, when, and whether it sold stay as they are.
  void saveUnit(Unit u) {
    final m = u.toMap();
    for (final k in ['status', 'createdAt', 'source', 'partyId', 'partyName', 'sellerNid']) {
      m.remove(k);
    }
    _fire(units.doc(u.id).set(m, SetOptions(merge: true)));
  }

  // ---------------------------------------------------------------- selling
  Future<Invoice> sell({
    required List<Line> lines, Party? party, String newName = '', String newPhone = '', String kind = 'retail',
    required String tier, double discount = 0, required double paidNow, required String account, required Staff by,
    Map<String, double> deposits = const {},
  }) async {
    final b = db.batch();
    final partyId = _ensureParty(b, party: party, name: newName, phone: newPhone, kind: kind);
    final partyName = party?.name ?? newName.trim();
    final subtotal = lines.fold<double>(0, (t, l) => t + l.total);
    final total = (subtotal - discount).clamp(0, double.infinity).toDouble();
    final deposit = deposits.values.fold<double>(0, (t, d) => t + d);   // already in the till when reserved
    final paid = (paidNow + deposit).clamp(0, total).toDouble();
    final cost = lines.fold<double>(0, (t, l) => t + l.cost * l.qty);
    final profit = total - cost;
    final no = docNo('F');
    final ref = invoices.doc();

    b.set(ref, {
      'no': no, 'kind': 'sale', 'partyId': partyId, 'partyName': partyName, 'partyPhone': party?.phone ?? newPhone,
      'lines': lines.map((l) => l.toMap()).toList(), 'discount': discount, 'total': total, 'paid': paid,
      'pay': paidNow <= 0 && deposit <= 0 ? credit : account, 'tier': tier, 'profit': profit,
      'staffId': by.id, 'staffName': by.name, 'createdAt': _now,
    });
    var phones = 0, iphones = 0, pieces = 0;
    for (final l in lines) {
      if (l.type == 'unit') {
        phones++;
        if (l.isApple) iphones++;
        b.set(units.doc(l.refId), {
          'status': 'sold', 'soldAt': _now, 'saleNo': no, 'soldPrice': l.price, 'soldTo': partyName,
          'reservedFor': FieldValue.delete(), 'deposit': FieldValue.delete(),
        }, SetOptions(merge: true));
      } else if (l.type == 'item') {
        pieces += l.qty;
        b.set(items.doc(l.refId), {'qty': FieldValue.increment(-l.qty)}, SetOptions(merge: true));
      }
    }
    _money(b, account: account, amount: paidNow.clamp(0, total).toDouble(), cat: 'مبيعات', note: '$no${partyName.isEmpty ? '' : ' — $partyName'}', by: by, ref: ref.id);
    if (partyId.isNotEmpty) {
      _ledger(b, partyId, what: 'فاتورة بيع $no', amount: total, by: by, ref: ref.id);
      _ledger(b, partyId, what: deposit > 0 ? 'مدفوع (منه عربون ${fmt(deposit)})' : 'مدفوع مع الفاتورة', amount: -paid, by: by, ref: ref.id);
    }
    _day(b, {'sales': total, 'invoices': 1, 'profit': profit, 'phones': phones, 'iphone': iphones, 'items': pieces,
        'credit': total - paid}, by: by, staffInc: {'sales': total, 'invoices': 1, 'phones': phones});
    _commit(b);
    return Invoice(id: ref.id, no: no, kind: 'sale', partyId: partyId, partyName: partyName,
        partyPhone: party?.phone ?? newPhone, lines: lines, discount: discount, total: total, paid: paid,
        pay: account, tier: tier, staffName: by.name, profit: profit);
  }

  Future<Invoice?> invoiceByNo(String no) async {
    final q = await invoices.where('no', isEqualTo: no).limit(1).get();
    return q.docs.isEmpty ? null : Invoice.fromDoc(q.docs.first);
  }

  /// Takes lines of a sale back: phones go back on the shelf, pieces back in stock, and the
  /// money either leaves a till or comes off what the customer owes. The day's totals and the
  /// seller's numbers go down by what the lines were really sold for (after the discount).
  Future<double> returnLines(Invoice inv, List<int> idx,
      {required bool toAccount, required String account, String reason = '', required Staff by}) async {
    final todo = idx.where((i) => i >= 0 && i < inv.lines.length && !inv.returned.contains(i)).toList();
    if (todo.isEmpty) return 0;
    final b = db.batch();
    var value = 0.0, cost = 0.0, phones = 0, iphones = 0, pieces = 0;
    for (final i in todo) {
      final l = inv.lines[i];
      value += inv.lineValue(i);
      cost += l.cost * l.qty;
      if (l.type == 'unit') {
        phones++;
        if (l.isApple) iphones++;
        b.set(units.doc(l.refId), {
          'status': 'stock', 'returnedAt': _now, 'soldAt': FieldValue.delete(), 'saleNo': FieldValue.delete(),
          'soldPrice': FieldValue.delete(), 'soldTo': FieldValue.delete(),
        }, SetOptions(merge: true));
      } else if (l.type == 'item') {
        pieces += l.qty;
        b.set(items.doc(l.refId), {'qty': FieldValue.increment(l.qty)}, SetOptions(merge: true));
      }
    }
    value = (value * 100).roundToDouble() / 100;
    b.set(invoices.doc(inv.id), {
      'returned': FieldValue.arrayUnion(todo), 'returnedValue': FieldValue.increment(value),
      'returnNote': reason, 'returnedBy': by.name, 'returnedAt': _now,
    }, SetOptions(merge: true));
    final what = 'مرتجع من فاتورة ${inv.no}${reason.isEmpty ? '' : ' — $reason'}';
    if (toAccount && inv.partyId.isNotEmpty) {
      _ledger(b, inv.partyId, what: what, amount: -value, by: by, ref: inv.id);
    } else {
      _money(b, account: account, amount: -value, cat: 'مرتجع بيع', note: what, by: by, ref: inv.id);
    }
    // the return comes off the numbers of whoever made the sale, not whoever took it back
    final seller = inv.staffId.isEmpty ? by : Staff(id: inv.staffId, name: inv.staffName, role: Role.seller);
    _day(b, {'sales': -value, 'profit': -(value - cost), 'phones': -phones, 'iphone': -iphones, 'items': -pieces, 'returns': value},
        by: seller, staffInc: {'sales': -value, 'phones': -phones});
    _commit(b);
    return value;
  }

  /// Hold a phone for a customer against a deposit.
  Future<void> reserve(Unit u, {required String forName, required double deposit, required String account, required Staff by}) async {
    final b = db.batch();
    b.set(units.doc(u.id), {'status': 'reserved', 'reservedFor': forName, 'deposit': deposit, 'reservedAt': _now}, SetOptions(merge: true));
    _money(b, account: account, amount: deposit, cat: 'عربون حجز', note: '${u.title} — $forName', by: by);
    _commit(b);
  }

  Future<void> cancelReserve(Unit u, {required bool refund, required String account, required Staff by}) async {
    final b = db.batch();
    b.set(units.doc(u.id), {'status': 'stock', 'reservedFor': FieldValue.delete(), 'deposit': FieldValue.delete()}, SetOptions(merge: true));
    if (refund) _money(b, account: account, amount: -u.deposit, cat: 'رد عربون', note: '${u.title} — ${u.reservedFor}', by: by);
    _commit(b);
  }

  // ---------------------------------------------------------------- money
  Future<void> collect(Party p, double amount, String account, Staff by, {String note = ''}) async {
    final b = db.batch();
    final supplier = p.isSupplier;
    _ledger(b, p.id, what: supplier ? 'دفعة للمورد ($account)' : 'تحصيل ($account)', amount: -amount, by: by);
    _money(b, account: account, amount: supplier ? -amount : amount, cat: supplier ? 'دفع لمورد' : 'تحصيل من عميل',
        note: '${p.name}${note.isEmpty ? '' : ' — $note'}', by: by);
    _day(b, {supplier ? 'paidSuppliers' : 'collected': amount});
    _commit(b);
  }

  Future<void> expense({required String cat, required double amount, required String account, String note = '', required Staff by}) async {
    final b = db.batch();
    _money(b, account: account, amount: -amount, cat: cat, note: note, by: by);
    _day(b, {cat == 'سحب شخصي' ? 'withdraw' : 'expenses': amount});
    _commit(b);
  }

  Future<void> deposit({required double amount, required String account, String note = '', required Staff by}) async {
    final b = db.batch();
    _money(b, account: account, amount: amount, cat: 'إيداع', note: note, by: by);
    _commit(b);
  }

  Future<void> transfer({required String from, required String to, required double amount, required Staff by}) async {
    final b = db.batch();
    _money(b, account: from, amount: -amount, cat: 'تحويل', note: '$from ← $to', by: by);
    _money(b, account: to, amount: amount, cat: 'تحويل', note: '$from ← $to', by: by);
    _commit(b);
  }

  // ---------------------------------------------------------------- people
  Future<void> saveParty({String? id, required String type, required String kind, required String name,
      String phone = '', String note = '', double opening = 0, required Staff by}) async {
    final b = db.batch();
    final ref = id == null ? parties.doc() : parties.doc(id);
    b.set(ref, {
      'type': type, 'kind': kind, 'name': name.trim(), 'phone': phone.trim(), 'note': note,
      if (id == null) 'balance': 0, if (id == null) 'createdAt': _now,
      'search': '${name.trim()} ${phone.trim()}'.toLowerCase(),
    }, SetOptions(merge: true));
    if (id == null && opening != 0) _ledger(b, ref.id, what: 'رصيد قديم مرحّل', amount: opening, by: by);
    _commit(b);
  }

  static String hashPin(String staffId, String pin) => sha256.convert(utf8.encode('dahab:$staffId:$pin')).toString();

  String saveStaff({String? id, required String name, required Role role, String pin = '', bool active = true}) {
    final ref = id == null ? staff.doc() : staff.doc(id);
    _fire(ref.set({
      'name': name.trim(), 'role': role.name, 'active': active,
      if (pin.isNotEmpty) 'pinHash': hashPin(ref.id, pin),
    }, SetOptions(merge: true)));
    return ref.id;
  }

  void saveShop(Shop s) => _fire(shopDoc.set(s.toMap(), SetOptions(merge: true)));
}
