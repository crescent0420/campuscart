import 'dart:async';

import 'package:campuscart/data/market.dart';
import 'package:campuscart/data/models.dart';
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
    await tester.tap(find.text('Desk lamp'));
    await settle(tester);
    expect(find.text('Make an offer'), findsOneWidget);
    expect(find.text('New member'), findsOneWidget, reason: 'B12: no invented rating');
  });

  testWidgets('P1: the category and the filters reach the search', (tester) async {
    await open(tester);
    await tester.tap(find.text('Books'));
    await settle(tester);
    await tester.tap(find.text('Filter and sort'));
    await settle(tester);
    await tester.tap(find.text('Lowest price'));
    await tester.tap(find.text('Huye'));
    await tester.tap(find.text('Good'));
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
