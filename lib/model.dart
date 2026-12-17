import 'dart:math' as math;

/// Month keys are "YYYY-MM" so they sort and compare as strings.
String monthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

String monthKeyOf(int year, int month) =>
    '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

DateTime monthStart(String key) {
  final parts = key.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

String shiftMonth(String key, int delta) {
  final d = monthStart(key);
  return monthKey(DateTime(d.year, d.month + delta));
}

/// The day of the month a period starts on. Clamped to 1..28 so every month
/// has that day: a start day of 30 would have no 30th in February.
int clampStartDay(int day) => day < 1 ? 1 : (day > 28 ? 28 : day);

/// The period a date belongs to, as the "YYYY-MM" key of the month the period
/// starts in. A start day of 1 is the plain calendar month. A start day of 25
/// means the period runs from the 25th to the 24th of the next month, and the
/// period starting on 25 Dec 2025 is keyed "2025-12".
String periodKeyFor(DateTime d, int startDay) {
  final day = clampStartDay(startDay);
  if (day <= 1 || d.day >= day) return monthKey(d);
  return monthKey(DateTime(d.year, d.month - 1));
}

/// The first day of the period [key].
DateTime periodStartDate(String key, int startDay) {
  final m = monthStart(key);
  return DateTime(m.year, m.month, clampStartDay(startDay));
}

/// The last day of the period [key], the day before the next period starts.
DateTime periodEndDate(String key, int startDay) {
  final start = periodStartDate(key, startDay);
  final next = DateTime(start.year, start.month + 1, start.day);
  return next.subtract(const Duration(days: 1));
}

/// True when [d] falls inside the period [key].
bool inPeriod(DateTime d, String key, int startDay) =>
    periodKeyFor(d, startDay) == key;

/// One expense that has to move to another period when the start day changes.
class ExpenseMove {
  ExpenseMove({required this.from, required this.to, required this.expense});
  final String from;
  final String to;
  final Expense expense;
}

/// One category's named lines moving to another period.
class SplitMove {
  SplitMove({
    required this.from,
    required this.to,
    required this.categoryId,
    required this.items,
  });
  final String from;
  final String to;
  final String categoryId;
  final List<Item> items;
}

/// A period's salary moving with it.
class SalaryMove {
  SalaryMove({required this.from, required this.to, required this.amount});
  final String from;
  final String to;
  final double amount;
}

/// Everything that moved, so the shared household can be moved to match.
class Rekey {
  Rekey({
    this.expenses = const [],
    this.splits = const [],
    this.salaries = const [],
  });
  final List<ExpenseMove> expenses;
  final List<SplitMove> splits;
  final List<SalaryMove> salaries;

  bool get isEmpty => expenses.isEmpty && splits.isEmpty && salaries.isEmpty;

  bool get isNotEmpty => !isEmpty;
}

class Category {
  Category({
    required this.id,
    required this.name,
    required this.base,
    this.archived = false,
    this.seeded = false,
  });

  String id;
  String name;

  /// The monthly amount he set. This is never changed by a rollover.
  double base;
  bool archived;

  /// True while the name is still the one the app seeded, so it can follow the
  /// phone's language. Any name he types is his own and never translated.
  bool seeded;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'base': base,
    'archived': archived,
    'seeded': seeded,
  };

  static Category fromJson(Map<String, dynamic> j) => Category(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    base: (j['base'] as num?)?.toDouble() ?? 0,
    archived: j['archived'] as bool? ?? false,
    seeded: j['seeded'] as bool? ?? false,
  );
}

/// A named line inside a category for one month: "internet 200".
class Item {
  Item({required this.id, required this.name, required this.amount});

  String id;
  String name;
  double amount;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'amount': amount};

  static Item fromJson(Map<String, dynamic> j) => Item(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
  );
}

class Expense {
  Expense({
    required this.id,
    required this.categoryId,
    required this.amount,
    required this.date,
    this.note = '',
    this.by = '',
    this.itemId,
  });

  String id;
  String categoryId;

  /// The item inside the category this was spent on, or null for the category
  /// itself.
  String? itemId;
  double amount;
  DateTime date;
  String note;

  /// Who added it. Empty until the shared budget is wired up.
  String by;

  Map<String, dynamic> toJson() => {
    'id': id,
    'cat': categoryId,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
    'by': by,
    'item': itemId,
  };

  static Expense fromJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String,
    categoryId: j['cat'] as String,
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
    note: j['note'] as String? ?? '',
    by: j['by'] as String? ?? '',
    itemId: j['item'] as String?,
  );
}

class MonthData {
  MonthData({
    this.salary,
    this.saving,
    List<Expense>? expenses,
    Map<String, List<Item>>? splits,
  }) : expenses = expenses ?? <Expense>[],
       splits = splits ?? <String, List<Item>>{};

  double? salary;

  /// What he put aside out of the salary this period. Null means "whatever the
  /// standing amount is"; zero means he cleared it for this period.
  double? saving;
  List<Expense> expenses;

  /// Category id -> the named lines it was split into this month.
  Map<String, List<Item>> splits;

  Map<String, dynamic> toJson() => {
    'salary': salary,
    'saving': saving,
    'expenses': expenses.map((e) => e.toJson()).toList(),
    'splits': splits.map((k, v) => MapEntry(k, v.map((i) => i.toJson()).toList())),
  };

  static MonthData fromJson(Map<String, dynamic> j) {
    final splits = <String, List<Item>>{};
    final raw = (j['splits'] as Map?) ?? const {};
    raw.forEach((k, v) {
      splits[k as String] = ((v as List?) ?? const [])
          .map((i) => Item.fromJson(i as Map<String, dynamic>))
          .toList();
    });
    return MonthData(
      salary: (j['salary'] as num?)?.toDouble(),
      saving: (j['saving'] as num?)?.toDouble(),
      expenses: ((j['expenses'] as List?) ?? const [])
          .map((e) => Expense.fromJson(e as Map<String, dynamic>))
          .toList(),
      splits: splits,
    );
  }
}

class BudgetData {
  BudgetData({
    this.version = 1,
    required this.startMonth,
    this.salaryDefault = 0,
    this.savingDefault = 0,
    this.periodStartDay = 1,
    List<Category>? categories,
    Map<String, MonthData>? months,
  }) : categories = categories ?? <Category>[],
       months = months ?? <String, MonthData>{};

  int version;
  String startMonth;
  double salaryDefault;

  /// The standing amount he puts aside every period, until he changes it.
  /// This money is never part of the categories and never carried by them.
  double savingDefault;

  /// The day of the month a budget period starts on. 1 is the calendar month,
  /// which is what the app did before he could pick a day.
  int periodStartDay;
  List<Category> categories;
  Map<String, MonthData> months;

  static BudgetData seeded(String start) => BudgetData(
    startMonth: start,
    categories: [
      Category(id: 'food', name: 'أكل', base: 0, seeded: true),
      Category(id: 'transport', name: 'مواصلات', base: 0, seeded: true),
      Category(id: 'bills', name: 'فواتير', base: 0, seeded: true),
      Category(id: 'rent', name: 'إيجار', base: 0, seeded: true),
      Category(id: 'personal', name: 'شخصي', base: 0, seeded: true),
      Category(id: 'emergency', name: 'طوارئ', base: 0, seeded: true),
    ],
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'startMonth': startMonth,
    'salaryDefault': salaryDefault,
    'savingDefault': savingDefault,
    'periodStartDay': periodStartDay,
    'categories': categories.map((c) => c.toJson()).toList(),
    'months': months.map((k, v) => MapEntry(k, v.toJson())),
  };

  static BudgetData fromJson(Map<String, dynamic> j) {
    final months = <String, MonthData>{};
    final rawMonths = (j['months'] as Map?) ?? const {};
    rawMonths.forEach((k, v) {
      months[k as String] = MonthData.fromJson(v as Map<String, dynamic>);
    });
    return BudgetData(
      version: j['version'] as int? ?? 1,
      startMonth: j['startMonth'] as String? ?? monthKey(DateTime.now()),
      salaryDefault: (j['salaryDefault'] as num?)?.toDouble() ?? 0,
      savingDefault: (j['savingDefault'] as num?)?.toDouble() ?? 0,
      periodStartDay: clampStartDay(
        (j['periodStartDay'] as num?)?.toInt() ?? 1,
      ),
      categories: ((j['categories'] as List?) ?? const [])
          .map((c) => Category.fromJson(c as Map<String, dynamic>))
          .toList(),
      months: months,
    );
  }

  MonthData monthFor(String key) => months.putIfAbsent(key, () => MonthData());

  double spentIn(String key, String categoryId) {
    final m = months[key];
    if (m == null) return 0;
    var sum = 0.0;
    for (final e in m.expenses) {
      if (e.categoryId == categoryId) sum += e.amount;
    }
    return sum;
  }

  /// The salary that applies to [key]: the most recent one set on or before
  /// that month, falling back to the stored default.
  double salaryFor(String key) {
    double? best;
    String? bestKey;
    months.forEach((k, v) {
      if (v.salary == null) return;
      if (k.compareTo(key) > 0) return;
      if (bestKey == null || k.compareTo(bestKey!) > 0) {
        bestKey = k;
        best = v.salary;
      }
    });
    return best ?? salaryDefault;
  }

  /// What he puts aside for [key]: the amount set on that period if he set one,
  /// otherwise the most recent amount set on or before it, otherwise the
  /// standing amount.
  double savingFor(String key) {
    final m = months[key];
    if (m != null && m.saving != null) return m.saving!;
    double? best;
    String? bestKey;
    months.forEach((k, v) {
      if (v.saving == null) return;
      if (k.compareTo(key) > 0) return;
      if (bestKey == null || k.compareTo(bestKey!) > 0) {
        bestKey = k;
        best = v.saving;
      }
    });
    return best ?? savingDefault;
  }

  /// Everything he has set aside from the first period up to [key], including
  /// it. Derived, never stored, so changing an amount later never rewrites the
  /// past.
  double savingTotalFor(String key) {
    if (startMonth.compareTo(key) > 0) return 0;
    var total = 0.0;
    var cursor = startMonth;
    var steps = 0;
    while (cursor.compareTo(key) <= 0 && steps < 600) {
      total += savingFor(cursor);
      cursor = shiftMonth(cursor, 1);
      steps++;
    }
    return total;
  }

  /// Re-buckets the whole budget when the period start day changes: every
  /// expense moves to the period its own date falls in, and each period's
  /// salary and item splits move to the period that month now starts.
  /// Nothing is dropped; two old buckets landing on one new key merge.
  /// Returns what moved so the shared household can be moved to match.
  Rekey applyPeriodStartDay(int newDay) {
    final day = clampStartDay(newDay);
    final oldDay = periodStartDay;
    if (day == oldDay) return Rekey();

    final out = <String, MonthData>{};
    final expenses = <ExpenseMove>[];
    final splits = <SplitMove>[];
    final salaries = <SalaryMove>[];

    final keys = months.keys.toList()..sort();
    for (final key in keys) {
      final m = months[key]!;
      final target = periodKeyFor(periodStartDate(key, oldDay), day);
      final bucket = out.putIfAbsent(target, () => MonthData());
      if (m.salary != null && bucket.salary == null) {
        bucket.salary = m.salary;
        if (target != key) {
          salaries.add(SalaryMove(from: key, to: target, amount: m.salary!));
        }
      }
      m.splits.forEach((catId, items) {
        if (bucket.splits.containsKey(catId)) return;
        bucket.splits[catId] = List<Item>.from(items);
        if (target != key) {
          splits.add(
            SplitMove(
              from: key,
              to: target,
              categoryId: catId,
              items: bucket.splits[catId]!,
            ),
          );
        }
      });
      for (final e in m.expenses) {
        final k = periodKeyFor(e.date, day);
        out.putIfAbsent(k, () => MonthData()).expenses.add(e);
        if (k != key) expenses.add(ExpenseMove(from: key, to: k, expense: e));
      }
    }

    months = out;
    startMonth = periodKeyFor(periodStartDate(startMonth, oldDay), day);
    periodStartDay = day;
    return Rekey(expenses: expenses, splits: splits, salaries: salaries);
  }
}

/// One named line inside a category, with what it has spent and what it was
/// left with last month. The carried figure is for information only: money
/// rolls over at category level, never twice.
class ItemRow {
  ItemRow({required this.item, required this.spent, required this.carried});

  final Item item;
  final double spent;
  final double carried;

  double get amount => item.amount;
  double get left => item.amount - spent;
  bool get overspent => left < 0;
}

class CategoryRow {
  CategoryRow({
    required this.category,
    required this.base,
    required this.carried,
    required this.spent,
    this.items = const [],
  });

  final Category category;
  final double base;

  /// The named lines this category was split into this month.
  final List<ItemRow> items;

  /// Last month's leftover for this category: positive adds, negative subtracts.
  final double carried;
  final double spent;

  double get available => base + carried;
  double get remaining => available - spent;
  bool get overspent => remaining < 0;

  bool get hasItems => items.isNotEmpty;

  /// What the named lines add up to.
  double get itemsAllocated =>
      items.fold(0.0, (sum, i) => sum + i.amount);

  /// What is not spoken for by a line. Negative means the split overruns the
  /// category, and the screen shows it in red rather than allowing it quietly.
  double get unallocated => available - itemsAllocated;
  bool get overAllocated => unallocated < 0;

  double get itemsSpent => items.fold(0.0, (sum, i) => sum + i.spent);

  /// Spending on the category that was not tagged to a line.
  double get untaggedSpent => spent - itemsSpent;
}

class MonthView {
  MonthView({
    required this.key,
    required this.salary,
    required this.saving,
    required this.savingTotal,
    required this.rows,
    required this.expenses,
    required this.isFirstMonth,
  });

  final String key;
  final double salary;

  /// What he put away this period. Recorded, never subtracted from anything.
  final double saving;

  /// Everything set aside so far, up to and including this period.
  final double savingTotal;

  final List<CategoryRow> rows;
  final List<Expense> expenses;
  final bool isFirstMonth;

  double get allocated =>
      rows.fold(0.0, (sum, r) => sum + (r.available > 0 ? r.available : 0));

  double get spent => rows.fold(0.0, (sum, r) => sum + r.spent);

  double get remaining => rows.fold(0.0, (sum, r) => sum + r.remaining);

  /// What is left of the salary once the category budgets are set aside. The
  /// set-aside never enters this: it is tracked on its own.
  double get unallocated => salary - allocated;
}

/// Rolls every month forward from the first month so the carried figure for
/// [key] is derived, never stored, and a base amount is never rewritten.
MonthView computeMonth(BudgetData data, String key) {
  final active = data.categories.where((c) => !c.archived).toList();
  final carry = <String, double>{for (final c in data.categories) c.id: 0.0};

  var cursor = data.startMonth;
  if (cursor.compareTo(key) > 0) {
    return MonthView(
      key: key,
      salary: data.salaryFor(key),
      saving: data.savingFor(key),
      savingTotal: data.savingTotalFor(key),
      rows: const [],
      expenses: const [],
      isFirstMonth: true,
    );
  }

  // Guard against a corrupt start month running away.
  var steps = 0;
  while (cursor.compareTo(key) < 0 && steps < 600) {
    for (final c in data.categories) {
      final spent = data.spentIn(cursor, c.id);
      carry[c.id] = (carry[c.id] ?? 0) + c.base - spent;
    }
    cursor = shiftMonth(cursor, 1);
    steps++;
  }

  final previousKey = shiftMonth(key, -1);
  final previous = data.months[previousKey];

  List<ItemRow> itemRowsFor(Category c) {
    final items = data.months[key]?.splits[c.id] ?? const <Item>[];
    if (items.isEmpty) return const [];
    return items.map((item) {
      var spent = 0.0;
      for (final e in data.months[key]?.expenses ?? const <Expense>[]) {
        if (e.categoryId == c.id && e.itemId == item.id) spent += e.amount;
      }
      // What this same line was left with last month, shown for information.
      var carried = 0.0;
      final previousItem = previous?.splits[c.id]
          ?.where((i) => i.id == item.id)
          .firstOrNull;
      if (previousItem != null) {
        var previousSpent = 0.0;
        for (final e in previous?.expenses ?? const <Expense>[]) {
          if (e.categoryId == c.id && e.itemId == item.id) {
            previousSpent += e.amount;
          }
        }
        carried = previousItem.amount - previousSpent;
      }
      return ItemRow(item: item, spent: spent, carried: carried);
    }).toList();
  }

  final rows = active
      .map(
        (c) => CategoryRow(
          category: c,
          base: c.base,
          carried: carry[c.id] ?? 0,
          spent: data.spentIn(key, c.id),
          items: itemRowsFor(c),
        ),
      )
      .toList();

  final monthExpenses = [...(data.months[key]?.expenses ?? const <Expense>[])]
    ..sort((a, b) => b.date.compareTo(a.date));

  return MonthView(
    key: key,
    salary: data.salaryFor(key),
    saving: data.savingFor(key),
    savingTotal: data.savingTotalFor(key),
    rows: rows,
    expenses: monthExpenses,
    isFirstMonth: cursor == data.startMonth,
  );
}

String formatAmount(double v) {
  final negative = v < 0;
  final abs = v.abs();
  final hasFraction = (abs - abs.roundToDouble()).abs() > 0.004;
  final text = hasFraction ? abs.toStringAsFixed(2) : abs.round().toString();
  final parts = text.split('.');
  final digits = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final out = parts.length > 1 ? '${buf.toString()}.${parts[1]}' : buf.toString();
  return negative ? '-$out' : out;
}

String newId() {
  final r = math.Random();
  return '${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(9999)}';
}
