import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' hide Category;

import 'firebase_config.dart';
import 'migration.dart';
import 'model.dart';
import 'store.dart';

/// Keeps one shared household budget in Firestore while the local JSON file
/// stays the thing the UI reads, so the app works with no network.
///
/// Layout:
///   households/{id}                              { members: [uid], name }
///   households/{id}/categories/{catId}           { name, base, archived, seeded }
///   households/{id}/months/{YYYY-MM}             { salary }
///   households/{id}/months/{YYYY-MM}/expenses/{id}
///                                                { cat, amount, date, note, by, byName }
///
/// Conflicts: an expense is its own document, so two people adding expenses at
/// the same time both land and neither overwrites the other. Category edits are
/// field-level merges, so renaming a category and changing its amount at the
/// same moment both survive. Two people renaming the same category at the same
/// moment is the one true collision, and the later write wins.
/// What the sign-in gate needs from the sync layer. Lets the gate be tested
/// with a fake, which is how the black-screen path got reproduced.
abstract class Session {
  bool get signedIn;
  String? get householdId;
  Future<String?> findHousehold();
  Future<String> createHousehold();
  Future<void> joinHousehold(String code);
  Future<void> signIn(String email, String password);
  Future<void> signUp(String email, String password);
  Future<void> attach();
  Future<void> signOut();
}

class Sync implements Session {
  Sync(this.store);

  final Store store;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  String? householdId;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _applyingRemote = false;
  bool _adoptingPeriod = false;

  /// True when this expense is already in some period locally. Expenses carry
  /// their own id, so this is what stops a moved expense coming back twice
  /// while the household is being re-bucketed.
  bool _hasExpenseId(String id) =>
      store.data.months.values.any((m) => m.expenses.any((e) => e.id == id));

  bool get isLinked => householdId != null;

  @override
  bool get signedIn => _auth.currentUser != null;

  User? get user => _auth.currentUser;

  DocumentReference<Map<String, dynamic>> get _house =>
      _db.collection(kHouseholdCollection).doc(householdId);

  /// Every budget this account is in, newest name wins.
  Future<List<BudgetInfo>> fetchBudgets() async {
    final uid = user?.uid;
    if (uid == null) return const [];
    final q = await _db
        .collection(kHouseholdCollection)
        .where('members', arrayContains: uid)
        .get();
    return q.docs
        .map(
          (d) => BudgetInfo(
            id: d.id,
            name: (d.data()['name'] as String?) ?? '',
          ),
        )
        .toList();
  }

  /// Finds the budget to open: the one this phone had open last time if it is
  /// still there, otherwise the first on the account.
  @override
  Future<String?> findHousehold() async {
    final uid = user?.uid;
    if (uid == null) return null;
    final list = await fetchBudgets();
    if (list.isEmpty) return null;
    store.setBudgetList(list);
    final remembered = store.selectedId;
    final pick = list.where((b) => b.id == remembered).firstOrNull ?? list.first;
    householdId = pick.id;
    return householdId;
  }

  /// Opens another budget: point the sync layer at it and pull it down.
  Future<void> open(String id) async {
    if (householdId == id) {
      await attach();
      return;
    }
    householdId = id;
    await attach();
  }

  @override
  Future<String> createHousehold() => createBudget(store.defaultBudgetName);

  /// A new budget, with the six default categories written to the household so
  /// the other phone sees the same starting point.
  Future<String> createBudget(String name) async {
    final uid = user!.uid;
    final doc = await _db.collection(kHouseholdCollection).add({
      'members': [uid],
      'name': name,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final seed = BudgetData.seeded(monthKey(DateTime.now()));
    for (final c in seed.categories) {
      try {
        await doc.collection('categories').doc(c.id).set(_catMap(c));
      } catch (err) {
        debugPrint('seed category failed: $err');
      }
    }
    householdId = doc.id;
    return doc.id;
  }

  Future<void> renameBudget(String id, String name) async {
    try {
      await _db.collection(kHouseholdCollection).doc(id).update({'name': name});
    } catch (err) {
      debugPrint('rename budget failed: $err');
    }
  }

  /// Leaves a budget: it stops appearing for this account. Other budgets are
  /// untouched, and anyone else still in it keeps it.
  Future<void> leaveBudget(String id) async {
    final uid = user?.uid;
    if (uid == null) return;
    try {
      await _db.collection(kHouseholdCollection).doc(id).update({
        'members': FieldValue.arrayRemove([uid]),
      });
    } catch (err) {
      debugPrint('leave budget failed: $err');
    }
    if (householdId == id) {
      _stopListening();
      householdId = null;
    }
  }

  /// Joins an existing budget with the code the other person shares.
  ///
  /// The rules only accept a membership write that adds exactly one person, so
  /// joining a budget this account is already in changes nothing and is
  /// refused. That case is not an error: it is confirmed by reading the budget.
  @override
  Future<void> joinHousehold(String code) async {
    final id = code.trim();
    final ref = _db.collection(kHouseholdCollection).doc(id);
    final uid = user!.uid;
    try {
      await ref.update({
        'members': FieldValue.arrayUnion([uid]),
      });
    } catch (err) {
      final snap = await ref.get();
      final members = (snap.data()?['members'] as List?) ?? const [];
      if (!members.contains(uid)) rethrow;
    }
    householdId = id;
  }

  @override
  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  @override
  Future<void> signUp(String email, String password) async {
    await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  @override
  Future<void> signOut() async {
    _stopListening();
    householdId = null;
    await _auth.signOut();
  }

  void _stopListening() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  /// Pulls the household down into the local store, then follows it.
  @override
  Future<void> attach() async {
    if (householdId == null) return;
    _stopListening();
    await store.ensureBudget(householdId!);
    final data = store.data;

    // The household decides when a period starts. Adopt it before pulling the
    // months, so this phone buckets the same days as the other one.
    try {
      final house = await _house.get();
      final remoteDay = (house.data()?['periodStartDay'] as num?)?.toInt();
      if (remoteDay != null) await store.adoptPeriodStartDay(remoteDay);
      final remoteSaving = (house.data()?['savingDefault'] as num?)?.toDouble();
      if (remoteSaving != null && remoteSaving != data.savingDefault) {
        data.savingDefault = remoteSaving;
        store.notifyExternalChange();
      }
    } catch (err) {
      debugPrint('period start day read failed: $err');
    }

    // Categories.
    final cats = await _house.collection('categories').get();
    for (final doc in cats.docs) {
      final j = doc.data();
      final existing = data.categories.where((c) => c.id == doc.id).firstOrNull;
      if (existing == null) {
        data.categories.add(
          Category(
            id: doc.id,
            name: j['name'] as String? ?? '',
            base: (j['base'] as num?)?.toDouble() ?? 0,
            archived: j['archived'] as bool? ?? false,
            seeded: j['seeded'] as bool? ?? false,
          ),
        );
      } else {
        existing
          ..name = j['name'] as String? ?? existing.name
          ..base = (j['base'] as num?)?.toDouble() ?? existing.base
          ..archived = j['archived'] as bool? ?? existing.archived
          ..seeded = j['seeded'] as bool? ?? existing.seeded;
      }
    }

    // Months and their expenses.
    final months = await _house.collection('months').get();
    for (final m in months.docs) {
      final monthData = data.monthFor(m.id);
      final salary = (m.data()['salary'] as num?)?.toDouble();
      if (salary != null) monthData.salary = salary;
      final saving = (m.data()['saving'] as num?)?.toDouble();
      if (saving != null) monthData.saving = saving;
      final splitDocs = await m.reference.collection('splits').get();
      for (final sp in splitDocs.docs) {
        final raw = (sp.data()['items'] as List?) ?? const [];
        if (raw.isEmpty) continue;
        monthData.splits[sp.id] = raw
            .map((i) => Item.fromJson(Map<String, dynamic>.from(i as Map)))
            .toList();
      }
      final exps = await m.reference.collection('expenses').get();
      for (final e in exps.docs) {
        final j = e.data();
        if (_hasExpenseId(e.id)) continue;
        monthData.expenses.add(
          Expense(
            id: e.id,
            categoryId: j['cat'] as String? ?? '',
            amount: (j['amount'] as num?)?.toDouble() ?? 0,
            date: (j['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
            note: j['note'] as String? ?? '',
            by: j['by'] as String? ?? '',
          ),
        );
      }
    }

    store.notifyExternalChange();
    await _pushLocalOnly();
    _listen();
    try {
      final list = await fetchBudgets();
      if (list.isNotEmpty) store.setBudgetList(list);
    } catch (err) {
      debugPrint('budget list refresh failed: $err');
    }
  }

  /// Anything that exists on this phone but not in the cloud yet goes up.
  /// The rule for what moves lives in migration.dart so it can be tested with
  /// seeded data, and it never deletes anything locally.
  Future<void> _pushLocalOnly() async {
    await migrateLocalIntoHousehold(store.data, _FirestoreWriter(this));
  }

  void _listen() {
    _subs.add(
      _house.snapshots().listen((snap) async {
        final data = snap.data();
        final members = (data?['members'] as List?) ?? const [];
        if (!members.contains(user?.uid)) {
          // Removed from the household on the other side.
          householdId = null;
          _stopListening();
          return;
        }
        // The other phone changed when a period starts: adopt it and pull
        // again, so both phones count the same days.
        final remoteDay = (data?['periodStartDay'] as num?)?.toInt();
        if (remoteDay == null || _adoptingPeriod) return;
        if (clampStartDay(remoteDay) == store.periodStartDay) return;
        _adoptingPeriod = true;
        try {
          await store.adoptPeriodStartDay(remoteDay);
          await attach();
        } catch (err) {
          debugPrint('adopting the period start day failed: $err');
        } finally {
          _adoptingPeriod = false;
        }
      }),
    );
    _subs.add(
      _house.collection('categories').snapshots().listen((snap) {
        if (_applyingRemote) return;
        _applyingRemote = true;
        for (final doc in snap.docs) {
          final j = doc.data();
          final existing = store.data.categories
              .where((c) => c.id == doc.id)
              .firstOrNull;
          if (existing == null) {
            store.data.categories.add(
              Category(
                id: doc.id,
                name: j['name'] as String? ?? '',
                base: (j['base'] as num?)?.toDouble() ?? 0,
                archived: j['archived'] as bool? ?? false,
                seeded: j['seeded'] as bool? ?? false,
              ),
            );
          } else {
            existing
              ..name = j['name'] as String? ?? existing.name
              ..base = (j['base'] as num?)?.toDouble() ?? existing.base
              ..archived = j['archived'] as bool? ?? existing.archived;
          }
        }
        store.notifyExternalChange();
        _applyingRemote = false;
      }),
    );
    for (final key in store.data.months.keys) {
      _subs.add(
        _house.collection('months').doc(key).collection('splits').snapshots().listen(
          (snap) {
            final monthData = store.data.monthFor(key);
            for (final doc in snap.docs) {
              final raw = (doc.data()['items'] as List?) ?? const [];
              monthData.splits[doc.id] = raw
                  .map((i) => Item.fromJson(Map<String, dynamic>.from(i as Map)))
                  .toList();
            }
            store.notifyExternalChange();
          },
        ),
      );
      _subs.add(
        _house.collection('months').doc(key).collection('expenses').snapshots().listen(
          (snap) {
            if (_applyingRemote) return;
            _applyingRemote = true;
            final monthData = store.data.monthFor(key);
            for (final doc in snap.docs) {
              if (_hasExpenseId(doc.id)) continue;
              final j = doc.data();
              monthData.expenses.add(
                Expense(
                  id: doc.id,
                  categoryId: j['cat'] as String? ?? '',
                  amount: (j['amount'] as num?)?.toDouble() ?? 0,
                  date: (j['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
                  note: j['note'] as String? ?? '',
                  by: j['by'] as String? ?? '',
                ),
              );
            }
            store.notifyExternalChange();
            _applyingRemote = false;
          },
        ),
      );
    }
  }

  Map<String, dynamic> _catMap(Category c) => {
    'name': c.name,
    'base': c.base,
    'archived': c.archived,
    'seeded': c.seeded,
  };

  Map<String, dynamic> _expMap(Expense e) => {
    'cat': e.categoryId,
    'amount': e.amount,
    'date': Timestamp.fromDate(e.date),
    'note': e.note,
    'by': e.by,
    'byName': _auth.currentUser?.email ?? '',
  };

  /// Called after a local change so the household sees it. Firestore queues
  /// these while offline and sends them when the connection returns, so an
  /// expense added in a tunnel is not lost.
  Future<void> pushExpense(String month, Expense e) async {
    if (!isLinked) return;
    try {
      await _house
          .collection('months')
          .doc(month)
          .collection('expenses')
          .doc(e.id)
          .set(_expMap(e));
    } catch (err) {
      debugPrint('push expense failed: $err');
    }
  }

  Future<void> pushCategory(Category c) async {
    if (!isLinked) return;
    try {
      await _house.collection('categories').doc(c.id).set(_catMap(c), SetOptions(merge: true));
    } catch (err) {
      debugPrint('push category failed: $err');
    }
  }

  /// The named lines for one category in one month.
  Future<void> pushSplit(String month, String categoryId, List<Item> items) async {
    if (!isLinked) return;
    final ref = _house.collection('months').doc(month).collection('splits').doc(categoryId);
    try {
      if (items.isEmpty) {
        await ref.delete();
      } else {
        await ref.set({
          'items': items
              .map((i) => {'id': i.id, 'name': i.name, 'amount': i.amount})
              .toList(),
        });
      }
    } catch (err) {
      debugPrint('push split failed: $err');
    }
  }

  /// What he sets aside out of the salary for one period.
  Future<void> pushSaving(String month, double amount) async {
    if (!isLinked) return;
    try {
      await _house.collection('months').doc(month).set({
        'saving': amount,
      }, SetOptions(merge: true));
      await _house.set({'savingDefault': amount}, SetOptions(merge: true));
    } catch (err) {
      debugPrint('push saving failed: $err');
    }
  }

  Future<void> pushSalary(String month, double salary) async {
    if (!isLinked) return;
    try {
      await _house.collection('months').doc(month).set({
        'salary': salary,
      }, SetOptions(merge: true));
    } catch (err) {
      debugPrint('push salary failed: $err');
    }
  }

  /// The day a period starts on is a household setting: both phones have to
  /// count the same days or they would file the same expense in different
  /// periods.
  Future<void> pushPeriodStartDay(int day) async {
    if (!isLinked) return;
    try {
      await _house.set({'periodStartDay': day}, SetOptions(merge: true));
    } catch (err) {
      debugPrint('push period start day failed: $err');
    }
  }

  /// Mirrors a re-bucket in the household: everything that moved to a new
  /// period is written there and removed from the old one.
  Future<void> applyMoves(Rekey moves) async {
    if (!isLinked) return;
    for (final m in moves.salaries) {
      try {
        await _house
            .collection('months')
            .doc(m.to)
            .set({'salary': m.amount}, SetOptions(merge: true));
        if (!store.data.months.containsKey(m.from)) {
          await _house
              .collection('months')
              .doc(m.from)
              .set({'salary': FieldValue.delete()}, SetOptions(merge: true));
        }
      } catch (err) {
        debugPrint('move salary failed: $err');
      }
    }
    for (final m in moves.splits) {
      try {
        await _house
            .collection('months')
            .doc(m.to)
            .collection('splits')
            .doc(m.categoryId)
            .set({
              'items': m.items
                  .map((i) => {'id': i.id, 'name': i.name, 'amount': i.amount})
                  .toList(),
            });
        await _house
            .collection('months')
            .doc(m.from)
            .collection('splits')
            .doc(m.categoryId)
            .delete();
      } catch (err) {
        debugPrint('move split failed: $err');
      }
    }
    for (final m in moves.expenses) {
      try {
        await _house
            .collection('months')
            .doc(m.to)
            .collection('expenses')
            .doc(m.expense.id)
            .set(_expMap(m.expense));
        await _house
            .collection('months')
            .doc(m.from)
            .collection('expenses')
            .doc(m.expense.id)
            .delete();
      } catch (err) {
        debugPrint('move expense failed: $err');
      }
    }
  }
}


/// The Firestore side of [RemoteWriter].
class _FirestoreWriter implements RemoteWriter {
  _FirestoreWriter(this._sync);

  final Sync _sync;

  @override
  Future<Set<String>> categoryIds() async {
    final snap = await _sync._house.collection('categories').get();
    return snap.docs.map((d) => d.id).toSet();
  }

  @override
  Future<void> putCategory(Category category) async {
    await _sync._house
        .collection('categories')
        .doc(category.id)
        .set(_sync._catMap(category), SetOptions(merge: true));
  }

  @override
  Future<void> putSalary(String month, double salary) async {
    await _sync._house.collection('months').doc(month).set({
      'salary': salary,
    }, SetOptions(merge: true));
  }

  @override
  Future<void> putExpense(String month, Expense expense) async {
    await _sync._house
        .collection('months')
        .doc(month)
        .collection('expenses')
        .doc(expense.id)
        .set(_sync._expMap(expense), SetOptions(merge: true));
  }
}
