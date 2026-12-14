import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';

import 'model.dart';
import 'strings.dart';
import 'sync.dart';

/// Owns the budget document. Everything is held in memory and written to a
/// single JSON file through the platform channel, so the app never needs a
/// network or an account.
class Store extends ChangeNotifier {
  Store();

  static const MethodChannel channel = MethodChannel(
    'com.omarkhaled.masroufi/store',
  );
  static const MethodChannel _channel = channel;

  BudgetData? _data;
  bool _loading = true;

  /// Set once the app knows which household this phone belongs to.
  Sync? sync;

  /// The household code to show in settings. Read from the sync layer in the
  /// real app, set directly by the design previews.
  String? get householdCode => sync?.householdId ?? previewHouseholdCode;
  String? previewHouseholdCode;

  /// Lets the sync layer refresh the UI when the other person changes something.
  void notifyExternalChange() => notifyListeners();

  bool get loading => _loading;

  /// Sample data for the design previews; never used by the shipped app.
  factory Store.preview({String? householdCode, int startDay = 1}) {
    final s = Store();
    s._data = s._sampleData();
    if (startDay > 1) s._data!.applyPeriodStartDay(startDay);
    s._loading = false;
    s.previewHouseholdCode = householdCode;
    return s;
  }
  BudgetData get data => _data!;

  Future<void> load() async {
    String? raw;
    if (!kIsWeb) {
      try {
        raw = await _channel.invokeMethod<String>('load');
      } catch (e) {
        debugPrint('load failed: $e');
      }
    }
    if (raw != null && raw.isNotEmpty) {
      try {
        _data = BudgetData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('stored budget unreadable: $e');
        _data = null;
      }
    }
    _data ??= kIsWeb
        ? _sampleData()
        : BudgetData.seeded(monthKey(DateTime.now()));
    _loading = false;
    notifyListeners();
  }

  Future<void> _persist() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('save', jsonEncode(_data!.toJson()));
    } catch (e) {
      debugPrint('save failed: $e');
    }
  }

  MonthView viewFor(String key) => computeMonth(_data!, key);

  /// The day a budget period starts on, 1 being the calendar month.
  int get periodStartDay => _data?.periodStartDay ?? 1;

  /// The period a date belongs to, under the household's start day.
  String keyFor(DateTime d) => periodKeyFor(d, periodStartDay);

  /// The period today falls in.
  String get currentKey => keyFor(DateTime.now());

  /// Persists without touching the network, for the sync layer.
  Future<void> save() => _persist();

  /// Changes the period start day: re-buckets this phone, then moves the same
  /// things in the household so both phones count the same days.
  Future<void> setPeriodStartDay(int day) async {
    if (_data == null) return;
    final target = clampStartDay(day);
    if (target == _data!.periodStartDay) return;
    final moves = _data!.applyPeriodStartDay(target);
    notifyListeners();
    await _persist();
    await sync?.pushPeriodStartDay(_data!.periodStartDay);
    if (moves.isNotEmpty) await sync?.applyMoves(moves);
    // The listeners were following the old periods; pick up the new ones.
    await sync?.attach();
  }

  /// Adopts the household's start day without pushing it back.
  Future<void> adoptPeriodStartDay(int day) async {
    if (_data == null) return;
    if (clampStartDay(day) == _data!.periodStartDay) return;
    _data!.applyPeriodStartDay(day);
    notifyListeners();
    await _persist();
  }

  Future<void> addExpense({
    required String categoryId,
    required double amount,
    required DateTime date,
    String note = '',
    String by = '',
    String? itemId,
  }) async {
    final key = keyFor(date);
    final expense = Expense(
      id: newId(),
      categoryId: categoryId,
      amount: amount,
      date: date,
      note: note,
      by: by,
      itemId: itemId,
    );
    _data!.monthFor(key).expenses.add(expense);
    notifyListeners();
    await _persist();
    await sync?.pushExpense(key, expense);
  }

  Future<void> deleteExpense(String monthKeyValue, String expenseId) async {
    final m = _data!.months[monthKeyValue];
    if (m == null) return;
    m.expenses.removeWhere((e) => e.id == expenseId);
    notifyListeners();
    await _persist();
  }

  /// Replaces the named lines for one category in one month.
  Future<void> saveSplit(
    String monthKeyValue,
    String categoryId,
    List<Item> items,
  ) async {
    final month = _data!.monthFor(monthKeyValue);
    if (items.isEmpty) {
      month.splits.remove(categoryId);
    } else {
      month.splits[categoryId] = items;
    }
    notifyListeners();
    await _persist();
    await sync?.pushSplit(monthKeyValue, categoryId, items);
  }

  /// Copies last month's lines for this category, keeping their ids so each
  /// line keeps its own history.
  Future<void> copySplitFromPrevious(
    String monthKeyValue,
    String categoryId,
  ) async {
    final previous = _data!.months[shiftMonth(monthKeyValue, -1)];
    final items = previous?.splits[categoryId];
    if (items == null || items.isEmpty) return;
    await saveSplit(
      monthKeyValue,
      categoryId,
      items.map((i) => Item(id: i.id, name: i.name, amount: i.amount)).toList(),
    );
  }

  Future<void> setSalary(String monthKeyValue, double amount) async {
    _data!.monthFor(monthKeyValue).salary = amount;
    _data!.salaryDefault = amount;
    notifyListeners();
    await _persist();
    await sync?.pushSalary(monthKeyValue, amount);
  }

  Future<void> saveCategory({
    String? id,
    required String name,
    required double base,
    bool keepSeed = false,
  }) async {
    late Category saved;
    if (id == null) {
      saved = Category(id: newId(), name: name, base: base);
      _data!.categories.add(saved);
    } else {
      final c = _data!.categories.firstWhere((c) => c.id == id);
      c.name = name;
      if (!keepSeed) c.seeded = false;
      c.base = base;
      saved = c;
    }
    notifyListeners();
    await _persist();
    await sync?.pushCategory(saved);
  }

  Future<void> archiveCategory(String id) async {
    final c = _data!.categories.firstWhere((c) => c.id == id);
    c.archived = true;
    notifyListeners();
    await _persist();
    await sync?.pushCategory(c);
  }

  /// Pushes what the home-screen widget should show. The widget is native and
  /// cannot read Dart memory, so it renders this snapshot from a file.
  Future<void> pushWidget(MonthView view, S s) async {
    if (kIsWeb) return;
    final rows = view.rows.take(6).map((r) {
      return {
        'n': categoryName(r.category, s),
        'v': '${formatAmount(r.remaining)} ${s.currency()}',
        'o': r.overspent ? 1 : 0,
      };
    }).toList();
    final payload = {
      'rtl': s.isArabic ? 1 : 0,
      'title': s.t('appName'),
      'month': s.periodLabel(view.key, periodStartDay),
      'totalLabel': s.t('remaining'),
      'total': '${formatAmount(view.remaining)} ${s.currency()}',
      'totalOver': view.remaining < 0 ? 1 : 0,
      'more': view.rows.length > 6 ? view.rows.length - 6 : 0,
      'rows': rows,
    };
    try {
      await _channel.invokeMethod('updateWidget', jsonEncode(payload));
    } catch (e) {
      debugPrint('widget update failed: $e');
    }
  }

  /// Sample data for the web preview build only; never reached on the phone.
  BudgetData _sampleData() {
    final now = DateTime.now();
    final key = monthKey(now);
    final prev = shiftMonth(key, -1);
    final d = BudgetData.seeded(shiftMonth(key, -1));
    final byId = {for (final c in d.categories) c.id: c};
    byId['food']!.base = 4000;
    byId['transport']!.base = 1500;
    byId['bills']!.base = 2200;
    byId['rent']!.base = 6000;
    byId['personal']!.base = 1200;
    byId['emergency']!.base = 800;
    d.salaryDefault = 18500;
    d.monthFor(prev).salary = 18500;
    d.monthFor(key).salary = 18500;
    d.monthFor(prev).expenses.addAll([
      Expense(
        id: 'p1',
        categoryId: 'food',
        amount: 3620,
        date: monthStart(prev).add(const Duration(days: 20)),
        note: 'سوبر ماركت',
      ),
      Expense(
        id: 'p2',
        categoryId: 'bills',
        amount: 2540,
        date: monthStart(prev).add(const Duration(days: 18)),
        note: 'كهربا',
      ),
      Expense(
        id: 'p3',
        categoryId: 'transport',
        amount: 900,
        date: monthStart(prev).add(const Duration(days: 22)),
      ),
    ]);
    d.monthFor(key).splits['bills'] = [
      Item(id: 'b-net', name: 'نت', amount: 900),
      Item(id: 'b-power', name: 'كهربا', amount: 700),
      Item(id: 'b-gas', name: 'غاز', amount: 400),
    ];
    d.monthFor(key).expenses.addAll([
      Expense(
        id: 'e1',
        categoryId: 'food',
        amount: 1250,
        date: now.subtract(const Duration(days: 1)),
        note: 'بقالة',
        by: 'عمر',
      ),
      Expense(
        id: 'e2',
        categoryId: 'transport',
        amount: 180,
        date: now,
        note: 'أوبر',
        by: 'سارة',
      ),
      Expense(
        id: 'e3',
        categoryId: 'bills',
        amount: 640,
        date: now.subtract(const Duration(days: 2)),
        note: 'نت',
        by: 'عمر',
        itemId: 'b-net',
      ),
    ]);
    return d;
  }
}
