import 'package:campuscart/core/look.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  Brightness shown(WidgetTester tester) => Theme.of(tester.element(find.text('CampusCart'))).brightness;

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('a guest with a dark device can switch to light mode and back, $size', (tester) async {
      await openApp(tester, FakeMarket(), FakeSession(), size: size, brightness: Brightness.dark);
      expect(shown(tester), Brightness.dark, reason: 'follows the device first');

      await tap(tester, find.byTooltip('Light mode'));
      expect(shown(tester), Brightness.light);
      expect((await Look.saved()).value, ThemeMode.light, reason: 'still light at the next visit');

      await tap(tester, find.byTooltip('Dark mode'));
      expect(shown(tester), Brightness.dark);
      expect((await Look.saved()).value, ThemeMode.dark);
    });
  }

  test('without a choice the app follows the device', () async {
    expect((await Look.saved()).value, ThemeMode.system);
  });

  testWidgets('a device that keeps nothing can still switch', (tester) async {
    SharedPreferencesAsyncPlatform.instance = null;
    await openApp(tester, FakeMarket(), FakeSession());
    await tap(tester, find.byTooltip('Dark mode'));
    expect(shown(tester), Brightness.dark);
    expect((await Look.saved()).value, ThemeMode.system);
  });
}
