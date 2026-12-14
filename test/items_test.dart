import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/model.dart';

BudgetData withBills() {
  final d = BudgetData.seeded('2026-12');
  d.categories.first.base = 1000; // أكل
  d.monthFor('2026-12').splits[d.categories.first.id] = [
    Item(id: 'i1', name: 'نت', amount: 200),
    Item(id: 'i2', name: 'كهربا', amount: 100),
    Item(id: 'i3', name: 'غاز', amount: 200),
  ];
  return d;
}

void main() {
  test('items add up and the rest shows as unallocated', () {
    final d = withBills();
    final row = computeMonth(d, '2026-12').rows.first;
    expect(row.itemsAllocated, 500);
    expect(row.unallocated, 500);
    expect(row.overAllocated, isFalse);
    expect(row.hasItems, isTrue);
  });

  test('a split larger than the category is flagged, not allowed quietly', () {
    final d = withBills();
    d.monthFor('2026-12').splits[d.categories.first.id] = [
      Item(id: 'i1', name: 'إيجار', amount: 1400),
    ];
    final row = computeMonth(d, '2026-12').rows.first;
    expect(row.unallocated, -400);
    expect(row.overAllocated, isTrue);
  });

  test('item spending rolls into the category without double counting', () {
    final d = withBills();
    d.monthFor('2026-12').expenses.addAll([
      Expense(id: 'e1', categoryId: d.categories.first.id, amount: 150,
          date: DateTime(2026, 12, 3), itemId: 'i1'),
      Expense(id: 'e2', categoryId: d.categories.first.id, amount: 40,
          date: DateTime(2026, 12, 4), itemId: 'i2'),
      Expense(id: 'e3', categoryId: d.categories.first.id, amount: 60,
          date: DateTime(2026, 12, 5)),
    ]);
    final row = computeMonth(d, '2026-12').rows.first;
    expect(row.spent, 250);
    expect(row.remaining, 750);
    expect(row.itemsSpent, 190);
    expect(row.untaggedSpent, 60);
    final internet = row.items.firstWhere((i) => i.item.id == 'i1');
    expect(internet.spent, 150);
    expect(internet.left, 50);
  });

  test('item carry is shown but money still rolls at category level', () {
    final d = withBills();
    d.monthFor('2026-12').expenses.add(
      Expense(id: 'e1', categoryId: d.categories.first.id, amount: 150,
          date: DateTime(2026, 12, 3), itemId: 'i1'),
    );
    // December: base 1000, spent 150, so 850 carries into January.
    d.monthFor('2027-01').splits[d.categories.first.id] = [
      Item(id: 'i1', name: 'نت', amount: 200),
    ];
    final jan = computeMonth(d, '2027-01').rows.first;
    expect(jan.carried, 850);
    expect(jan.available, 1850);
    // The line shows what it had left last month, for information.
    expect(jan.items.first.carried, 50);
    // ... and the category total is not the sum of the lines' carry.
    expect(jan.remaining, 1850);
  });

  test('splits and item tags survive a json round trip', () {
    final d = withBills();
    d.monthFor('2026-12').expenses.add(
      Expense(id: 'e1', categoryId: d.categories.first.id, amount: 150,
          date: DateTime(2026, 12, 3), itemId: 'i1'),
    );
    final again = BudgetData.fromJson(d.toJson());
    expect(again.monthFor('2026-12').splits[d.categories.first.id]!.length, 3);
    expect(again.monthFor('2026-12').expenses.first.itemId, 'i1');
    expect(computeMonth(again, '2026-12').rows.first.itemsAllocated, 500);
  });
}
