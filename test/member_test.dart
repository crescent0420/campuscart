import 'package:campuscart/core/messages.dart';
import 'package:campuscart/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'fakes.dart';

Offer offer(String id, int amount, {String status = 'open'}) => Offer.fromJson({
  'id': id,
  'amount_rwf': amount,
  'status': status,
  'expires_at': ahead(const Duration(hours: 40)),
  'created_at': ago(const Duration(hours: 8)),
  'buyer': grace,
  'listing': listingRow('bike', 'City bicycle', 95000, seller: 'grace'),
});

Sale sale({bool iSell = true, String status = 'reserved', bool isHandedOver = false, Duration? completed}) =>
    Sale.fromJson({
      'id': 'sale',
      'price_rwf': 7500,
      'status': status,
      'handed_over_at': isHandedOver ? ago(const Duration(hours: 1)) : null,
      'completed_at': completed == null ? null : ago(completed),
      'cancel_reason': status == 'cancelled' ? 'Did not come' : null,
      'listing': listingRow('lamp', 'Desk lamp', 8000),
      'seller': iSell ? aline : grace,
      'buyer': iSell ? grace : aline,
      'ratings': <Json>[],
    });

Conversation chat({bool isUnread = false}) => Conversation.fromJson({
  'id': 'chat',
  'last_message_at': ago(const Duration(minutes: 5)),
  'seller_read_at': isUnread ? null : ago(const Duration(minutes: 1)),
  'seller': aline,
  'buyer': grace,
  'listing': listingRow('lamp', 'Desk lamp', 8000),
  'messages': [
    {'body': 'Is it still there?'},
  ],
});

Message message(String id, String sender, String body) => Message.fromJson({
  'id': id,
  'conversation_id': 'chat',
  'sender_id': sender,
  'body': body,
  'created_at': ago(Duration.zero),
});

void main() {
  late FakeMarket market;
  late FakeSession session;

  setUp(() {
    market = FakeMarket();
    session = FakeSession.member();
  });

  Future<void> open(WidgetTester tester, String start) => openApp(tester, market, session, start: start);

  group('buying', () {
    testWidgets('P4, B8: offers outside the limits are stopped, others are sent', (tester) async {
      await open(tester, '/listing/bike');
      await tap(tester, find.text('Make an offer'));
      final field = find.widgetWithText(TextFormField, 'Your offer');
      for (final wrong in ['', '99', '5000001']) {
        await tester.enterText(field, wrong);
        await tap(tester, find.text('Send offer'));
        expect(find.text('Send offer'), findsOneWidget, reason: '"$wrong" is refused');
      }
      await tester.enterText(field, '100000');
      await tap(tester, find.text('Send offer'));
      expect(market.calls, ['offer 100000 on bike']);
    });

    testWidgets('P4: an open offer can be withdrawn', (tester) async {
      market.offers = [offer('mine', 90000)];
      await open(tester, '/listing/bike');
      expect(find.textContaining('You offered RWF 90,000'), findsOneWidget);
      await tap(tester, find.text('Withdraw offer'));
      expect(market.calls, ['withdraw mine']);
    });

    testWidgets('P4: my offers show their state, and open ones can be withdrawn', (tester) async {
      market.offers = [
        for (final status in ['open', 'accepted', 'declined', 'withdrawn', 'expired'])
          offer(status, 90000, status: status),
      ];
      await open(tester, '/me/offers');
      for (final state in ['Accepted', 'Declined', 'Withdrawn', 'Expired without an answer']) {
        expect(find.text(state), findsOneWidget);
      }
      await tap(tester, find.text('Withdraw offer'));
      expect(market.calls, ['withdraw open']);
    });

    testWidgets('P3, B4: the price history shows the way up and down', (tester) async {
      market.items = [
        Listing.fromJson({
          ...listingRow('bike', 'City bicycle', 9000, seller: 'grace'),
          'price_changes': [
            {'old_price_rwf': 8000, 'new_price_rwf': 9500, 'created_at': '2026-12-20T10:00:00Z'},
            {'old_price_rwf': 9500, 'new_price_rwf': 9000, 'created_at': '2026-12-21T10:00:00Z'},
          ],
        }),
      ];
      await open(tester, '/listing/bike');
      expect(find.text('Was RWF 8,000 until 20 Dec 2026'), findsOneWidget);
      expect(find.text('Was RWF 9,500 until 21 Dec 2026'), findsOneWidget);
    });

    testWidgets('a refusal by the backend is shown in words', (tester) async {
      market.refusal = const PostgrestException(message: 'LISTING_NOT_ON_SALE');
      await open(tester, '/listing/bike');
      await tap(tester, find.text('Make an offer'));
      await tap(tester, find.text('Send offer'));
      expect(find.text(refusals['LISTING_NOT_ON_SALE']!), findsOneWidget);
    });

    testWidgets('P2: saving an item, and removing one that is gone', (tester) async {
      await open(tester, '/listing/bike');
      await tap(tester, find.byTooltip('Save this item'));
      expect(market.calls, ['save bike']);
      await open(tester, '/saved');
      await tap(tester, find.byTooltip('Remove from saved').last);
      expect(market.calls.last, 'unsave gone');
    });

    testWidgets('P2: the bookmark on the browse page saves and removes', (tester) async {
      await openApp(tester, market, FakeSession.admin());
      await tap(tester, find.byTooltip('Save Desk lamp'));
      await tap(tester, find.byTooltip('Remove Desk lamp from saved'));
      await tap(tester, find.byTooltip('Remove City bicycle from saved'));
      expect(market.calls, ['save lamp', 'unsave lamp', 'unsave bike']);
      await open(tester, '/');
      expect(find.byTooltip('Save Desk lamp'), findsNothing, reason: 'it is her own item');
    });

    testWidgets('P6: confirming receipt asks first', (tester) async {
      market.sales = [sale(iSell: false, isHandedOver: true)];
      await open(tester, '/me/sales');
      await tap(tester, find.text('I received it'));
      expect(market.calls, isEmpty);
      await tap(tester, find.text('I received it').last);
      expect(market.calls, ['received sale']);
    });
  });

  group('selling', () {
    testWidgets('S1, B3: the form names every missing field and sends nothing', (tester) async {
      await open(tester, '/sell');
      await tap(tester, find.text('Put on sale'));
      expect(find.text('Choose a category.'), findsOneWidget);
      expect(find.text('Choose New or Used.'), findsOneWidget);
      expect(find.text('Write an amount in francs.'), findsOneWidget);
      expect(find.text('Add at least one photo.'), findsOneWidget);
      expect(market.calls, isEmpty);
    });

    testWidgets('S1, B3: a used item also needs its condition, and a new one does not', (tester) async {
      await open(tester, '/sell');
      expect(find.text('Condition'), findsNothing);
      await tap(tester, find.text('Used'));
      await tap(tester, find.text('Put on sale'));
      expect(find.text('Choose the condition.'), findsOneWidget);
      await tap(tester, find.text('New'));
      expect(find.text('Condition'), findsNothing);
      expect(find.text('Choose New or Used.'), findsNothing);
    });

    testWidgets('S2, B3: a wrong choice of used is corrected to new', (tester) async {
      await open(tester, '/listing/lamp/edit');
      await tap(tester, find.text('New'));
      await tap(tester, find.text('Save changes'));
      expect(market.calls, ['edit lamp {condition: new}']);
    });

    testWidgets('S2: hiding asks first', (tester) async {
      await open(tester, '/listing/lamp');
      await tap(tester, find.text('Hide'));
      expect(market.calls, isEmpty);
      await tap(tester, find.text('Hide item'));
      expect(market.calls, ['hide lamp']);
    });

    testWidgets('S2, B7: an expired item is renewed with one tap', (tester) async {
      market.items = [Listing.fromJson(listingRow('lamp', 'Desk lamp', 8000, status: 'expired'))];
      await open(tester, '/listing/lamp');
      await tap(tester, find.text('Renew for 60 days'));
      expect(market.calls, ['relist lamp']);
    });

    testWidgets('S2, B4: a new price is sent', (tester) async {
      await open(tester, '/listing/lamp/edit');
      await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '9000');
      await tap(tester, find.text('Save changes'));
      expect(market.calls.single, allOf(startsWith('edit lamp'), contains('price_rwf: 9000')));
    });

    testWidgets('B5: title, category and condition are locked once there is an offer', (tester) async {
      market.offers = [offer('one', 7000)];
      await open(tester, '/listing/lamp/edit');
      final title = tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'What are you selling?'));
      expect(title.enabled, isFalse);
      expect(tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).onSelectionChanged, isNull);
      await tap(tester, find.text('Books'));
      expect(find.byType(DropdownMenuItem<String>).hitTestable(), findsNothing);
    });

    testWidgets('S3: the seller accepts or declines', (tester) async {
      market.offers = [offer('high', 9000), offer('low', 7000)];
      await open(tester, '/listing/lamp');
      await tap(tester, find.text('Decline').last);
      await tap(tester, find.text('Accept').first);
      expect(market.calls, ['decline low'], reason: 'accepting asks first');
      await tap(tester, find.text('Accept offer'));
      expect(market.calls.last, 'accept high');
    });

    testWidgets('S4: cancelling needs a reason', (tester) async {
      market.sales = [sale()];
      await open(tester, '/me/sales');
      await tap(tester, find.text('Cancel sale'));
      await tap(tester, find.text('Cancel it'));
      expect(market.calls, isEmpty);
      await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'The buyer did not come');
      await tap(tester, find.text('Cancel it'));
      expect(market.calls, ['cancel sale: The buyer did not come']);
    });

    testWidgets('S5: my items are listed by status', (tester) async {
      await open(tester, '/me/listings');
      for (final heading in ['On sale (1)', 'Reserved (1)', 'Sold (1)', 'Hidden (1)', 'Expired (1)']) {
        expect(find.text(heading), findsOneWidget);
      }
    });

    testWidgets('S6, B11: rating needs stars, and closes after 14 days', (tester) async {
      market.sales = [sale(status: 'completed', completed: const Duration(days: 1))];
      await open(tester, '/me/sales');
      await tap(tester, find.text('Rate Grace Mutoni'));
      await tap(tester, find.text('Send rating'));
      expect(market.calls, isEmpty);
      await tap(tester, find.byTooltip('4 stars'));
      await tap(tester, find.text('Send rating'));
      expect(market.calls, ['rate sale 4: ']);

      market.sales = [sale(status: 'completed', completed: const Duration(days: 14, minutes: 1))];
      await open(tester, '/me/sales');
      expect(find.text('Rate Grace Mutoni'), findsNothing);
    });
  });

  group('chat', () {
    setUp(() {
      market
        ..chats = [chat(isUnread: true)]
        ..chatMessages = [message('1', 'grace', 'Is it still there?')];
    });

    testWidgets('P5: an unread chat is marked, and opening it marks it as read', (tester) async {
      await open(tester, '/chats');
      expect(find.text('Unread'), findsOneWidget);
      await tap(tester, find.text('Grace Mutoni'));
      expect(market.calls, contains('read chat'));
    });

    testWidgets('P5: messages arrive live, and mine are sent', (tester) async {
      await open(tester, '/chats/chat');
      market.deliver(message('2', 'grace', 'Hello?'));
      await settle(tester);
      expect(find.text('Hello?'), findsOneWidget);
      expect(tester.takeAnnouncements().single.message, 'Hello?', reason: 'screen readers say it');
      await tester.enterText(find.byType(TextField), 'Yes, it is.');
      await tap(tester, find.text('Send'));
      expect(market.calls, contains('send Yes, it is.'));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });

    testWidgets('M1, B14: a chat partner can be blocked from the chat', (tester) async {
      await open(tester, '/chats/chat');
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Block'));
      await tap(tester, find.text('Block').last);
      expect(market.calls, contains('block grace'));
    });

    testWidgets('P5: buyer and seller open their chat from the sale', (tester) async {
      market.sales = [sale()];
      await open(tester, '/me/sales');
      await tap(tester, find.text('Chat'));
      expect(market.calls, contains('chat about sale sale'));
      expect(find.text('Is it still there?'), findsOneWidget);
    });

    testWidgets('B14: a refused message stays in the box', (tester) async {
      market.refusal = const PostgrestException(message: 'MEMBER_BLOCKED');
      await open(tester, '/chats/chat');
      await tester.enterText(find.byType(TextField), 'Hello');
      await tap(tester, find.text('Send'));
      expect(find.text(refusals['MEMBER_BLOCKED']!), findsOneWidget);
      expect(find.text('Hello'), findsOneWidget);
    });
  });

  group('safety and account', () {
    testWidgets('M1: a report needs a reason', (tester) async {
      await open(tester, '/member/grace');
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Report'));
      await tap(tester, find.text('Send report'));
      expect(market.calls, isEmpty);
      await tap(tester, find.text('Scam'));
      await tap(tester, find.text('Send report'));
      expect(market.calls, ['report member grace scam: ']);
    });

    testWidgets('M1: blocked members can be unblocked', (tester) async {
      await open(tester, '/me/blocked');
      await tap(tester, find.text('Unblock'));
      expect(market.calls, ['unblock grace']);
    });

    testWidgets('U2: a new name is saved', (tester) async {
      await open(tester, '/me/edit');
      await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Aline U.');
      await tap(tester, find.text('Save profile'));
      expect(market.calls.single, contains('full_name: Aline U.'));
    });

    testWidgets('U2, B18: the emails can be turned off', (tester) async {
      await open(tester, '/me/edit');
      await tap(tester, find.text('Email me'));
      await tap(tester, find.text('Save profile'));
      expect(market.calls.single, contains('wants_updates: false'));
    });

    testWidgets('U1: signing out returns to the items', (tester) async {
      await open(tester, '/me');
      await tap(tester, find.text('Sign out'));
      expect(find.text('Desk lamp'), findsOneWidget);
      expect(find.byTooltip('Sign in'), findsOneWidget);
    });

    testWidgets('B15: a suspended member is told', (tester) async {
      session = FakeSession.member(isSuspended: true);
      await open(tester, '/me');
      expect(find.textContaining('Your account is suspended'), findsOneWidget);
    });

    testWidgets('members do not get the admin page', (tester) async {
      await open(tester, '/admin');
      expect(find.text('Members'), findsNothing);
      expect(find.text('Sign out'), findsOneWidget);
    });
  });
}
