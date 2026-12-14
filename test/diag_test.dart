import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroufi/main.dart';
import 'package:masroufi/store.dart';
import 'gate_test.dart' show FakeSession, wrap, settle;

void main() {
  testWidgets('diag', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Store.channel, (call) async {
      if (call.method == 'load') return null;
      return true;
    });
    await tester.pumpWidget(wrap(Root(sessionOverride: FakeSession())));
    await settle(tester);
    final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).toList();
    debugPrint('TEXTS=$texts');
    debugPrint('SPIN=${find.byType(CircularProgressIndicator).evaluate().length}');
    debugPrint('SCAFFOLD=${find.byType(Scaffold).evaluate().length}');
  });
}
