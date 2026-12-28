import 'package:campuscart/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Listing item(String id, String title, int price) => Listing.fromJson({
  'id': id,
  'title': title,
  'price_rwf': price,
  'condition': 'like_new',
  'description': 'Used for one year.',
  'campus': {'name': 'Huye'},
  'seller': {'id': 'aline', 'full_name': 'Aline Uwase'},
  'created_at': DateTime.now().toIso8601String(),
});

void main() {
  late FakeMarket market;
  late GuestSession session;

  setUp(() {
    market = FakeMarket()..items = [item('lamp', 'Desk lamp', 8000), item('bike', 'City bicycle', 95000)];
    session = GuestSession();
  });

  Future<void> open(
    WidgetTester tester, {
    String start = '/',
    Size size = const Size(360, 740),
    double text = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(guestApp(market, session, start: start));
    await tester.pumpAndSettle();
  }

  testWidgets('a guest sees items with prices and can open one', (tester) async {
    await open(tester);
    expect(find.text('RWF 8,000'), findsOneWidget);
    await tester.tap(find.text('Desk lamp'));
    await tester.pumpAndSettle();
    expect(find.text('Make an offer'), findsOneWidget);
  });

  testWidgets('choosing a category searches in it', (tester) async {
    await open(tester);
    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    expect(market.lastSearch!.categoryId, 'books');
  });

  testWidgets('an empty search says what to do', (tester) async {
    market.items = [];
    await open(tester);
    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches'), findsOneWidget);
  });

  testWidgets('member pages ask for a sign-in first', (tester) async {
    for (final page in ['/sell', '/chats', '/me/sales', '/admin']) {
      await open(tester, start: page);
      expect(find.text('Forgot password'), findsOneWidget, reason: page);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('sign-up explains what is wrong before sending anything', (tester) async {
    await open(tester, start: '/sign-up');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'someone@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'short');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Use your University of Rwanda email. It ends in ur.ac.rw.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
  });

  // Text that does not fit makes these tests fail.
  for (final (name, size, text) in [
    ('a small phone', const Size(360, 640), 1.0),
    ('a small phone with large text', const Size(360, 640), 2.0),
    ('a computer', const Size(1440, 900), 1.0),
  ]) {
    testWidgets('everything fits on $name', (tester) async {
      for (final page in ['/', '/listing/lamp', '/sign-in', '/sign-up', '/reset-password']) {
        await open(tester, start: page, size: size, text: text);
        expect(tester.takeException(), isNull, reason: page);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
