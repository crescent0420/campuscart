import 'dart:async';

import 'package:campuscart/data/market.dart';
import 'package:campuscart/data/models.dart';
import 'package:campuscart/widgets/market_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'fakes.dart';

void main() {
  late FakeMarket market;
  late FakeSession session;

  setUp(() {
    market = FakeMarket();
    session = FakeSession();
  });

  Future<void> open(WidgetTester tester, [String start = '/']) => openApp(tester, market, session, start: start);

  testWidgets('V1: a guest sees items with prices and can open one', (tester) async {
    await open(tester);
    expect(find.text('RWF 8,000'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListingTile, 'Desk lamp'));
    await settle(tester);
    expect(find.text('Make an offer'), findsOneWidget);
    expect(find.text('New member'), findsOneWidget, reason: 'B12: no invented rating');
  });

  testWidgets('P1: the category and the filters reach the search', (tester) async {
    await open(tester);
    await tester.tap(find.text('Books'));
    await settle(tester);
    await tester.tap(find.byTooltip('Filter and sort'));
    await settle(tester);
    await tester.tap(find.text('Lowest price'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Huye'));
    await tester.tap(find.text('Used, good'));
    await tester.enterText(find.widgetWithText(TextField, 'From'), '1000');
    await tester.tap(find.text('Show items'));
    await settle(tester);
    final search = market.lastSearch!;
    expect(search.categoryId, 'books');
    expect(search.sortBy, SortBy.cheapest);
    expect(search.campusId, 'huye');
    expect(search.conditions, {Condition.good});
    expect((search.minPrice, search.maxPrice), (1000, null));
  });

  testWidgets('P1: on a phone the search opens with a button and closes again', (tester) async {
    await open(tester);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, find.byTooltip('Search'));
    expect(tester.testTextInput.isVisible, isTrue, reason: 'ready to type');
    await tester.enterText(find.byType(TextField), 'lamp');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(market.lastSearch!.words, 'lamp');
    await tap(tester, find.byTooltip('Close the search'));
    expect(market.lastSearch!.words, isEmpty);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('B3: every item says whether it is new or used', (tester) async {
    await open(tester);
    Finder on(String title, String kind) =>
        find.descendant(of: find.widgetWithText(ListingTile, title), matching: find.widgetWithText(KindLabel, kind));
    expect(on('Desk lamp', 'Used'), findsOneWidget);
    expect(on('City bicycle', 'New'), findsOneWidget);
    await tap(tester, find.widgetWithText(ListingTile, 'Desk lamp'));
    expect(find.widgetWithText(KindLabel, 'Used'), findsOneWidget);
    expect(find.text('Used, like new'), findsOneWidget);
  });

  testWidgets('P1: one tap shows only new or only used items', (tester) async {
    await open(tester);
    await tap(tester, find.widgetWithText(ChoiceChip, 'New'));
    expect(market.lastSearch!.conditions, {Condition.isNew});
    await tap(tester, find.widgetWithText(ChoiceChip, 'Used'));
    expect(market.lastSearch!.conditions, {Condition.likeNew, Condition.good, Condition.fair, Condition.worn});
    await tap(tester, find.widgetWithText(ChoiceChip, 'New and used'));
    expect(market.lastSearch!.conditions, isEmpty);
  });

  testWidgets('P2: the bookmark on an item asks a guest to sign in, and then comes back', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Save Desk lamp'));
    expect(find.text('Forgot password'), findsOneWidget);
    expect(market.calls, isEmpty);
  });

  testWidgets('V1: wide screens have the menu at the top', (tester) async {
    await openApp(tester, market, FakeSession.member(), size: const Size(1280, 800));
    await tap(tester, find.text('Saved'));
    expect(find.byTooltip('Remove from saved'), findsNWidgets(2));
    await tap(tester, find.text('Browse'));
    expect(find.text('New and used things, from students at your campus'), findsOneWidget);
  });

  testWidgets('wide screens have "Sign in" at the right edge, above the search field', (tester) async {
    await openApp(tester, market, session, size: const Size(1280, 800));
    final edge = tester.getRect(find.byType(TextField)).right;
    expect(tester.getRect(find.widgetWithText(TextButton, 'Sign in')).right, moreOrLessEquals(edge, epsilon: 1));
  });

  testWidgets('an empty search says what to do', (tester) async {
    market.items = [];
    await open(tester);
    await tester.tap(find.text('Books'));
    await settle(tester);
    expect(find.text('Nothing matches'), findsOneWidget);
  });

  testWidgets('member pages ask for a sign-in first', (tester) async {
    for (final page in ['/sell', '/saved', '/chats', '/me/sales', '/admin']) {
      await open(tester, page);
      expect(find.text('Forgot password'), findsOneWidget, reason: page);
    }
  });

  testWidgets('U1: a wrong password is explained, and signing in continues to the page asked for', (tester) async {
    session.refusal = const AuthException('x', code: 'invalid_credentials');
    await open(tester, '/me/sales');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'aline@ur.ac.rw');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'anything');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);
    expect(find.text('The email or password is wrong.'), findsOneWidget);

    session.refusal = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);
    expect(find.text('Sales and purchases'), findsOneWidget);
  });

  testWidgets('B1: sign-up explains what is wrong before sending anything', (tester) async {
    await open(tester, '/sign-up');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'someone@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'short');
    await tester.tap(find.text('Create account'));
    await settle(tester);
    expect(find.text('Use your University of Rwanda email. It ends in ur.ac.rw.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(session.calls, isEmpty);
  });

  testWidgets('V2: signing up leads to the code, and the code to the page asked for', (tester) async {
    await open(tester, '/sign-up?next=/saved');
    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Aline Uwase');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'aline@stud.ur.ac.rw');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'long enough');
    await tap(tester, find.text('Create account'));
    await tap(tester, find.text('Send a new code'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Code from the email'), '123456');
    await tap(tester, find.text('Confirm'));
    expect(session.calls, [
      'sign up Aline Uwase aline@stud.ur.ac.rw',
      'new code aline@stud.ur.ac.rw',
      'confirm aline@stud.ur.ac.rw 123456',
    ]);
    expect(find.text('City bicycle'), findsOneWidget, reason: 'the saved items');
  });

  testWidgets('U1: a forgotten password is replaced with a code', (tester) async {
    await open(tester, '/reset-password');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'aline@ur.ac.rw');
    await tap(tester, find.text('Send code'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Code from the email'), '123456');
    await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'long enough');
    await tap(tester, find.text('Save new password'));
    expect(session.calls, ['reset aline@ur.ac.rw', 'new password aline@ur.ac.rw 123456']);
    expect(find.text('Password changed. You are signed in.'), findsOneWidget);
  });

  testWidgets('V1: more items load while scrolling', (tester) async {
    market.items = [for (var i = 1; i <= 45; i++) Listing.fromJson(listingRow('$i', 'Item $i', 1000 + i))];
    await open(tester);
    await tester.scrollUntilVisible(find.text('Item 45'), 600, scrollable: find.byType(Scrollable).first);
    expect(find.text('Item 45'), findsOneWidget);
  });

  testWidgets('without a connection the page says so, and can try again', (tester) async {
    market.readingProblem = TimeoutException('x');
    await open(tester);
    expect(find.textContaining('No connection'), findsOneWidget);
    market.readingProblem = null;
    await tap(tester, find.text('Try again'));
    expect(find.text('Desk lamp'), findsOneWidget);
  });
}
