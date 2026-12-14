import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth_screen.dart';
import 'design.dart';
import 'main.dart';
import 'store.dart';
import 'sync.dart';

/// A signed-out or signed-in session with no Firebase behind it, so the gate
/// can be looked at.
class PreviewSession implements Session {
  PreviewSession({required this.signedIn});

  @override
  final bool signedIn;

  @override
  String? householdId;

  @override
  Future<String?> findHousehold() async => null;

  @override
  Future<String> createHousehold() async => 'hh-7f3k9m2q';

  @override
  Future<void> joinHousehold(String code) async {}

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signUp(String email, String password) async {}

  @override
  Future<void> attach() async {}

  @override
  Future<void> signOut() async {}
}

/// Design preview entrypoint. Renders the real screens with sample data so the
/// visual directions can be compared. Not part of the shipped app.
///
///   ?style=calm|ledger|night  ?lang=ar|en  ?screen=month|sheet
void main() => runApp(const PreviewApp());

class PreviewApp extends StatelessWidget {
  const PreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    final q = Uri.base.queryParameters;
    final design = designFor(
      switch (q['style']) {
        'ledger' => StyleId.ledger,
        'night' => StyleId.night,
        _ => StyleId.calm,
      },
    );
    final lang = q['lang'] == 'en' ? 'en' : 'ar';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: design.theme(),
      locale: Locale(lang),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en')],
      home: _PreviewHost(
        design: design,
        startDay: int.tryParse(q['start'] ?? '') ?? 1,
        sheet: q['screen'] == 'sheet',
        settings: q['screen'] == 'settings',
        auth: q['screen'] == 'auth',
        gate: q['screen'] == 'gate',
        items: q['screen'] == 'items',
      ),
    );
  }
}

class _PreviewHost extends StatefulWidget {
  const _PreviewHost({
    required this.design,
    required this.startDay,
    required this.sheet,
    required this.settings,
    required this.auth,
    required this.gate,
    required this.items,
  });

  final Design design;
  final int startDay;
  final bool sheet;
  final bool settings;
  final bool auth;
  final bool gate;
  final bool items;

  @override
  State<_PreviewHost> createState() => _PreviewHostState();
}

class _PreviewHostState extends State<_PreviewHost> {
  late final Store _store = Store.preview(
    householdCode: 'hh-7f3k9m2q',
    startDay: widget.startDay,
  );

  @override
  void initState() {
    super.initState();
    if (widget.sheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final month = _store.currentKey;
        showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => AddExpenseSheet(
            store: _store,
            month: month,
            initialCategoryId: 'bills',
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.auth) {
      return AuthGate(
        store: _store,
        sync: PreviewSession(signedIn: false),
        onLinked: () {},
      );
    }
    if (widget.gate) {
      return AuthGate(
        store: _store,
        sync: PreviewSession(signedIn: true),
        onLinked: () {},
      );
    }
    if (widget.items) {
      return CategoryScreen(
        store: _store,
        month: _store.currentKey,
        categoryId: 'bills',
      );
    }
    if (widget.settings) {
      return SettingsScreen(store: _store, month: _store.currentKey);
    }
    return BudgetHome(store: _store);
  }
}
