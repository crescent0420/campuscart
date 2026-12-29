import 'package:campuscart/widgets/common.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  Future<void> turnWheel(WidgetTester tester, Offset place, double down) async {
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(place);
    await tester.sendEventToBinding(mouse.scroll(Offset(0, down)));
    await settle(tester);
  }

  double titleAt(WidgetTester tester) => tester.getTopLeft(find.text('What are you selling?')).dy;

  testWidgets('the mouse wheel moves the page over the form and over the empty sides', (tester) async {
    final session = FakeSession.member();
    await openApp(tester, FakeMarket(), session, start: '/sell', size: const Size(1280, 600));
    final start = titleAt(tester);

    await turnWheel(tester, const Offset(60, 400), 100);
    expect(titleAt(tester), start - 100, reason: 'left of the form');
    await turnWheel(tester, const Offset(1220, 400), -100);
    expect(titleAt(tester), start, reason: 'right of the form');
    await turnWheel(tester, const Offset(640, 100), 100);
    expect(titleAt(tester), start - 100, reason: 'over the form, once and not twice');
  });

  testWidgets('a chat moves the same way over its messages and over the empty sides', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Centered(
          child: ListView(
            reverse: true,
            children: [for (var i = 0; i < 40; i++) SizedBox(height: 50, child: Text('$i'))],
          ),
        ),
      ),
    );
    final start = tester.getTopLeft(find.text('5')).dy;
    await turnWheel(tester, const Offset(10, 300), -100);
    expect(tester.getTopLeft(find.text('5')).dy, start + 100);
    await turnWheel(tester, const Offset(400, 300), 100);
    expect(tester.getTopLeft(find.text('5')).dy, start);
  });
}
