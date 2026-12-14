import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'design.dart';
import 'main.dart';
import 'model.dart';
import 'store.dart';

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
      home: _PreviewHost(design: design, sheet: q['screen'] == 'sheet'),
    );
  }
}

class _PreviewHost extends StatefulWidget {
  const _PreviewHost({required this.design, required this.sheet});

  final Design design;
  final bool sheet;

  @override
  State<_PreviewHost> createState() => _PreviewHostState();
}

class _PreviewHostState extends State<_PreviewHost> {
  final Store _store = Store.preview();

  @override
  void initState() {
    super.initState();
    if (widget.sheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final month = monthKey(DateTime.now());
        showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => AddExpenseSheet(store: _store, month: month),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => BudgetHome(store: _store);
}
