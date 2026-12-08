import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/brand.dart';

// ---------------------------------------------------------------------------
// Fixed lists used across the app
// ---------------------------------------------------------------------------
const brands = ['Apple', 'Samsung', 'Xiaomi', 'Oppo', 'Realme', 'Vivo', 'Infinix', 'Tecno', 'Honor',
  'Huawei', 'Nokia', 'Motorola', 'Google', 'OnePlus', 'أخرى'];
const modelHints = {
  'Apple': 'iPhone 13 Pro Max', 'Samsung': 'Galaxy A54', 'Xiaomi': 'Redmi Note 13', 'Oppo': 'Reno 11',
  'Realme': 'Realme 12', 'Vivo': 'Y36', 'Infinix': 'Hot 40', 'Tecno': 'Spark 20', 'Honor': 'X9b',
  'Huawei': 'Nova 11', 'Nokia': '105 / G42', 'Motorola': 'G84', 'Google': 'Pixel 7', 'OnePlus': 'Nord 3',
};
const conditions = ['جديد متبرشم', 'جديد مفتوح', 'كسر زيرو', 'مستعمل', 'مستعمل فيه عيوب'];
const locks = ['مفتوح', 'مقفول iCloud', 'مقفول حساب جوجل (FRP)', 'مش متأكد'];
const taxes = ['مسجّل ومدفوع جماركه', 'مش مسجّل', 'مش متأكد'];
const accounts = ['كاش', 'فودافون كاش', 'إنستاباي', 'فيزا', 'البنك'];
const credit = 'آجل';
const itemCats = ['جراب', 'شاحن', 'سماعة', 'وصلة', 'اسكرينة', 'باور بانك', 'كارت ميموري', 'قطع غيار', 'كروت ورصيد', 'أخرى'];
const expenseCats = ['إيجار', 'كهربا ومية', 'مرتبات', 'نت وتليفون', 'نثريات', 'صيانة المحل', 'سحب شخصي', 'أخرى'];

// ---------------------------------------------------------------------------
// Roles: three levels, each sees everything the one below sees
// ---------------------------------------------------------------------------
enum Role { seller, manager, owner }

const roleNames = {Role.seller: 'بايع', Role.manager: 'مدير', Role.owner: 'صاحب المحل'};

extension RolePerms on Role {
  bool get seeCost => this != Role.seller;        // purchase prices and profit
  bool get manageStock => this != Role.seller;    // add phones, edit prices
  bool get accounts => this != Role.seller;       // tills, expenses, suppliers
  bool get manageStaff => this == Role.owner;
}

Role roleFrom(String? s) => Role.values.firstWhere((r) => r.name == s, orElse: () => Role.seller);

DateTime _ts(dynamic v) =>
    v is Timestamp ? v.toDate() : (v is int ? DateTime.fromMillisecondsSinceEpoch(v) : DateTime.now());
double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
String _s(dynamic v) => v == null ? '' : '$v';

// ---------------------------------------------------------------------------
// A phone: one document per IMEI
// ---------------------------------------------------------------------------
class Unit {
  Unit({
    required this.id, required this.imei, this.imei2 = '', required this.brand, required this.model,
    this.storage = '', this.ram = '', this.color = '', this.cond = 'جديد متبرشم', this.batt = '',
    this.lock = 'مفتوح', this.tax = 'مسجّل ومدفوع جماركه', this.box = false, this.parts = '',
    this.cost = 0, this.retail = 0, this.wholesale = 0, this.status = 'stock', this.source = 'supplier',
    this.partyId = '', this.partyName = '', this.sellerNid = '', this.warrantyDays = 0,
    DateTime? createdAt, this.soldAt, this.saleNo = '', this.soldPrice = 0, this.reservedFor = '',
    this.deposit = 0,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id, imei, imei2, brand, model, storage, ram, color, cond, batt, lock, tax, parts;
  final bool box;
  final double cost, retail, wholesale, soldPrice, deposit;
  /// stock | reserved | sold
  final String status;
  /// supplier | customer | trade
  final String source;
  final String partyId, partyName, sellerNid, saleNo, reservedFor;
  final int warrantyDays;
  final DateTime createdAt;
  final DateTime? soldAt;

  bool get isApple => brand == 'Apple';
  bool get inStock => status == 'stock' || status == 'reserved';
  int get daysInStock => DateTime.now().difference(createdAt).inDays;

  String get title => [
        brand == 'أخرى' || (isApple && model.toLowerCase().contains('iphone')) ? '' : brand,
        model,
        storage.isEmpty ? '' : '${storage}GB',
        !isApple && ram.isNotEmpty ? '$ram رام' : '',
        color,
      ].where((e) => e.isNotEmpty).join(' ');

  String get specs => [
        cond,
        isApple && batt.isNotEmpty ? 'بطارية $batt%' : '',
        box ? 'بالعلبة' : '',
        parts,
      ].where((e) => e.isNotEmpty).join(' · ');

  /// Things that must stop a sale or a purchase for a second look.
  List<String> get flags => [
        if (lock != 'مفتوح') lock,
        if (tax == 'مش مسجّل') 'مش مسجّل جمارك',
      ];

  double priceFor(String tier) => tier == 'wholesale' && wholesale > 0 ? wholesale : retail;

  factory Unit.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Unit(
      id: d.id, imei: _s(m['imei']), imei2: _s(m['imei2']), brand: _s(m['brand']), model: _s(m['model']),
      storage: _s(m['storage']), ram: _s(m['ram']), color: _s(m['color']), cond: _s(m['cond']),
      batt: _s(m['batt']), lock: m['lock'] ?? 'مفتوح', tax: m['tax'] ?? 'مسجّل ومدفوع جماركه',
      box: m['box'] == true, parts: _s(m['parts']), cost: _n(m['cost']), retail: _n(m['retail']),
      wholesale: _n(m['wholesale']), status: m['status'] ?? 'stock', source: m['source'] ?? 'supplier',
      partyId: _s(m['partyId']), partyName: _s(m['partyName']), sellerNid: _s(m['sellerNid']),
      warrantyDays: (m['warrantyDays'] as num?)?.toInt() ?? 0, createdAt: _ts(m['createdAt']),
      soldAt: m['soldAt'] == null ? null : _ts(m['soldAt']), saleNo: _s(m['saleNo']),
      soldPrice: _n(m['soldPrice']), reservedFor: _s(m['reservedFor']), deposit: _n(m['deposit']),
    );
  }

  Map<String, dynamic> toMap() => {
        'imei': imei, 'imei2': imei2, 'brand': brand, 'model': model, 'storage': storage,
        'ram': isApple ? '' : ram, 'color': color, 'cond': cond, 'batt': isApple ? batt : '',
        'lock': lock, 'tax': tax, 'box': box, 'parts': parts, 'cost': cost, 'retail': retail,
        'wholesale': wholesale, 'status': status, 'source': source, 'partyId': partyId,
        'partyName': partyName, 'sellerNid': sellerNid, 'warrantyDays': warrantyDays,
        'createdAt': Timestamp.fromDate(createdAt), 'title': title,
        // lower-case copy so the search box can match "iphone 13"
        'search': '$title $imei $imei2'.toLowerCase(),
      };
}

// ---------------------------------------------------------------------------
// Accessories and parts: counted by quantity
// ---------------------------------------------------------------------------
class Item {
  Item({required this.id, required this.name, this.code = '', this.cat = 'أخرى', this.qty = 0,
      this.cost = 0, this.retail = 0, this.wholesale = 0, this.min = 0});
  final String id, name, code, cat;
  final int qty, min;
  final double cost, retail, wholesale;

  bool get low => min > 0 && qty <= min;
  double priceFor(String tier) => tier == 'wholesale' && wholesale > 0 ? wholesale : retail;

  factory Item.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Item(
      id: d.id, name: _s(m['name']), code: _s(m['code']), cat: m['cat'] ?? 'أخرى',
      qty: (m['qty'] as num?)?.toInt() ?? 0, min: (m['min'] as num?)?.toInt() ?? 0,
      cost: _n(m['cost']), retail: _n(m['retail']), wholesale: _n(m['wholesale']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name, 'code': code, 'cat': cat, 'qty': qty, 'min': min, 'cost': cost,
        'retail': retail, 'wholesale': wholesale, 'search': '$name $code'.toLowerCase(),
      };
}

// ---------------------------------------------------------------------------
// Customers, traders and suppliers. balance > 0: customer owes us / we owe the supplier.
// ---------------------------------------------------------------------------
class Party {
  Party({required this.id, required this.type, required this.name, this.phone = '', this.kind = '',
      this.balance = 0, this.note = ''});
  final String id, type, name, phone, note;
  /// customer: retail | trader — supplier: goods | repair
  final String kind;
  final double balance;

  bool get isSupplier => type == 'supplier';
  bool get isTrader => kind == 'trader';
  String get kindName => const {
        'retail': 'عميل', 'trader': 'تاجر', 'goods': 'مورد بضاعة', 'repair': 'ورشة صيانة',
      }[kind] ?? (isSupplier ? 'مورد' : 'عميل');

  factory Party.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Party(
      id: d.id, type: m['type'] ?? 'customer', name: _s(m['name']), phone: _s(m['phone']),
      kind: _s(m['kind']), balance: _n(m['balance']), note: _s(m['note']),
    );
  }
}

// ---------------------------------------------------------------------------
// Invoices: sales, supplier purchases and phones bought from customers
// ---------------------------------------------------------------------------
class Line {
  Line({required this.type, this.refId = '', required this.name, this.imei = '', this.qty = 1,
      required this.price, this.cost = 0, this.isApple = false, this.warrantyDays = 0});
  /// unit | item | free
  final String type;
  final String refId, name, imei;
  int qty;
  double price;
  final double cost;
  final bool isApple;
  final int warrantyDays;

  double get total => price * qty;

  Map<String, dynamic> toMap() => {
        'type': type, 'refId': refId, 'name': name, 'imei': imei, 'qty': qty, 'price': price,
        'cost': cost, 'isApple': isApple, 'warrantyDays': warrantyDays,
      };
  factory Line.fromMap(Map m) => Line(
        type: m['type'] ?? 'free', refId: _s(m['refId']), name: _s(m['name']), imei: _s(m['imei']),
        qty: (m['qty'] as num?)?.toInt() ?? 1, price: _n(m['price']), cost: _n(m['cost']),
        isApple: m['isApple'] == true, warrantyDays: (m['warrantyDays'] as num?)?.toInt() ?? 0,
      );
}

class Invoice {
  Invoice({required this.id, required this.no, required this.kind, this.partyId = '', this.partyName = '',
      this.partyPhone = '', required this.lines, this.discount = 0, required this.total, required this.paid,
      this.pay = 'كاش', this.tier = 'retail', this.staffName = '', this.note = '', DateTime? createdAt,
      this.profit = 0, this.staffId = '', this.returned = const [], this.returnedValue = 0})
      : createdAt = createdAt ?? DateTime.now();
  final String id, no, partyId, partyName, partyPhone, pay, tier, staffName, note, staffId;
  /// indexes of the lines already returned, and what they were worth
  final List<int> returned;
  final double returnedValue;
  bool get fullyReturned => lines.isNotEmpty && returned.length >= lines.length;
  /// what a line was really sold for once the invoice discount is spread over it
  double lineValue(int i) {
    final sub = subtotal;
    return sub <= 0 ? 0 : lines[i].total * (total / sub);
  }
  /// sale | purchase | buy
  final String kind;
  final List<Line> lines;
  final double discount, total, paid, profit;
  final DateTime createdAt;

  double get due => (total - paid).clamp(0, double.infinity).toDouble();
  double get subtotal => lines.fold(0, (t, l) => t + l.total);

  factory Invoice.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Invoice(
      id: d.id, no: _s(m['no']), kind: m['kind'] ?? 'sale', partyId: _s(m['partyId']),
      partyName: _s(m['partyName']), partyPhone: _s(m['partyPhone']),
      lines: ((m['lines'] as List?) ?? []).map((e) => Line.fromMap(e as Map)).toList(),
      discount: _n(m['discount']), total: _n(m['total']), paid: _n(m['paid']), pay: _s(m['pay']),
      tier: m['tier'] ?? 'retail', staffName: _s(m['staffName']), note: _s(m['note']),
      createdAt: _ts(m['createdAt']), profit: _n(m['profit']), staffId: _s(m['staffId']),
      returned: ((m['returned'] as List?) ?? []).map((e) => (e as num).toInt()).toList(),
      returnedValue: _n(m['returnedValue']),
    );
  }
}

/// One line of a customer's or supplier's statement.
class LedgerEntry {
  LedgerEntry({required this.what, required this.amount, required this.createdAt, this.staffName = '', this.ref = ''});
  final String what, staffName, ref;
  /// + raises the balance (they owe more / we owe more), − lowers it
  final double amount;
  final DateTime createdAt;
  factory LedgerEntry.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return LedgerEntry(what: _s(m['what']), amount: _n(m['amount']), createdAt: _ts(m['createdAt']),
        staffName: _s(m['staffName']), ref: _s(m['ref']));
  }
}

/// Money in or out of one till.
class MoneyEntry {
  MoneyEntry({required this.account, required this.amount, required this.cat, this.note = '',
      this.staffName = '', required this.createdAt});
  final String account, cat, note, staffName;
  final double amount;
  final DateTime createdAt;
  factory MoneyEntry.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return MoneyEntry(account: _s(m['account']), amount: _n(m['amount']), cat: _s(m['cat']),
        note: _s(m['note']), staffName: _s(m['staffName']), createdAt: _ts(m['createdAt']));
  }
}

class Staff {
  Staff({required this.id, required this.name, required this.role, this.pinHash = '', this.active = true});
  final String id, name, pinHash;
  final Role role;
  final bool active;
  factory Staff.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Staff(id: d.id, name: _s(m['name']), role: roleFrom(m['role']), pinHash: _s(m['pinHash']),
        active: m['active'] != false);
  }
}

class Shop {
  Shop({this.name = '', this.phone = '', this.addr = '', this.wa = '',
      this.terms = 'الاستبدال خلال ١٤ يوم بالفاتورة وبحالة الجهاز الأصلية.'});
  final String name, phone, addr, wa, terms;
  /// the shop's own name once it's set; the product name until then
  String get title => name.trim().isEmpty ? appName : name.trim();
  factory Shop.fromMap(Map<String, dynamic>? m) => m == null
      ? Shop()
      : Shop(name: _s(m['name']), phone: _s(m['phone']), addr: _s(m['addr']), wa: _s(m['wa']),
          terms: m['terms'] ?? Shop().terms);
  Map<String, dynamic> toMap() => {'name': name, 'phone': phone, 'addr': addr, 'wa': wa, 'terms': terms};
}

/// The running totals of one day, kept up to date by every write — the dashboard reads one document.
class DayStats {
  DayStats(this.m);
  final Map<String, dynamic> m;
  double n(String k) => _n(m[k]);
  double get sales => n('sales');
  int get invoices => n('invoices').toInt();
  double get profit => n('profit');
  int get phones => n('phones').toInt();
  int get iphone => n('iphone').toInt();
  int get android => phones - iphone;
  int get items => n('items').toInt();
  int get bought => n('bought').toInt();
  double get boughtCost => n('boughtCost');
  double get expenses => n('expenses');
  double get collected => n('collected');
  double get creditGiven => n('credit');
  Map<String, dynamic> get byStaff => (m['byStaff'] as Map?)?.cast<String, dynamic>() ?? {};
}
