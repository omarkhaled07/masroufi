import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';

import 'model.dart';
import 'strings.dart';
import 'sync.dart';

/// Which language the app shows: 'system', 'ar' or 'en'. Lives outside the
/// budget data because it is a per-phone display choice, not something he
/// shares with anyone.
final ValueNotifier<String> languageMode = ValueNotifier<String>('system');

/// Owns the budget document. Everything is held in memory and written to a
/// single JSON file through the platform channel, so the app never needs a
/// network or an account.
class Store extends ChangeNotifier {
  Store();

  static const MethodChannel channel = MethodChannel(
    'com.omarkhaled.masroufi/store',
  );
  static const MethodChannel _channel = channel;

  /// Every budget this phone holds, keyed by the household id it syncs with.
  final Map<String, BudgetData> _budgets = {};

  /// The order and names of the budgets on the account, as the household says.
  final List<String> _order = [];
  final Map<String, String> _names = {};

  /// Which budget is open. Per device: two phones on one account can look at
  /// different budgets without fighting over a shared "current".
  String? _selected;

  /// The data of the open budget. Same object as _budgets[_selected].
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
    final data = s._sampleData();
    if (startDay > 1) data.applyPeriodStartDay(startDay);
    s._budgets['preview'] = data;
    s._order.addAll(['preview', 'preview2']);
    s._names['preview'] = 'بيتنا';
    s._names['preview2'] = 'شخصي';
    final second = s._sampleData();
    s._budgets['preview2'] = second;
    s._selected = 'preview';
    s._data = data;
    s._loading = false;
    s.previewHouseholdCode = householdCode;
    return s;
  }

  BudgetData get data => _data!;

  /// One budget the account holds.
  List<BudgetInfo> get budgets => _order
      .map((id) => BudgetInfo(id: id, name: _names[id] ?? ''))
      .toList();

  /// The open budget's id, or null before the account is known.
  String? get selectedId => _selected;

  String get selectedName => _names[_selected] ?? '';

  /// The local key the app uses before it knows which household it belongs to.
  /// Whatever was stored by the single-budget builds lands here and is adopted
  /// by the real budget on the first attach, so no data is lost on upgrade.
  static const String localKey = 'local';

  Future<void> load() async {
    String? raw;
    if (!kIsWeb) {
      try {
        raw = await _channel.invokeMethod<String>('load');
      } catch (e) {
        debugPrint('load failed: $e');
      }
    }
    loadFromJson(raw);
  }

  /// Reads the stored file. Split out so the upgrade from the single-budget
  /// file can be tested without the platform channel.
  @visibleForTesting
  void loadFromJson(String? raw) {
    _budgets.clear();
    _order.clear();
    _names.clear();
    _selected = null;
    _data = null;
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['budgets'] is Map) {
          _readV2(j);
        } else {
          // A single-budget build wrote this file. Keep it exactly as it is
          // and let the first attach put it under the household it belongs to.
          _budgets[localKey] = BudgetData.fromJson(j);
          _selected = localKey;
        }
      } catch (e) {
        debugPrint('stored budget unreadable: $e');
      }
    }
    if (_budgets.isEmpty) {
      _budgets[localKey] = kIsWeb
          ? _sampleData()
          : BudgetData.seeded(monthKey(DateTime.now()));
      _selected = localKey;
    }
    // Anything held locally shows up in the list even before the account
    // answers, so the switcher is never empty.
    for (final id in _budgets.keys) {
      if (_order.contains(id)) continue;
      _order.add(id);
      _names.putIfAbsent(id, () => '');
    }
    if (_selected == null || !_budgets.containsKey(_selected)) {
      _selected = _order.first;
    }
    _data = _budgets[_selected ?? _budgets.keys.first];
    _loading = false;
    notifyListeners();
  }

  void _readV2(Map<String, dynamic> j) {
    final raw = (j['budgets'] as Map).cast<String, dynamic>();
    raw.forEach((id, value) {
      try {
        _budgets[id] = BudgetData.fromJson(
          Map<String, dynamic>.from(value as Map),
        );
      } catch (e) {
        debugPrint('budget $id unreadable: $e');
      }
    });
    final names = (j['names'] as Map?)?.cast<String, dynamic>() ?? const {};
    final order = (j['order'] as List?) ?? _budgets.keys.toList();
    for (final id in order) {
      final key = id as String;
      if (!_budgets.containsKey(key)) continue;
      _order.add(key);
      _names[key] = (names[key] as String?) ?? '';
    }
    _budgets.forEach((id, _) {
      if (!_order.contains(id)) {
        _order.add(id);
        _names.putIfAbsent(id, () => '');
      }
    });
    final lang = j['lang'] as String?;
    if (lang == 'ar' || lang == 'en' || lang == 'system') {
      languageMode.value = lang!;
    }
    final sel = j['selected'] as String?;
    _selected = (sel != null && _budgets.containsKey(sel))
        ? sel
        : (_order.isEmpty ? null : _order.first);
  }

  Future<void> _persist() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('save', jsonEncode(_toJson()));
    } catch (e) {
      debugPrint('save failed: $e');
    }
  }

  /// The stored file, for the round-trip test.
  @visibleForTesting
  Map<String, dynamic> toJsonForTest() => _toJson();

  Map<String, dynamic> _toJson() => {
    'version': 2,
    'lang': languageMode.value,
    'selected': _selected,
    'order': _order,
    'names': _names,
    'budgets': _budgets.map((id, b) => MapEntry(id, b.toJson())),
  };

  /// Makes sure a budget exists locally and points the store at it. Called by
  /// the sync layer when it attaches to a household.
  Future<void> ensureBudget(String id, {String? name}) async {
    if (_budgets.containsKey(localKey) && id != localKey) {
      // The data from before this account was known belongs to this budget.
      final carried = _budgets.remove(localKey)!;
      _budgets[id] = carried;
      final wasSelected = _selected == localKey;
      _order.remove(localKey);
      _names.remove(localKey);
      if (wasSelected) _selected = id;
    }
    _budgets.putIfAbsent(
      id,
      () => BudgetData.seeded(monthKey(DateTime.now())),
    );
    if (name != null && name.isNotEmpty) _names[id] = name;
    _names.putIfAbsent(id, () => '');
    if (!_order.contains(id)) _order.add(id);
    _data = _budgets[_selected ?? id] ?? _budgets[id];
    if (_selected == null) _selected = id;
    if (_selected == id) _data = _budgets[id];
  }

  /// Replaces the account's budget list with what the household says.
  void setBudgetList(List<BudgetInfo> items) {
    if (items.isEmpty) return;
    final ids = items.map((b) => b.id).toList();
    for (final b in items) {
      _names[b.id] = b.name;
      _budgets.putIfAbsent(
        b.id,
        () => BudgetData.seeded(monthKey(DateTime.now())),
      );
    }
    _order
      ..clear()
      ..addAll(ids);
    if (_selected == null || !_order.contains(_selected)) {
      _selected = _order.first;
    }
    _data = _budgets[_selected];
    notifyListeners();
    _persist();
  }

  /// Opens another budget. Its data is pulled from the household by the sync
  /// layer straight after, so the screen never shows another budget's numbers.
  Future<void> switchBudget(String id) async {
    if (id == _selected) return;
    _budgets.putIfAbsent(
      id,
      () => BudgetData.seeded(monthKey(DateTime.now())),
    );
    _selected = id;
    _data = _budgets[id];
    notifyListeners();
    await _persist();
    await sync?.open(id);
  }

  /// A new, empty budget: the six default categories and nothing else.
  Future<void> createBudget(String name) async {
    final id = await sync?.createBudget(name);
    if (id == null || id.isEmpty) return;
    _budgets[id] = BudgetData.seeded(monthKey(DateTime.now()));
    _names[id] = name;
    if (!_order.contains(id)) _order.add(id);
    _selected = id;
    _data = _budgets[id];
    notifyListeners();
    await _persist();
    await sync?.open(id);
  }

  /// Joins a budget by its code, the way the gate does for the first one.
  Future<bool> joinBudget(String code) async {
    final id = code.trim();
    if (id.isEmpty || sync == null) return false;
    try {
      await sync!.joinHousehold(id);
    } catch (e) {
      debugPrint('join failed: $e');
      return false;
    }
    _budgets.putIfAbsent(
      id,
      () => BudgetData.seeded(monthKey(DateTime.now())),
    );
    _names.putIfAbsent(id, () => '');
    if (!_order.contains(id)) _order.add(id);
    _selected = id;
    _data = _budgets[id];
    notifyListeners();
    await _persist();
    await sync?.open(id);
    return true;
  }

  Future<void> renameBudget(String id, String name) async {
    _names[id] = name;
    notifyListeners();
    await _persist();
    await sync?.renameBudget(id, name);
  }

  /// Drops a budget from this account. Its data on the phone goes, the other
  /// budgets are untouched, and nothing is deleted for anyone else who is in
  /// that budget.
  Future<void> deleteBudget(String id) async {
    if (_order.length <= 1) return;
    final wasSelected = _selected == id;
    await sync?.leaveBudget(id);
    _budgets.remove(id);
    _names.remove(id);
    _order.remove(id);
    if (wasSelected) {
      _selected = _order.first;
      _data = _budgets[_selected];
      notifyListeners();
      await _persist();
      await sync?.open(_selected!);
      return;
    }
    notifyListeners();
    await _persist();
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

  /// True when the app is showing Arabic right now.
  bool get isArabicUi {
    final mode = languageMode.value;
    if (mode == 'ar') return true;
    if (mode == 'en') return false;
    return PlatformDispatcher.instance.locale.languageCode != 'en';
  }

  /// What a new budget is called in the language on screen.
  String get defaultBudgetName => defaultBudgetNameFor(
    mode: languageMode.value,
    phoneIsEnglish: PlatformDispatcher.instance.locale.languageCode == 'en',
  );

  /// Changes the app's language for this phone only.
  Future<void> setLanguage(String mode) async {
    if (mode != 'ar' && mode != 'en' && mode != 'system') return;
    languageMode.value = mode;
    notifyListeners();
    await _persist();
  }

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

  /// Sets what he puts aside out of the salary for one period, and remembers it
  /// as the standing amount for the periods after it. Zero clears it.
  Future<void> setSaving(String monthKeyValue, double amount) async {
    final month = _data!.monthFor(monthKeyValue);
    month.saving = amount;
    _data!.savingDefault = amount;
    notifyListeners();
    await _persist();
    await sync?.pushSaving(monthKeyValue, amount);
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
      'month': [
        if (selectedName.isNotEmpty) selectedName,
        s.periodLabel(view.key, periodStartDay),
      ].join(' · '),
      'totalLabel': s.t('remaining'),
      'saving': '${s.t('saving')} ${formatAmount(view.saving)} ${s.currency()}',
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

/// One budget on the account: the household id and the name shown in the
/// switcher.
class BudgetInfo {
  BudgetInfo({required this.id, required this.name});
  final String id;
  final String name;
}
