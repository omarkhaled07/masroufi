import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:masroufi/main.dart';
import 'package:masroufi/store.dart';
import 'package:masroufi/sync.dart';

class FakeSession implements Session {
  FakeSession({this.signedIn = false, this.existing, this.failLookup = false});

  bool failLookup;

  @override
  bool signedIn;
  String? existing;

  @override
  String? householdId;

  int attachCalls = 0;

  @override
  Future<String?> findHousehold() async {
    if (failLookup) throw StateError('network down');
    return existing;
  }

  @override
  Future<String> createHousehold() async {
    householdId = 'hh-created';
    existing = householdId;
    return householdId!;
  }

  @override
  Future<void> joinHousehold(String code) async {
    householdId = code;
    existing = code;
  }

  @override
  Future<void> signIn(String email, String password) async => signedIn = true;

  @override
  Future<void> signUp(String email, String password) async => signedIn = true;

  @override
  Future<void> attach() async => attachCalls++;

  @override
  Future<void> signOut() async => signedIn = false;
}

Widget wrap(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: const [Locale('ar'), Locale('en')],
  home: child,
);

Future<void> settle(WidgetTester tester, [int frames = 20]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Without this the platform channel never answers in a test and the app
    // sits on its loading spinner forever.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Store.channel, (call) async {
      if (call.method == 'load') return null;
      return true;
    });
  });

  testWidgets('sign in on a fresh install lands on the household screen, '
      'not a blank tree', (tester) async {
    final fake = FakeSession();
    await tester.pumpWidget(wrap(Root(sessionOverride: fake)));
    await settle(tester);

    expect(find.text('معنديش حساب، أنشئ واحد'), findsOneWidget);

    await tester.tap(find.text('معنديش حساب، أنشئ واحد'));
    await settle(tester, 5);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password1');
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await settle(tester);

    // This is the frame he saw as black.
    expect(find.byType(Scaffold), findsWidgets,
        reason: 'no Scaffold after sign-in: the tree went blank');
    expect(find.text('اعمل ميزانية جديدة'), findsOneWidget,
        reason: 'the household screen never appeared after sign-in');
  });

  testWidgets('creating a household opens the budget screen', (tester) async {
    final fake = FakeSession();
    await tester.pumpWidget(wrap(Root(sessionOverride: fake)));
    await settle(tester);
    await tester.tap(find.text('معنديش حساب، أنشئ واحد'));
    await settle(tester, 5);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password1');
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await settle(tester);
    await tester.tap(find.text('اعمل ميزانية جديدة'));
    await settle(tester, 40);

    expect(find.byType(FloatingActionButton), findsOneWidget,
        reason: 'the budget screen never appeared after creating a household');
    expect(fake.attachCalls, greaterThan(0));
  });

  testWidgets('signing in with an existing household goes straight to the '
      'budget', (tester) async {
    final fake = FakeSession(existing: 'hh-existing');
    await tester.pumpWidget(wrap(Root(sessionOverride: fake)));
    await settle(tester);
    await tester.tap(find.text('معنديش حساب، أنشئ واحد'));
    await settle(tester, 5);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password1');
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await settle(tester, 40);

    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('reopening with an existing household goes straight to the '
      'budget, no gate', (tester) async {
    final fake = FakeSession(signedIn: true, existing: 'hh-existing');
    await tester.pumpWidget(wrap(Root(sessionOverride: fake)));
    await settle(tester, 40);

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('إنشاء حساب'), findsNothing);
    // The whole point: an existing household must be pulled on start-up, not
    // just located, or the phone shows its own file and nothing else.
    expect(fake.attachCalls, greaterThan(0),
        reason: 'the household was found but never attached/pulled');
  });

  testWidgets('a failed household lookup still draws a screen', (tester) async {
    final fake = FakeSession(signedIn: true, failLookup: true);
    await tester.pumpWidget(wrap(Root(sessionOverride: fake)));
    await settle(tester, 40);

    expect(find.byType(Scaffold), findsWidgets);
    // Signed in but unlinked, so the household screen is right, with the error
    // visible rather than a spinner or an empty box.
    expect(find.text('اعمل ميزانية جديدة'), findsOneWidget);
    expect(find.textContaining('network down'), findsOneWidget);
  });
}
