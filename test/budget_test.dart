import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/model.dart';

void main() {
  test('seeded budget has the six Arabic categories at zero', () {
    final d = BudgetData.seeded('2026-12');
    expect(d.categories.length, 6);
    expect(d.categories.map((c) => c.name).toList(),
        ['أكل', 'مواصلات', 'فواتير', 'إيجار', 'شخصي', 'طوارئ']);
    expect(d.categories.every((c) => c.base == 0), isTrue);
  });

  test('first month carries nothing', () {
    final d = BudgetData.seeded('2026-12');
    d.categories.first.base = 1000;
    final view = computeMonth(d, '2026-12');
    expect(view.rows.first.carried, 0);
    expect(view.rows.first.available, 1000);
    expect(view.isFirstMonth, isTrue);
  });

  test('surplus carries into the same category next month', () {
    final d = BudgetData.seeded('2026-11');
    d.categories.first.base = 1000;
    d.monthFor('2026-11').expenses.add(Expense(
        id: 'a', categoryId: d.categories.first.id, amount: 600,
        date: DateTime(2026, 11, 5)));
    final nov = computeMonth(d, '2026-11');
    expect(nov.rows.first.remaining, 400);
    final dec = computeMonth(d, '2026-12');
    expect(dec.rows.first.carried, 400);
    expect(dec.rows.first.available, 1400);
    expect(dec.rows.first.remaining, 1400);
    // the base is never rewritten by the rollover
    expect(d.categories.first.base, 1000);
  });

  test('deficit subtracts from the same category next month', () {
    final d = BudgetData.seeded('2026-11');
    d.categories.first.base = 1000;
    d.monthFor('2026-11').expenses.add(Expense(
        id: 'a', categoryId: d.categories.first.id, amount: 1300,
        date: DateTime(2026, 11, 5)));
    final dec = computeMonth(d, '2026-12');
    expect(dec.rows.first.carried, -300);
    expect(dec.rows.first.available, 700);
    expect(dec.rows.first.overspent, isFalse);
    expect(dec.rows.first.remaining, 700);
  });

  test('carry accumulates across several months', () {
    final d = BudgetData.seeded('2026-09');
    final id = d.categories.first.id;
    d.categories.first.base = 1000;
    d.monthFor('2026-09').expenses
        .add(Expense(id: 'a', categoryId: id, amount: 900, date: DateTime(2026, 9, 3)));
    d.monthFor('2026-10').expenses
        .add(Expense(id: 'b', categoryId: id, amount: 1500, date: DateTime(2026, 10, 3)));
    d.monthFor('2026-11').expenses
        .add(Expense(id: 'c', categoryId: id, amount: 400, date: DateTime(2026, 11, 3)));
    // Sep left 100 -> Oct available 1100, spent 1500 -> left -400
    // Nov available 600, spent 400 -> left 200
    final nov = computeMonth(d, '2026-11');
    expect(nov.rows.first.carried, -400);
    expect(nov.rows.first.remaining, 200);
    final dec = computeMonth(d, '2026-12');
    expect(dec.rows.first.carried, 200);
  });

  test('salary is inherited by later months until changed', () {
    final d = BudgetData.seeded('2026-11');
    d.monthFor('2026-11').salary = 18000;
    expect(computeMonth(d, '2026-12').salary, 18000);
    d.monthFor('2026-12').salary = 20000;
    expect(computeMonth(d, '2027-01').salary, 20000);
    expect(computeMonth(d, '2026-11').salary, 18000);
  });

  test('an archived category stops appearing but keeps its history', () {
    final d = BudgetData.seeded('2026-11');
    d.categories.first.base = 500;
    d.monthFor('2026-11').expenses.add(Expense(
        id: 'a', categoryId: d.categories.first.id, amount: 200,
        date: DateTime(2026, 11, 5)));
    d.categories.first.archived = true;
    final dec = computeMonth(d, '2026-12');
    expect(dec.rows.any((r) => r.category.id == d.categories.first.id), isFalse);
    expect(d.monthFor('2026-11').expenses.length, 1);
  });

  test('amounts format with thousands separators', () {
    expect(formatAmount(0), '0');
    expect(formatAmount(1234), '1,234');
    expect(formatAmount(-1500), '-1,500');
    expect(formatAmount(1234567), '1,234,567');
    expect(formatAmount(12.5), '12.50');
  });

  test('month keys shift across year boundaries', () {
    expect(shiftMonth('2026-12', 1), '2027-01');
    expect(shiftMonth('2027-01', -1), '2026-12');
    expect(monthKey(DateTime(2026, 3, 9)), '2026-03');
  });

  test('budget survives a round trip through json', () {
    final d = BudgetData.seeded('2026-11');
    d.categories.first.base = 700;
    d.monthFor('2026-11').salary = 9000;
    d.monthFor('2026-11').expenses.add(Expense(
        id: 'a', categoryId: d.categories.first.id, amount: 250,
        date: DateTime(2026, 11, 5), note: 'بقالة'));
    final again = BudgetData.fromJson(d.toJson());
    expect(again.categories.first.base, 700);
    expect(again.monthFor('2026-11').expenses.first.note, 'بقالة');
    expect(computeMonth(again, '2026-12').rows.first.carried, 450);
  });
}
