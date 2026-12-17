import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/model.dart';

void main() {
  test('the set-aside never touches the salary or the categories', () {
    final d = BudgetData.seeded('2026-11');
    d.categories.first.base = 1000;
    d.monthFor('2026-11').salary = 5000;
    final before = computeMonth(d, '2026-11');

    d.savingDefault = 700;
    final after = computeMonth(d, '2026-11');

    expect(after.salary, before.salary);
    expect(after.unallocated, before.unallocated);
    expect(after.rows.first.available, before.rows.first.available);
    expect(after.rows.first.remaining, before.rows.first.remaining);
    expect(after.saving, 700);
  });

  test('it adds up month after month, including this one', () {
    final d = BudgetData.seeded('2026-11');
    d.savingDefault = 700;
    expect(computeMonth(d, '2026-11').savingTotal, 700);
    expect(computeMonth(d, '2026-12').savingTotal, 1400);
    expect(computeMonth(d, '2027-01').savingTotal, 2100);
    // It is a total of what he put away, not a running balance of a category.
    expect(computeMonth(d, '2027-01').rows.first.carried, 0);
  });

  test('an amount set for one period applies from there on, and the past keeps '
      'what was true then', () {
    final d = BudgetData.seeded('2026-11');
    d.savingDefault = 500;
    d.monthFor('2026-12').saving = 900;

    expect(computeMonth(d, '2026-11').saving, 500);
    expect(computeMonth(d, '2026-12').saving, 900);
    expect(computeMonth(d, '2027-01').saving, 900, reason: 'stands until changed');
    expect(computeMonth(d, '2026-11').savingTotal, 500);
    expect(computeMonth(d, '2026-12').savingTotal, 1400);
    expect(computeMonth(d, '2027-01').savingTotal, 2300);
  });

  test('clearing it stops the total growing', () {
    final d = BudgetData.seeded('2026-11');
    d.savingDefault = 500;
    d.monthFor('2026-12').saving = 0;
    expect(computeMonth(d, '2026-12').saving, 0);
    expect(computeMonth(d, '2026-12').savingTotal, 500);
    expect(computeMonth(d, '2027-01').savingTotal, 500);
  });

  test('nothing set aside reads as zero, not as a hole', () {
    final d = BudgetData.seeded('2026-11');
    final v = computeMonth(d, '2026-11');
    expect(v.saving, 0);
    expect(v.savingTotal, 0);
  });

  test('the amount survives a save and reload', () {
    final d = BudgetData.seeded('2026-11');
    d.savingDefault = 750;
    d.monthFor('2026-11').saving = 750;
    final back = BudgetData.fromJson(
      jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>,
    );
    expect(back.savingDefault, 750);
    expect(back.monthFor('2026-11').saving, 750);
    expect(computeMonth(back, '2026-12').savingTotal, 1500);
  });
}
