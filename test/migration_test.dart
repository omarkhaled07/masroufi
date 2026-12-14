import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/migration.dart';
import 'package:masroufi/model.dart';

/// In-memory stand-in for the household, so the migration can be exercised
/// with seeded data and no network or device.
class FakeRemote implements RemoteWriter {
  FakeRemote({Set<String>? categories}) : categoryIdSet = categories ?? {};

  final Set<String> categoryIdSet;
  final Map<String, Map<String, dynamic>> categories = {};
  final Map<String, Map<String, dynamic>> expenses = {};
  final Map<String, double> salaries = {};

  @override
  Future<Set<String>> categoryIds() async => categoryIdSet;

  @override
  Future<void> putCategory(Category category) async {
    categories[category.id] = {
      'name': category.name,
      'base': category.base,
      'archived': category.archived,
      'seeded': category.seeded,
    };
  }

  @override
  Future<void> putSalary(String month, double salary) async {
    salaries[month] = salary;
  }

  @override
  Future<void> putExpense(String month, Expense expense) async {
    expenses['$month/${expense.id}'] = {
      'cat': expense.categoryId,
      'amount': expense.amount,
      'note': expense.note,
    };
  }
}

BudgetData seededLocal() {
  final d = BudgetData.seeded('2026-11');
  d.categories[0].name = 'أكل البيت'; // he renamed one
  d.categories[0].base = 4000;
  d.categories[1].base = 1500;
  d.monthFor('2026-11').salary = 18500;
  d.monthFor('2026-11').expenses.add(
    Expense(
      id: 'local-1',
      categoryId: d.categories[0].id,
      amount: 620,
      date: DateTime(2026, 11, 4),
      note: 'سوبر ماركت',
    ),
  );
  d.monthFor('2026-11').expenses.add(
    Expense(
      id: 'local-2',
      categoryId: d.categories[1].id,
      amount: 90,
      date: DateTime(2026, 11, 6),
    ),
  );
  d.monthFor('2026-12').salary = 18500;
  d.monthFor('2026-12').expenses.add(
    Expense(
      id: 'local-3',
      categoryId: d.categories[0].id,
      amount: 310,
      date: DateTime(2026, 12, 2),
      note: 'بقالة',
    ),
  );
  return d;
}

void main() {
  test('a new household receives every local category and expense', () async {
    final data = seededLocal();
    final remote = FakeRemote();

    final result = await migrateLocalIntoHousehold(data, remote);

    expect(result.categoriesPushed, 6);
    expect(result.expensesPushed, 3);
    expect(result.salariesPushed, 2);
    expect(result.categoriesKeptRemote, 0);

    expect(remote.categories['food']!['name'], 'أكل البيت');
    expect(remote.categories['food']!['base'], 4000);
    expect(remote.expenses.containsKey('2026-11/local-1'), isTrue);
    expect(remote.expenses['2026-12/local-3']!['note'], 'بقالة');
    expect(remote.salaries['2026-11'], 18500);
  });

  test('the local budget is untouched by the migration', () async {
    final data = seededLocal();
    final before = data.toJson();
    await migrateLocalIntoHousehold(data, FakeRemote());
    expect(data.toJson(), before);
    expect(data.monthFor('2026-11').expenses.length, 2);
  });

  test('joining an existing household keeps its categories, keeps his expenses',
      () async {
    final data = seededLocal();
    // The household already has all six seeded categories, with its own names.
    final remote = FakeRemote(
      categories: {'food', 'transport', 'bills', 'rent', 'personal', 'emergency'},
    );

    final result = await migrateLocalIntoHousehold(data, remote);

    expect(result.categoriesPushed, 0);
    expect(result.categoriesKeptRemote, 6);
    expect(remote.categories, isEmpty);
    // His expenses still travel, by their own ids, so nothing is lost.
    expect(result.expensesPushed, 3);
    expect(remote.expenses.containsKey('2026-11/local-2'), isTrue);
  });

  test('migrating twice does not duplicate or drop anything', () async {
    final data = seededLocal();
    final remote = FakeRemote();
    await migrateLocalIntoHousehold(data, remote);
    final firstExpenseCount = remote.expenses.length;
    await migrateLocalIntoHousehold(data, remote);
    expect(remote.expenses.length, firstExpenseCount);
    expect(data.months['2026-11']!.expenses.length, 2);
  });
}
