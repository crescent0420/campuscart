import 'dart:convert';
import 'dart:io';

import 'package:campuscart/core/messages.dart';
import 'package:campuscart/core/words.dart';
import 'package:campuscart/data/market.dart';
import 'package:campuscart/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

const _text = r"'((?:[^'\\]|\\.)*)'";

/// The code of the app, with sentences that are split over lines joined again.
final _code = [for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) file.readAsStringSync()]
    .join('\n')
    .replaceAll(RegExp(r"(?<=[^\\(,\s])'\s*\n\s*'"), '');

/// Every sentence the app can ask a translation for.
Set<String> _asked() => {
  for (final match in RegExp('\\btr\\(\\s*$_text').allMatches(_code)) match[1]!,
  for (final match in RegExp('\\bcount\\([^,]+,\\s*$_text,\\s*$_text').allMatches(_code)) ...[match[1]!, match[2]!],
  ...refusals.values,
  ...accountErrors.values,
  ...reportReasons.values,
  'Something in the form is too short, too long or out of range.', 'You cannot do this.',
  // Still in English here, because no test has chosen a language yet.
  for (final condition in Condition.values) condition.label,
  for (final status in ListingStatus.values) status.label,
  for (final sort in SortBy.values) sort.label,
  for (var month = 1; month <= 12; month++)
    RegExp("'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)'").allMatches(_code).elementAt(month - 1)[1]!,
  'Browse', 'Saved', 'Chats', 'Me', 'Password', 'New password', 'Seller', 'Buyer', 'Used', 'New', //
  'open', 'accepted', 'declined', 'withdrawn', 'expired',
  '{0} from {1} rating', '{0} from {1} ratings',
  // The names that the database starts with.
  'Books', 'Clothing', 'Electronics', 'Furniture', 'Others',
}.map((sentence) => sentence.replaceAll(r"\'", "'")).toSet();

Map<String, String> _words(Language language) =>
    (jsonDecode(File('assets/words/${language.code}.json').readAsStringSync()) as Map).cast();

List<String> _gaps(String sentence) => [for (final gap in RegExp(r'\{\d\}').allMatches(sentence)) gap[0]!]..sort();

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  final asked = _asked();

  for (final language in [Language.french, Language.kinyarwanda]) {
    test('U3: every sentence of the app has a translation in ${language.name}', () {
      final words = _words(language);
      expect(
        asked.difference(words.keys.toSet()),
        isEmpty,
        reason: 'write these in assets/words/${language.code}.json',
      );
      expect(words.keys.toSet().difference(asked), isEmpty, reason: 'the app no longer uses these');
      for (final MapEntry(key: english, value: translation) in words.entries) {
        expect(translation.trim(), isNotEmpty, reason: english);
        expect(_gaps(translation), _gaps(english), reason: 'the names and numbers in "$english"');
      }
    });
  }

  testWidgets('U3: somebody chooses a language, and the open page changes at once', (tester) async {
    // Reads the files once, because a test cannot wait for a file after a tap.
    await speak(tester, Language.french);
    await speak(tester, Language.kinyarwanda);
    final tongue = await speak(tester, Language.english);
    await openApp(tester, FakeMarket(), FakeSession(), tongue: tongue);
    expect(find.text('Browse'), findsOneWidget);

    Future<void> choose(String menu, String name) async {
      await tap(tester, find.byTooltip(menu));
      await tap(tester, find.text(name).last);
      // The new words arrive a moment after the tap.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await settle(tester);
    }

    await choose('Language', 'Ikinyarwanda');
    expect(find.text('Ibigurishwa'), findsOneWidget);
    expect(find.text('Browse'), findsNothing);
    expect(find.text('Shaka ibyo ukeneye kuri kampisi'), findsOneWidget);

    await choose('Ururimi (Language)', 'Français');
    expect(find.text("Trouvez ce qu'il vous faut sur le campus"), findsOneWidget);
    expect((await tester.runAsync(Tongue.saved))!.value, Language.french, reason: 'still French at the next visit');

    await choose('Langue (Language)', 'English');
    expect(find.text('Find what you need on campus'), findsOneWidget);
  });

  testWidgets('U3, B18: the language of a member is saved for their emails, once', (tester) async {
    final market = FakeMarket();
    final tongue = await speak(tester, Language.french);
    await openApp(tester, market, FakeSession.member(), tongue: tongue);
    await openApp(tester, market, FakeSession(), tongue: tongue);
    expect(market.calls.where((call) => call.contains('language')), ['profile {language: fr}']);
  });

  test('U3: without a choice the app speaks the first language of the device that it knows', () async {
    final device = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    addTearDown(device.clearLocalesTestValue);
    addTearDown(() => Tongue().choose(Language.english));
    device.localesTestValue = const [Locale('sw'), Locale('fr', 'CA'), Locale('en')];
    expect((await Tongue.saved()).value, Language.french);
    device.localesTestValue = const [Locale('sw')];
    expect((await Tongue.saved()).value, Language.english);
  });
}
