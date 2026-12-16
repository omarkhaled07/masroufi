import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/model.dart';
import 'package:masroufi/store.dart';

String legacyFile() {
  final d = BudgetData.seeded('2025-12');
  d.categories.first.base = 1000;
  d.monthFor('2025-12').expenses.add(
    Expense(
      id: 'old-1',
      categoryId: 'food',
      amount: 250,
      date: DateTime(2025, 12, 3),
      note: 'بقالة',
    ),
  );
  return jsonEncode(d.toJson());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a single-budget file is adopted by the household it belongs to', () {
    final store = Store()..loadFromJson(legacyFile());
    expect(store.budgets.length, 1);
    expect(store.selectedId, Store.localKey);

    store.ensureBudget('H1', name: 'بيتنا');

    expect(store.selectedId, 'H1');
    expect(store.budgets.single.id, 'H1');
    expect(store.budgets.single.name, 'بيتنا');
    // Nothing from the old file was lost on the way in.
    expect(store.data.categories.first.base, 1000);
    expect(store.data.monthFor('2025-12').expenses.single.id, 'old-1');
  });

  test('two budgets keep their own expenses and settings', () async {
    final store = Store()..loadFromJson(null);
    store.ensureBudget('H1', name: 'بيتنا');
    await store.addExpense(
      categoryId: 'food',
      amount: 100,
      date: DateTime.now(),
    );
    final homeKey = store.currentKey;

    store.ensureBudget('H2', name: 'شخصي');
    await store.switchBudget('H2');
    await store.addExpense(
      categoryId: 'food',
      amount: 40,
      date: DateTime.now(),
    );
    await store.setPeriodStartDay(25);

    // The personal budget is the one that changed.
    expect(store.selectedId, 'H2');
    expect(store.periodStartDay, 25);
    expect(store.viewFor(store.currentKey).spent, 40);

    await store.switchBudget('H1');
    expect(store.selectedId, 'H1');
    expect(store.periodStartDay, 1);
    expect(store.viewFor(homeKey).spent, 100);
    expect(store.budgets.map((b) => b.name).toList(), ['بيتنا', 'شخصي']);
  });

  test('both budgets and the open one survive a restart', () async {
    final store = Store()..loadFromJson(null);
    store.ensureBudget('H1', name: 'بيتنا');
    store.ensureBudget('H2', name: 'شخصي');
    await store.switchBudget('H2');
    store.setBudgetList([
      BudgetInfo(id: 'H1', name: 'بيتنا'),
      BudgetInfo(id: 'H2', name: 'شخصي'),
    ]);

    final again = Store()..loadFromJson(jsonEncode(store.toJsonForTest()));

    expect(again.budgets.map((b) => b.id).toList(), ['H1', 'H2']);
    expect(again.budgets.map((b) => b.name).toList(), ['بيتنا', 'شخصي']);
    expect(again.selectedId, 'H2');
  });

  test('deleting one budget leaves the others alone and the last one stays',
      () async {
    final store = Store()..loadFromJson(null);
    store.ensureBudget('H1', name: 'بيتنا');
    store.ensureBudget('H2', name: 'شخصي');
    store.ensureBudget('H3', name: 'سفر');
    await store.switchBudget('H2');

    await store.deleteBudget('H2');

    expect(store.budgets.map((b) => b.id).toList(), ['H1', 'H3']);
    expect(store.selectedId, 'H1');

    await store.deleteBudget('H3');
    await store.deleteBudget('H1');
    expect(store.budgets.length, 1, reason: 'the last budget cannot be removed');
  });
}
