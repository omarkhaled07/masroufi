import 'model.dart';

/// The write side of the shared budget. Kept behind an interface so the
/// migration can be tested with seeded data and no network.
abstract class RemoteWriter {
  Future<Set<String>> categoryIds();
  Future<void> putCategory(Category category);
  Future<void> putSalary(String month, double salary);
  Future<void> putExpense(String month, Expense expense);
}

class MigrationResult {
  const MigrationResult({
    required this.categoriesPushed,
    required this.expensesPushed,
    required this.salariesPushed,
    required this.categoriesKeptRemote,
  });

  final int categoriesPushed;
  final int expensesPushed;
  final int salariesPushed;
  final int categoriesKeptRemote;
}

/// Moves what is on the phone into a household without ever dropping it.
///
/// Expenses are pushed by their own id, so nothing is lost or overwritten.
/// A category that already exists in the household is left alone: the household
/// is the shared truth for the six seeded categories, and two phones pushing
/// different names for "food" would otherwise fight. Nothing is ever deleted
/// locally by this step.
Future<MigrationResult> migrateLocalIntoHousehold(
  BudgetData data,
  RemoteWriter remote,
) async {
  var categoriesPushed = 0;
  var expensesPushed = 0;
  var salariesPushed = 0;
  var keptRemote = 0;

  final remoteCategories = await remote.categoryIds();
  for (final category in data.categories) {
    if (remoteCategories.contains(category.id)) {
      keptRemote++;
      continue;
    }
    await remote.putCategory(category);
    categoriesPushed++;
  }

  for (final entry in data.months.entries) {
    final month = entry.key;
    final monthData = entry.value;
    if (monthData.salary != null) {
      await remote.putSalary(month, monthData.salary!);
      salariesPushed++;
    }
    for (final expense in monthData.expenses) {
      await remote.putExpense(month, expense);
      expensesPushed++;
    }
  }

  return MigrationResult(
    categoriesPushed: categoriesPushed,
    expensesPushed: expensesPushed,
    salariesPushed: salariesPushed,
    categoriesKeptRemote: keptRemote,
  );
}
