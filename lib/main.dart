import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth_screen.dart';
import 'design.dart';
import 'firebase_config.dart';
import 'model.dart';
import 'store.dart';
import 'strings.dart';
import 'sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: kIsWeb ? firebaseWebOptions : firebaseOptions(),
  );
  runApp(const MasroufiApp());
}

class MasroufiApp extends StatelessWidget {
  const MasroufiApp({super.key, this.home});

  /// Test seam: lets the language switch be checked without Firebase.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    // Rebuilds the whole app the moment the language choice changes, so the
    // switch in Settings takes effect without a restart.
    return ValueListenableBuilder<String>(
      valueListenable: languageMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Masroufi',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        // A picked language is passed as an explicit locale. Changing only the
        // resolution callback below does not make Flutter resolve the locale
        // again, which is why the switch used to do nothing.
        locale: (mode == 'ar' || mode == 'en') ? Locale(mode) : null,
        localeResolutionCallback: (locale, supported) {
          // Lets a browser preview force a language with ?lang=en.
          final forced = Uri.base.queryParameters['lang'];
          if (forced == 'en' || forced == 'ar') return Locale(forced!);
          // Following the phone: English phones get English, everything else
          // gets Arabic, which is what the app has always done.
          if (locale?.languageCode == 'en') return const Locale('en');
          return const Locale('ar');
        },
        theme: ledger.theme(),
        home: home ?? const Root(),
      ),
    );
  }
}

/// Owns the store and the sync layer, and decides whether to show sign-in,
/// household setup, or the budget itself.
class Root extends StatefulWidget {
  const Root({super.key, this.sessionOverride});

  /// Test seam: lets the sign-in gate run without Firebase.
  final Session? sessionOverride;

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  late final Store _store;
  Sync? _sync;
  late final Session _session;
  bool _ready = false;
  bool _linked = false;

  @override
  void initState() {
    super.initState();
    _store = Store();
    // Only touch Firebase when the app runs for real; tests pass their own
    // session and must not need an initialised Firebase app.
    if (widget.sessionOverride == null) {
      _sync = Sync(_store);
      _store.sync = _sync;
    }
    _session = widget.sessionOverride ?? _sync!;
    _store.load().then((_) async {
      var linked = false;
      if (_session.signedIn) {
        try {
          linked = await _session.findHousehold() != null;
          // Finding the household is not enough: the data has to be pulled and
          // the live listeners started, or this phone shows only its own file.
          if (linked) await _session.attach();
        } catch (e) {
          debugPrint('household lookup failed: $e');
        }
      }
      if (!mounted) return;
      setState(() {
        _linked = linked;
        _ready = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_session.signedIn || !_linked) {
      return AuthGate(
        key: const ValueKey('gate'),
        store: _store,
        sync: _session,
        onLinked: () {
          if (mounted) setState(() => _linked = true);
        },
      );
    }
    return BudgetHome(key: const ValueKey('budget'), store: _store, sync: _sync);
  }
}

class BudgetHome extends StatefulWidget {
  const BudgetHome({super.key, required this.store, this.sync});

  final Store store;
  final Sync? sync;

  @override
  State<BudgetHome> createState() => _BudgetHomeState();
}

class _BudgetHomeState extends State<BudgetHome> {
  Store get _store => widget.store;
  late String _month;

  @override
  void initState() {
    super.initState();
    // The period today falls in, which is the calendar month until he picks
    // his own start day.
    _month = _store.currentKey;
    _store.addListener(() {
      if (!mounted) return;
      setState(() {});
      // Keeps the home-screen widget current, including when the other person
      // changes something and the sync layer refreshes the store.
      _syncWidget();
    });
    // Browser preview only: ?sheet=1 opens the quick-add sheet for review,
    // ?budgets=1 opens the budget switcher.
    if (kIsWeb && Uri.base.queryParameters['sheet'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openQuickAdd());
    }
    if (kIsWeb && Uri.base.queryParameters['budgets'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openBudgets());
    }
  }

  bool _pushedOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Localizations are only available from here, not from initState, so this
    // is where the widget gets its first snapshot.
    if (!_pushedOnce) {
      _pushedOnce = true;
      _syncWidget();
    }
  }

  void _syncWidget() {
    if (!mounted) return;
    try {
      _store.pushWidget(_store.viewFor(_month), S.of(context));
    } catch (e) {
      debugPrint('widget push failed: $e');
    }
  }

  Future<void> _changeMonth(int delta) async {
    setState(() => _month = shiftMonth(_month, delta));
    _syncWidget();
  }

  Future<void> _openQuickAdd() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddExpenseSheet(store: _store, month: _month),
    );
    if (added == true) _syncWidget();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isRtl = s.isArabic;

    if (_store.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final view = _store.viewFor(_month);
    final isCurrent = _month == _store.currentKey;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: InkWell(
          onTap: _openBudgets,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.t('appName'),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        _store.selectedName.isEmpty
                            ? s.t('budgets')
                            : _store.selectedName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.expand_more,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: s.t('categories'),
            icon: const Icon(Icons.category_outlined),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CategoriesScreen(store: _store, month: _month),
                ),
              );
              setState(() {});
              _syncWidget();
            },
          ),
          IconButton(
            tooltip: s.t('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              final startDayBefore = _store.periodStartDay;
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(store: _store, month: _month),
                ),
              );
              setState(() {
                // Changing when a period starts moves today into a different
                // period; show that one rather than an empty neighbour.
                if (_store.periodStartDay != startDayBefore) {
                  _month = _store.currentKey;
                }
              });
              _syncWidget();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: view.rows.isEmpty ? null : _openQuickAdd,
        icon: const Icon(Icons.add),
        label: Text(s.t('addExpense')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _MonthHeader(
            s: s,
            isRtl: isRtl,
            view: view,
            periodStartDay: _store.periodStartDay,
            isCurrent: isCurrent,
            onPrev: () => _changeMonth(-1),
            onNext: () => _changeMonth(1),
            onSalaryTap: () => _editSalary(context, s),
          ),
          const SizedBox(height: 10),
          _SavingCard(
            view: view,
            s: s,
            onTap: () => _editSaving(context, s),
          ),
          const SizedBox(height: 16),
          if (view.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(child: Text(s.t('noCategories'))),
            ),
          ...view.rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _CategoryCard(
                row: row,
                s: s,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CategoryScreen(
                        store: _store,
                        month: _month,
                        categoryId: row.category.id,
                      ),
                    ),
                  );
                  if (mounted) setState(() {});
                  _syncWidget();
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            s.t('expenses'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (view.expenses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  s.t('noExpenses'),
                  style: TextStyle(color: Theme.of(context).hintColor),
                ),
              ),
            )
          else
            ...view.expenses.map(
              (e) => _ExpenseTile(
                expense: e,
                s: s,
                categoryName: _nameFor(e.categoryId, s),
                onDelete: () async {
                  await _store.deleteExpense(_store.keyFor(e.date), e.id);
                  _syncWidget();
                },
              ),
            ),
        ],
      ),
    );
  }

  String _nameFor(String id, S s) {
    for (final c in _store.data.categories) {
      if (c.id == id) return categoryName(c, s);
    }
    return '';
  }

  Future<void> _openBudgets() async {
    final s = S.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final budgets = _store.budgets;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  s.t('budgets'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              for (final b in budgets)
                ListTile(
                  leading: Icon(
                    b.id == _store.selectedId
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                    size: 20,
                    color: b.id == _store.selectedId
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  title: Text(
                    b.name.isEmpty ? s.t('budgets') : b.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (v) async {
                      Navigator.pop(ctx);
                      if (v == 'rename') await _renameBudget(b);
                      if (v == 'delete') await _deleteBudget(b);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text(s.t('renameBudget')),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        enabled: budgets.length > 1,
                        child: Text(s.t('deleteBudget')),
                      ),
                    ],
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _store.switchBudget(b.id);
                    if (!mounted) return;
                    setState(() => _month = _store.currentKey);
                    _syncWidget();
                  },
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(s.t('newBudget')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _newBudget();
                },
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: Text(s.t('joinBudget')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _joinBudget();
                },
              ),
            ],
            ),
          ),
        );
      },
    );
  }

  Future<String?> _askName(String title, {String initial = ''}) async {
    final s = S.of(context);
    final controller = TextEditingController(text: initial);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: s.t('budgetName'),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return null;
    return name;
  }

  Future<void> _newBudget() async {
    final name = await _askName(
      S.of(context).t('newBudget'),
      initial: _store.defaultBudgetName,
    );
    if (name == null) return;
    await _store.createBudget(name);
    if (!mounted) return;
    setState(() => _month = _store.currentKey);
    _syncWidget();
  }

  Future<void> _renameBudget(BudgetInfo b) async {
    final name = await _askName(S.of(context).t('renameBudget'), initial: b.name);
    if (name == null) return;
    await _store.renameBudget(b.id, name);
    if (mounted) setState(() {});
  }

  Future<void> _deleteBudget(BudgetInfo b) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('deleteBudget')),
        content: Text(s.t('deleteBudgetBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _store.deleteBudget(b.id);
    if (!mounted) return;
    setState(() => _month = _store.currentKey);
    _syncWidget();
  }

  Future<void> _joinBudget() async {
    final s = S.of(context);
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('joinBudget')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.t('joinBudgetBody')),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.t('joinCode'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(s.t('join')),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty) return;
    final ok = await _store.joinBudget(code);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('badCode'))));
      return;
    }
    setState(() => _month = _store.currentKey);
    _syncWidget();
  }

  Future<void> _editSaving(BuildContext context, S s) async {
    final view = _store.viewFor(_month);
    final controller = TextEditingController(
      text: formatAmount(view.saving),
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('savingThisMonth')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.t('savingHint')),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: s.t('savingAmount'),
                suffixText: s.currency(),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, -1.0),
            child: Text(s.t('clear')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              double.tryParse(controller.text.replaceAll(',', '')) ?? 0,
            ),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (result == null) return;
    await _store.setSaving(_month, result < 0 ? 0 : result);
    _syncWidget();
  }

  Future<void> _editSalary(BuildContext context, S s) async {
    final controller = TextEditingController(
      text: formatAmount(_store.data.salaryFor(_month)),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('salaryForMonth')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(suffixText: s.currency()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              double.tryParse(controller.text.replaceAll(',', '')),
            ),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (value != null && value >= 0) {
      await _store.setSalary(_month, value);
      _syncWidget();
    }
  }
}

/// The money he sets aside out of the salary. It sits apart from the month's
/// spending on purpose: it is not a category and it never joins the carry-over.
class _SavingCard extends StatelessWidget {
  const _SavingCard({required this.view, required this.s, required this.onTap});

  final MonthView view;
  final S s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = view.saving <= 0 && view.savingTotal <= 0;
    return Card(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(
                Icons.savings_outlined,
                size: 20,
                color: scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      empty ? s.t('savingEmpty') : s.t('savingTotal'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatAmount(view.savingTotal)} ${s.currency()}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${s.t('savingThisMonth')}: '
                '${formatAmount(view.saving)}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).hintColor,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.edit_outlined, size: 16, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.s,
    required this.isRtl,
    required this.view,
    required this.periodStartDay,
    required this.isCurrent,
    required this.onPrev,
    required this.onNext,
    required this.onSalaryTap,
  });

  final S s;
  final bool isRtl;
  final MonthView view;
  final int periodStartDay;
  final bool isCurrent;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onSalaryTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final carried = view.rows.fold(0.0, (sum, r) => sum + r.carried);

    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: onPrev,
                  icon: Icon(
                    isRtl ? Icons.chevron_right : Icons.chevron_left,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      s.periodLabel(view.key, periodStartDay),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: isCurrent ? null : onNext,
                  icon: Icon(
                    isRtl ? Icons.chevron_left : Icons.chevron_right,
                  ),
                ),
              ],
            ),
            InkWell(
              onTap: onSalaryTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${s.t('salary')}: ',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                    Text(
                      '${formatAmount(view.salary)} ${s.currency()}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.edit_outlined, size: 16, color: scheme.onPrimaryContainer),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Stat(label: s.t('allocated'), value: view.allocated, s: s),
                _Stat(label: s.t('spent'), value: view.spent, s: s),
                _Stat(
                  label: s.t('remaining'),
                  value: view.remaining,
                  s: s,
                  emphasise: true,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              view.isFirstMonth
                  ? s.t('firstMonth')
                  : '${s.t('carriedFromPrev')}: '
                        '${formatAmount(carried)} ${s.currency()}',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.s,
    this.emphasise = false,
  });

  final String label;
  final double value;
  final S s;
  final bool emphasise;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatAmount(value),
            style: (emphasise
                    ? Theme.of(context).textTheme.headlineSmall
                    : Theme.of(context).textTheme.titleMedium)
                ?.copyWith(
                  color: value < 0 ? scheme.error : scheme.onPrimaryContainer,
                ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.row, required this.s, this.onTap});

  final CategoryRow row;
  final S s;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = row.available <= 0
        ? 0.0
        : (row.spent / row.available).clamp(0.0, 1.0).toDouble();
    final over = row.overspent;

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      categoryName(row.category, s),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${formatAmount(row.remaining)} ${s.currency()}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: over ? scheme.error : scheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 6,
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: over ? scheme.error : scheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${s.t('available')} ${formatAmount(row.available)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${s.t('spent')} ${formatAmount(row.spent)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const Spacer(),
                  if (row.carried != 0)
                    Text(
                      '${s.t('carried')} ${formatAmount(row.carried)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: row.carried < 0 ? scheme.error : scheme.primary,
                      ),
                    ),
                  if (row.hasItems) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${row.items.length} ${s.t('itemsHint')}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                  Icon(
                    s.isArabic ? Icons.chevron_left : Icons.chevron_right,
                    size: 18,
                    color: Theme.of(context).hintColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.s,
    required this.categoryName,
    required this.onDelete,
  });

  final Expense expense;
  final S s;
  final String categoryName;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final d = expense.date;
    final date = '${d.day}/${d.month}';
    final subtitle = [
      categoryName,
      date,
      if (expense.note.isNotEmpty) expense.note,
    ].join(' · ');
    final who = expense.by.trim();

    return Card(
      color: Theme.of(context).cardColor,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                '${formatAmount(expense.amount)} ${s.currency()}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (who.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  who,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(subtitle),
        trailing: IconButton(
          tooltip: s.t('delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(s.t('deleteExpenseTitle')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(s.t('cancel')),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(s.t('delete')),
                  ),
                ],
              ),
            );
            if (ok == true) await onDelete();
          },
        ),
      ),
    );
  }
}

class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({
    super.key,
    required this.store,
    required this.month,
    this.initialCategoryId,
  });

  final Store store;
  final String month;
  final String? initialCategoryId;

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String? _categoryId;
  String? _itemId;
  late DateTime _date = DateTime.now();
  String? _error;

  @override
  void initState() {
    super.initState();
    final rows = widget.store.viewFor(widget.month).rows;
    if (rows.isNotEmpty) {
      _categoryId = widget.initialCategoryId ?? rows.first.category.id;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final value = double.tryParse(_amount.text.replaceAll(',', ''));
    if (value == null || value <= 0) {
      setState(() => _error = s.t('invalidAmount'));
      return;
    }
    if (_categoryId == null) {
      setState(() => _error = s.t('pickCategory'));
      return;
    }
    await widget.store.addExpense(
      categoryId: _categoryId!,
      amount: value,
      date: _date,
      note: _note.text.trim(),
      itemId: _itemId,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = widget.store.viewFor(widget.month).rows;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('addExpense'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: rows
                .map(
                  (r) => ChoiceChip(
                    label: Text(
                      categoryName(r.category, s),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    selected: _categoryId == r.category.id,
                    onSelected: (_) => setState(() {
                      _categoryId = r.category.id;
                      _itemId = null;
                    }),
                  ),
                )
                .toList(),
          ),
          if (rows
              .where((r) => r.category.id == _categoryId)
              .firstOrNull
              ?.hasItems ==
              true) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(
                    s.t('noItem'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  selected: _itemId == null,
                  onSelected: (_) => setState(() => _itemId = null),
                ),
                ...rows
                    .firstWhere((r) => r.category.id == _categoryId)
                    .items
                    .map(
                      (ir) => ChoiceChip(
                        label: Text(
                          ir.item.name,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        selected: _itemId == ir.item.id,
                        onSelected: (_) =>
                            setState(() => _itemId = ir.item.id),
                      ),
                    ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: s.t('amount'),
              suffixText: s.currency(),
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: s.t('noteOptional'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text('${_date.day}/${_date.month}/${_date.year}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(s.t('save')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key, required this.store, required this.month});

  final Store store;
  final String month;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  Store get store => widget.store;
  String get month => widget.month;

  Future<void> _edit(
    BuildContext context,
    S s, {
    Category? category,
  }) async {
    final shown = category == null ? '' : categoryName(category, s);
    final nameController = TextEditingController(text: shown);
    final baseController = TextEditingController(
      text: category == null ? '' : formatAmount(category.base),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(category == null ? s.t('newCategory') : s.t('edit')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.t('name'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: baseController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: s.t('monthlyAmount'),
                suffixText: s.currency(),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (result == 'save') {
      final name = nameController.text.trim();
      if (name.isEmpty) return;
      final base =
          double.tryParse(baseController.text.replaceAll(',', '')) ?? 0;
      await store.saveCategory(
        id: category?.id,
        name: name,
        base: base,
        keepSeed: category != null && category.seeded && name == shown,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final view = store.viewFor(month);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('categories'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, s),
        icon: const Icon(Icons.add),
        label: Text(s.t('newCategory')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (final row in view.rows)
            Card(
              color: Theme.of(context).cardColor,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(categoryName(row.category, s)),
                subtitle: Text(
                  '${s.t('monthlyAmount')}: '
                  '${formatAmount(row.base)} ${s.currency()}',
                ),
                onTap: () async {
                  await _edit(context, s, category: row.category);
                  if (mounted) setState(() {});
                },
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(s.t('deleteCategoryTitle')),
                        content: Text(s.t('deleteCategoryBody')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(s.t('cancel')),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(s.t('delete')),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await store.archiveCategory(row.category.id);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store, required this.month});

  final Store store;
  final String month;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _setLanguage(String? mode) async {
    if (mode == null) return;
    await widget.store.setLanguage(mode);
    if (mounted) setState(() {});
  }

  late final TextEditingController _salary = TextEditingController(
    text: formatAmount(widget.store.data.salaryFor(widget.month)),
  );

  @override
  void dispose() {
    _salary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).cardColor,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('language'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  RadioListTile<String>(
                    value: 'ar',
                    groupValue: languageMode.value,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('العربية'),
                    onChanged: (v) => _setLanguage(v),
                  ),
                  RadioListTile<String>(
                    value: 'en',
                    groupValue: languageMode.value,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('English'),
                    onChanged: (v) => _setLanguage(v),
                  ),
                  RadioListTile<String>(
                    value: 'system',
                    groupValue: languageMode.value,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(s.t('langSystem')),
                    onChanged: (v) => _setLanguage(v),
                  ),
                  Text(
                    s.t('languageHint'),
                    style: TextStyle(
                      color: Theme.of(context).hintColor,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (widget.store.householdCode != null) ...[
            HouseholdCodeCard(
              code: widget.store.householdCode!,
              s: s,
              budgetName: widget.store.selectedName,
            ),
            const SizedBox(height: 16),
          ],
          Card(
            color: Theme.of(context).cardColor,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(s.t('periodStart'))),
                      DropdownButton<int>(
                        value: widget.store.periodStartDay,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (var d = 1; d <= 28; d++)
                            DropdownMenuItem(value: d, child: Text('$d')),
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          await widget.store.setPeriodStartDay(v);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${s.t('periodNow')}: '
                    '${s.periodLabel(widget.store.currentKey, widget.store.periodStartDay)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.t('periodStartHint'),
                    style: TextStyle(
                      color: Theme.of(context).hintColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Theme.of(context).cardColor,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${s.t('salaryForMonth')} · '
                      '${s.periodLabel(widget.month, widget.store.periodStartDay)}'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _salary,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      suffixText: s.currency(),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      final v = double.tryParse(
                        _salary.text.replaceAll(',', ''),
                      );
                      if (v == null) return;
                      await widget.store.setSalary(widget.month, v);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text(s.t('save')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Theme.of(context).cardColor,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('widgetHint')),
                  const SizedBox(height: 12),
                  Text(
                    widget.store.householdCode != null
                        ? s.t('synced')
                        : s.t('localOnlyMode'),
                    style: TextStyle(
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () async {
                      await widget.store.sync?.signOut();
                      if (context.mounted) {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                      }
                    },
                    child: Text(s.t('signOut')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// One category, split into named lines: internet 200, electricity 100.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({
    super.key,
    required this.store,
    required this.month,
    required this.categoryId,
  });

  final Store store;
  final String month;
  final String categoryId;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  Store get store => widget.store;

  CategoryRow get _row => store
      .viewFor(widget.month)
      .rows
      .firstWhere((r) => r.category.id == widget.categoryId);

  Future<void> _editItem(S s, {ItemRow? existing}) async {
    final nameController = TextEditingController(text: existing?.item.name ?? '');
    final amountController = TextEditingController(
      text: existing == null ? '' : formatAmount(existing.item.amount),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? s.t('addItem') : s.t('edit')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.t('itemName'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: s.t('itemAmount'),
                suffixText: s.currency(),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: Text(s.t('delete')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (result == null) return;
    final current = [..._row.items.map((i) => i.item)];
    if (result == 'delete' && existing != null) {
      current.removeWhere((i) => i.id == existing.item.id);
    } else if (result == 'save') {
      final name = nameController.text.trim();
      final amount =
          double.tryParse(amountController.text.replaceAll(',', '')) ?? 0;
      if (name.isEmpty) return;
      if (existing == null) {
        current.add(Item(id: newId(), name: name, amount: amount));
      } else {
        existing.item
          ..name = name
          ..amount = amount;
      }
    }
    await store.saveSplit(widget.month, widget.categoryId, current);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final row = _row;
    final previousHasSplit =
        (store.data.months[shiftMonth(widget.month, -1)]?.splits[widget.categoryId]
                    ?.isNotEmpty ??
                false) &&
            !row.hasItems;

    return Scaffold(
      appBar: AppBar(title: Text(categoryName(row.category, s))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editItem(s),
        icon: const Icon(Icons.add),
        label: Text(s.t('addItem')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Card(
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      _Stat(
                        label: s.t('available'),
                        value: row.available,
                        s: s,
                      ),
                      _Stat(label: s.t('spent'), value: row.spent, s: s),
                      _Stat(
                        label: s.t('remaining'),
                        value: row.remaining,
                        s: s,
                        emphasise: true,
                      ),
                    ],
                  ),
                  if (row.carried != 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${s.t('carriedFromPrev')}: '
                      '${formatAmount(row.carried)} ${s.currency()}',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (row.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  s.t('noItems'),
                  style: TextStyle(color: Theme.of(context).hintColor),
                ),
              ),
            )
          else ...[
            ...row.items.map(
              (ir) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => _editItem(s, existing: ir),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ir.item.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${formatAmount(ir.left)} ${s.currency()}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: ir.overspent
                                        ? scheme.error
                                        : scheme.primary,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              '${s.t('itemAmount')} ${formatAmount(ir.amount)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).hintColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${s.t('itemSpent')} ${formatAmount(ir.spent)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).hintColor,
                              ),
                            ),
                            const Spacer(),
                            if (ir.carried != 0)
                              Text(
                                '${s.t('carried')} ${formatAmount(ir.carried)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ir.carried < 0
                                      ? scheme.error
                                      : scheme.primary,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: row.overAllocated
                  ? scheme.error.withValues(alpha: 0.12)
                  : Theme.of(context).cardColor,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.overAllocated
                            ? s.t('overAllocated')
                            : s.t('unallocated'),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: row.overAllocated ? scheme.error : null,
                        ),
                      ),
                    ),
                    Text(
                      '${formatAmount(row.unallocated)} ${s.currency()}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: row.overAllocated ? scheme.error : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (row.untaggedSpent != 0)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                child: Text(
                  '${s.t('untagged')}: '
                  '${formatAmount(row.untaggedSpent)} ${s.currency()}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ),
          ],
          if (previousHasSplit)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: OutlinedButton.icon(
                onPressed: () async {
                  await store.copySplitFromPrevious(
                    widget.month,
                    widget.categoryId,
                  );
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.content_copy, size: 18),
                label: Text(s.t('copyLastMonth')),
              ),
            ),
        ],
      ),
    );
  }
}
