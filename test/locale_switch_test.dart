import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/main.dart';
import 'package:masroufi/store.dart';

Widget probe() => Builder(
  builder: (ctx) => Text(
    'lang=${Localizations.localeOf(ctx).languageCode}',
    textDirection: TextDirection.ltr,
  ),
);

void main() {
  testWidgets('picking a language overrides the phone, and following it again '
      'hands control back', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('en');
    languageMode.value = 'system';

    await tester.pumpWidget(MasroufiApp(home: probe()));
    await tester.pump();
    expect(find.text('lang=en'), findsOneWidget, reason: 'English phone');

    languageMode.value = 'ar';
    await tester.pump();
    expect(find.text('lang=ar'), findsOneWidget,
        reason: 'Arabic picked on an English phone');

    languageMode.value = 'en';
    await tester.pump();
    expect(find.text('lang=en'), findsOneWidget);

    languageMode.value = 'system';
    await tester.pump();
    expect(find.text('lang=en'), findsOneWidget,
        reason: 'back to following the phone');
  });

  testWidgets('an Arabic phone with Arabic picked stays Arabic',
      (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('ar');
    languageMode.value = 'ar';
    await tester.pumpWidget(MasroufiApp(home: probe()));
    await tester.pump();
    expect(find.text('lang=ar'), findsOneWidget);
  });
}
