import 'package:shared_preferences/shared_preferences.dart';

import 'preference_scope.dart';

class LastSelectedLedgerPreference {
  const LastSelectedLedgerPreference._();

  static const key = 'last_selected_ledger_uuid';

  static Future<String?> getUuid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(await PreferenceScope.key(key));
  }

  static Future<void> setUuid(String uuid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(await PreferenceScope.key(key), uuid);
  }

  static Future<void> clearIfMatches(String uuid) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await PreferenceScope.key(key);
    if (prefs.getString(scopedKey) == uuid) {
      await prefs.remove(scopedKey);
    }
  }
}
