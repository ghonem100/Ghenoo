import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format.dart';
import 'models.dart';
import 'repo.dart';

final repoProvider = Provider<Repo>((_) => Repo(FirebaseFirestore.instance));

final authProvider = StreamProvider<User?>((_) => FirebaseAuth.instance.authStateChanges());

// ------------------------------------------------------------------ live data
final staffListProvider = StreamProvider<List<Staff>>((ref) => ref.watch(repoProvider).staff
    .snapshots().map((s) => s.docs.map(Staff.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name))));

/// Phones on the shelf (in stock or held for a customer). Sold phones stay in the
/// database for history and warranty, but don't load on every screen.
final stockUnitsProvider = StreamProvider<List<Unit>>((ref) => ref.watch(repoProvider).units
    .where('status', whereIn: ['stock', 'reserved'])
    .snapshots()
    .map((s) => s.docs.map(Unit.fromDoc).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt))));

final itemsProvider = StreamProvider<List<Item>>((ref) => ref.watch(repoProvider).items
    .snapshots().map((s) => s.docs.map(Item.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name))));

final partiesProvider = StreamProvider<List<Party>>((ref) => ref.watch(repoProvider).parties
    .snapshots().map((s) => s.docs.map(Party.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name))));

final shopProvider = StreamProvider<Shop>((ref) =>
    ref.watch(repoProvider).shopDoc.snapshots().map((d) => Shop.fromMap(d.data())));

final accountsProvider = StreamProvider<Map<String, double>>((ref) => ref.watch(repoProvider).accountsDoc
    .snapshots()
    .map((d) => (d.data() ?? {}).map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0))));

final dayProvider = StreamProvider.family<DayStats, String>((ref, key) =>
    ref.watch(repoProvider).db.doc('days/$key').snapshots().map((d) => DayStats(d.data() ?? {})));

final todayProvider = Provider<AsyncValue<DayStats>>((ref) => ref.watch(dayProvider(dayKey())));

/// Invoices of one kind in [from, to).
final invoicesProvider = StreamProvider.family<List<Invoice>, ({String kind, DateTime from, DateTime to})>((ref, q) =>
    ref.watch(repoProvider).invoices
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(q.from))
        .where('createdAt', isLessThan: Timestamp.fromDate(q.to))
        .orderBy('createdAt', descending: true)
        .snapshots()
        // filtered here, not in the query, so Firestore needs no extra index
        .map((s) => s.docs.map(Invoice.fromDoc).where((i) => i.kind == q.kind).toList()));

final ledgerProvider = StreamProvider.family<List<LedgerEntry>, String>((ref, partyId) =>
    ref.watch(repoProvider).ledger(partyId).orderBy('createdAt', descending: true).limit(300)
        .snapshots().map((s) => s.docs.map(LedgerEntry.fromDoc).toList()));

final moneyProvider = StreamProvider.family<List<MoneyEntry>, ({DateTime from, DateTime to})>((ref, q) =>
    ref.watch(repoProvider).money
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(q.from))
        .where('createdAt', isLessThan: Timestamp.fromDate(q.to))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(MoneyEntry.fromDoc).toList()));

// ------------------------------------------------------------------ periods
enum Period { today, yesterday, week, month }

const periodNames = {Period.today: 'النهارده', Period.yesterday: 'امبارح', Period.week: 'آخر ٧ أيام', Period.month: 'الشهر ده'};

({DateTime from, DateTime to}) periodRange(Period p) {
  final n = DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final tomorrow = today.add(const Duration(days: 1));
  switch (p) {
    case Period.today:
      return (from: today, to: tomorrow);
    case Period.yesterday:
      return (from: today.subtract(const Duration(days: 1)), to: today);
    case Period.week:
      return (from: today.subtract(const Duration(days: 6)), to: tomorrow);
    case Period.month:
      return (from: DateTime(n.year, n.month, 1), to: tomorrow);
  }
}

// ------------------------------------------------------------------ who is working
/// The staff member signed in on this device, remembered across restarts.
class SessionNotifier extends StateNotifier<String?> {
  SessionNotifier() : super(null) {
    SharedPreferences.getInstance().then((p) => state = p.getString('staffId'));
  }
  Future<void> signIn(String id) async {
    state = id;
    (await SharedPreferences.getInstance()).setString('staffId', id);
  }

  Future<void> signOut() async {
    state = null;
    (await SharedPreferences.getInstance()).remove('staffId');
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, String?>((_) => SessionNotifier());

final meProvider = Provider<Staff?>((ref) {
  final id = ref.watch(sessionProvider);
  final list = ref.watch(staffListProvider).valueOrNull ?? const [];
  for (final s in list) {
    if (s.id == id && s.active) return s;
  }
  return null;
});
