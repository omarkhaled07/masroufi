import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/store.dart';
import 'package:masroufi/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('following the phone is the default and it uses the phone language', () {
    expect(defaultBudgetNameFor(mode: 'system', phoneIsEnglish: true), 'Home');
    expect(defaultBudgetNameFor(mode: 'system', phoneIsEnglish: false), 'بيتنا');
    expect(defaultBudgetNameFor(mode: 'ar', phoneIsEnglish: true), 'بيتنا');
    expect(defaultBudgetNameFor(mode: 'en', phoneIsEnglish: false), 'Home');
  });

  test('the choice survives a restart and is remembered', () async {
    final store = Store()..loadFromJson(null);
    expect(languageMode.value, 'system');
    await store.setLanguage('en');

    final again = Store()
      ..loadFromJson(jsonEncode(store.toJsonForTest()));

    expect(languageMode.value, 'en');
    expect(again.defaultBudgetName, 'Home');
  });

  test('changing the language never renames a budget he already has', () async {
    final store = Store()..loadFromJson(null);
    store.ensureBudget('H1', name: 'بيتنا');
    await store.setLanguage('en');
    expect(store.budgets.single.name, 'بيتنا');
    expect(store.selectedName, 'بيتنا');
  });
}
