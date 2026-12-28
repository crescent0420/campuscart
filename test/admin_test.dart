import 'package:campuscart/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Report reportOnSale() => Report.fromJson({
  'id': 'report',
  'reason': 'not_received',
  'details': 'I never got the lamp.',
  'created_at': ago(const Duration(hours: 1)),
  'reporter': grace,
  'sale': {'id': 'sale', 'status': 'reserved', 'seller_id': 'aline', 'buyer_id': 'grace'},
});

void main() {
  late FakeMarket market;
  setUp(() => market = FakeMarket()..reports = [reportOnSale()]);

  Future<void> open(WidgetTester tester, String tab) async {
    await openApp(tester, market, FakeSession.admin(), start: '/admin');
    await tap(tester, find.text(tab));
  }

  testWidgets('A4: the real figures are shown', (tester) async {
    await open(tester, 'Reports');
    for (final figure in ['12 members', '1 item on sale', '4 completed sales', '1 open report']) {
      expect(find.text(figure, findRichText: true), findsOneWidget);
    }
  });

  testWidgets('A1, B10: agreeing with a report warns that the sale is cancelled, and needs a reason', (tester) async {
    await open(tester, 'Reports');
    await tap(tester, find.text('Agree'));
    expect(find.textContaining('The sale is cancelled'), findsOneWidget);
    await tap(tester, find.text('Agree').last);
    expect(market.calls, isEmpty);
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'The buyer has proof');
    await tap(tester, find.text('Agree').last);
    expect(market.calls, ['uphold report: The buyer has proof']);
  });

  testWidgets('A1: an admin removes a listing with a reason', (tester) async {
    await openApp(tester, market, FakeSession.admin(), start: '/listing/lamp');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.textContaining('Remove'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Fake photo');
    await tap(tester, find.text('Remove listing').last);
    expect(market.calls, ['remove lamp: Fake photo']);
  });

  testWidgets('A2: suspending a member needs a reason', (tester) async {
    await open(tester, 'Members');
    await tap(tester, find.text('Suspend'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Scam');
    await tap(tester, find.text('Suspend').last);
    expect(market.calls, ['suspend grace: Scam']);
  });

  testWidgets('A3: categories can be added and switched off', (tester) async {
    await open(tester, 'Lists');
    await tap(tester, find.text('Add category'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Sports');
    await tap(tester, find.text('Save'));
    await tap(tester, find.byType(Switch).first);
    expect(market.calls, ['add Sports to categories at 1', 'edit categories books {is_active: false}']);
  });

  testWidgets('B16: the log shows who did what and why', (tester) async {
    await open(tester, 'Log');
    expect(find.text('Suspended a member'), findsOneWidget);
    expect(find.textContaining('Sold a fake phone.'), findsOneWidget);
  });
}
