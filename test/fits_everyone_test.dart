import 'package:campuscart/core/words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'admin_test.dart' show reportOnSale;
import 'fakes.dart';
import 'member_test.dart' as member;

/// The quality promises: small screens, large text, screen readers, and
/// colours that can be read in light and dark mode.
void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  FakeMarket market() => FakeMarket()
    ..offers = [member.offer('one', 7000)]
    ..sales = [
      member.sale(),
      member.sale(iSell: false, isHandedOver: true),
      member.sale(status: 'completed', completed: const Duration(days: 1)),
      member.sale(status: 'cancelled'),
    ]
    ..chats = [member.chat(isUnread: true)]
    ..chatMessages = [member.message('2', 'aline', 'Yes'), member.message('1', 'grace', 'Is it still there?')]
    ..reports = [reportOnSale()];

  final pages = {
    for (final page in ['/', '/listing/lamp', '/sign-in', '/sign-up', '/confirm?email=a@ur.ac.rw', '/reset-password'])
      page: FakeSession.new,
    for (final page in [
      '/listing/bike',
      '/listing/lamp/edit',
      '/sell',
      '/member/grace',
      '/saved',
      '/chats',
      '/chats/chat',
      '/me',
      '/me/edit',
      '/me/listings',
      '/me/offers',
      '/me/sales',
      '/me/blocked',
    ])
      '$page ': FakeSession.member,
    '/admin': FakeSession.admin,
  };

  for (final MapEntry(key: page, value: session) in pages.entries) {
    for (final language in Language.values) {
      testWidgets('U3: $page fits on small and large screens in ${language.name}, also with large text', (
        tester,
      ) async {
        final tongue = await speak(tester, language);
        for (final (size, text) in const [(Size(360, 640), 1.0), (Size(360, 640), 2.0), (Size(1440, 900), 1.0)]) {
          await openApp(tester, market(), session(), start: page.trim(), size: size, text: text, tongue: tongue);
          expect(tester.takeException(), isNull, reason: '$size, text x$text');
        }
      });
    }

    testWidgets('$page can be read, heard and touched by everyone', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        await openApp(tester, market(), session(), start: page.trim(), brightness: brightness);
        await expectLater(tester, meetsGuideline(textContrastGuideline), reason: brightness.name);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: brightness.name);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: brightness.name);
      }
      handle.dispose();
    });
  }
}
