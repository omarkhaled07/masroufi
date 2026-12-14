import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/model.dart';
import 'package:masroufi/strings.dart';

void main() {
  test('a start day of 1 keeps the calendar month', () {
    expect(periodKeyFor(DateTime(2025, 12, 1), 1), '2025-12');
    expect(periodKeyFor(DateTime(2025, 12, 31), 1), '2025-12');
    expect(periodStartDate('2025-12', 1), DateTime(2025, 12, 1));
    expect(periodEndDate('2025-12', 1), DateTime(2025, 12, 31));
  });

  test('the 25th starts a period that ends on the 24th', () {
    expect(periodKeyFor(DateTime(2025, 12, 25), 25), '2025-12');
    expect(periodKeyFor(DateTime(2026, 1, 24), 25), '2025-12');
    expect(periodKeyFor(DateTime(2025, 12, 24), 25), '2025-11');
    expect(periodKeyFor(DateTime(2026, 1, 25), 25), '2026-01');
    expect(periodStartDate('2025-12', 25), DateTime(2025, 12, 25));
    expect(periodEndDate('2025-12', 25), DateTime(2026, 1, 24));
  });

  test('February is safe because the start day stops at 28', () {
    expect(clampStartDay(31), 28);
    expect(clampStartDay(0), 1);
    expect(periodEndDate('2026-02', 28), DateTime(2026, 3, 27));
  });

  test('every expense lands in the period of its own date', () {
    final d = BudgetData.seeded('2025-11');
    d.categories.first.base = 1000;
    d.monthFor('2025-12').expenses.addAll([
      Expense(
        id: 'a',
        categoryId: 'food',
        amount: 100,
        date: DateTime(2025, 12, 24),
      ),
      Expense(
        id: 'b',
        categoryId: 'food',
        amount: 200,
        date: DateTime(2025, 12, 25),
      ),
    ]);

    final moves = d.applyPeriodStartDay(25);

    // 24 Dec now belongs to the period that started on 25 Nov.
    expect(d.months['2025-11']!.expenses.map((e) => e.id), contains('a'));
    expect(d.months['2025-12']!.expenses.map((e) => e.id), contains('b'));
    expect(
      moves.expenses.map((m) => '${m.from}>${m.to}:${m.expense.id}').toSet(),
      {'2025-12>2025-11:a'},
    );
    // Nothing is dropped or duplicated by the move.
    final total = d.months.values.fold<double>(
      0,
      (sum, m) => sum + m.expenses.fold<double>(0, (x, e) => x + e.amount),
    );
    expect(total, 300);
  });

  test('going back to the 1st puts the calendar month back', () {
    final d = BudgetData.seeded('2025-12');
    d.monthFor('2025-12').expenses.add(
      Expense(
        id: 'a',
        categoryId: 'food',
        amount: 100,
        date: DateTime(2025, 12, 10),
      ),
    );
    d.applyPeriodStartDay(25);
    expect(d.months['2025-11']!.expenses.single.id, 'a');
    d.applyPeriodStartDay(1);
    expect(d.months['2025-12']!.expenses.single.id, 'a');
  });

  test('carry follows the new period, not the calendar month', () {
    final d = BudgetData.seeded('2025-12')..periodStartDay = 25;
    d.categories.first.base = 1000;
    // 2025-12 is 25 Dec to 24 Jan.
    d.monthFor('2025-12').expenses.add(
      Expense(
        id: 'x',
        categoryId: 'food',
        amount: 400,
        date: DateTime(2026, 1, 10),
      ),
    );
    expect(computeMonth(d, '2025-12').rows.first.spent, 400);
    expect(computeMonth(d, '2026-01').rows.first.carried, 600);
  });

  test('items and what they spent stay in the same period', () {
    final d = BudgetData.seeded('2025-12')..periodStartDay = 25;
    d.categories.first.base = 1000;
    d.monthFor('2025-12').splits['food'] = [
      Item(id: 'i1', name: 'نت', amount: 300),
    ];
    d.monthFor('2025-12').expenses.add(
      Expense(
        id: 'x',
        categoryId: 'food',
        amount: 120,
        date: DateTime(2026, 1, 5),
        itemId: 'i1',
      ),
    );
    final row = computeMonth(d, '2025-12').rows.first;
    expect(row.items.single.spent, 120);
    expect(row.items.single.left, 180);
  });

  test('the label shows the real dates of the period', () {
    const ar = S(true);
    const en = S(false);
    expect(ar.periodLabel('2025-12', 1), 'ديسمبر 2025');
    expect(
      ar.periodLabel('2025-12', 25),
      '25 ديسمبر 2025 \u2013 24 يناير 2026',
    );
    expect(
      en.periodLabel('2025-12', 25),
      '25 December 2025 \u2013 24 January 2026',
    );
    expect(en.periodLabel('2025-06', 25), '25 June \u2013 24 July 2025');
  });

  test('the start day survives a save and reload', () {
    final d = BudgetData.seeded('2025-12')..periodStartDay = 25;
    final back = BudgetData.fromJson(
      jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>,
    );
    expect(back.periodStartDay, 25);
  });
}
