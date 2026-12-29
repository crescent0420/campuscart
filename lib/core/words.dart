import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations, DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The three languages of the app.
enum Language {
  english('en', 'English'),
  french('fr', 'Français'),
  kinyarwanda('rw', 'Ikinyarwanda');

  const Language(this.code, this.name);
  final String code;

  /// In the language itself, so everybody finds their own.
  final String name;

  static Language? of(String? code) => values.where((language) => language.code == code).firstOrNull;
}

Map<String, String> _words = const {};

/// The sentence in the chosen language. The English sentence is the key, and
/// `{0}`, `{1}` are filled in from [values]. A sentence without a translation
/// stays English. The translations are in assets/words/.
String tr(String english, [List<Object> values = const []]) {
  final text = _words[english] ?? english;
  if (values.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{(\d)\}'), (match) => '${values[int.parse(match[1]!)]}');
}

/// The language of the app. It follows the device until somebody chooses, and
/// then remembers the choice on that device.
class Tongue extends ValueNotifier<Language> {
  Tongue([super.value = Language.english]);

  static const _key = 'language';

  static Future<Tongue> saved() async {
    String? code;
    try {
      code = await SharedPreferencesAsync().getString(_key);
    } catch (_) {
      // some private windows keep nothing
    }
    final device = WidgetsBinding.instance.platformDispatcher.locales.map((locale) => Language.of(locale.languageCode));
    final tongue = Tongue();
    await tongue._speak(Language.of(code) ?? device.nonNulls.firstOrNull ?? Language.english);
    return tongue;
  }

  Future<void> choose(Language language) async {
    await _speak(language);
    try {
      await SharedPreferencesAsync().setString(_key, language.code);
    } catch (_) {
      // The choice then lasts until the app is closed.
    }
  }

  /// Loads the words first, so the screen never shows half of each.
  Future<void> _speak(Language language) async {
    _words = language == Language.english
        ? const {}
        : (jsonDecode(await rootBundle.loadString('assets/words/${language.code}.json')) as Map).cast<String, String>();
    value = language;
  }
}

/// The words that Flutter's own buttons and menus use. Flutter knows French but
/// not Kinyarwanda, so both come from the same files as the rest.
class ButtonWords extends DefaultMaterialLocalizations {
  const ButtonWords();

  static const delegate = _Always<MaterialLocalizations>(ButtonWords());
  static const iPhoneDelegate = _Always<CupertinoLocalizations>(DefaultCupertinoLocalizations());

  @override
  String get backButtonTooltip => tr('Back');
  @override
  String get closeButtonLabel => tr('Close');
  @override
  String get closeButtonTooltip => tr('Close');
  @override
  String get copyButtonLabel => tr('Copy');
  @override
  String get cutButtonLabel => tr('Cut');
  @override
  String get pasteButtonLabel => tr('Paste');
  @override
  String get selectAllButtonLabel => tr('Select all');
  @override
  String get showMenuTooltip => tr('More');
  @override
  String get modalBarrierDismissLabel => tr('Close');
  @override
  String get licensesPageTitle => tr('Licences');
  @override
  String tabLabel({required int tabIndex, required int tabCount}) => tr('Tab {0} of {1}', [tabIndex, tabCount]);
}

class _Always<T> extends LocalizationsDelegate<T> {
  const _Always(this.words);
  final T words;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => SynchronousFuture(words);

  // The words themselves look the language up.
  @override
  bool shouldReload(_Always<T> old) => false;
}
