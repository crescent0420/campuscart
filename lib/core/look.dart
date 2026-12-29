import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light or dark. The app follows the device until somebody chooses, and then
/// remembers the choice on that device.
class Look extends ValueNotifier<ThemeMode> {
  Look([super.value = ThemeMode.system]);

  static const _key = 'look';

  static Future<Look> saved() async {
    try {
      final name = await SharedPreferencesAsync().getString(_key);
      return Look(ThemeMode.values.asNameMap()[name] ?? ThemeMode.system);
    } catch (_) {
      return Look(); // some private windows keep nothing
    }
  }

  Future<void> choose(ThemeMode mode) async {
    value = mode;
    try {
      await SharedPreferencesAsync().setString(_key, mode.name);
    } catch (_) {
      // The choice then lasts until the app is closed.
    }
  }
}
