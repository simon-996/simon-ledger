import 'package:shared_preferences/shared_preferences.dart';

import 'preference_scope.dart';

/// Tracks which ledgers already inherited the legacy account-level categories.
///
/// The flag matters after a user deletes every custom category: without it the
/// next app launch would treat an empty shared list as "never migrated" and
/// resurrect the deleted categories.
class LedgerCategorySeedPreference {
  const LedgerCategorySeedPreference._();

  static const key = 'bookkeeping.ledger_category_seed_v1';

  static Future<bool> isSeeded(String ledgerUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final seeded = prefs.getStringList(await PreferenceScope.key(key)) ?? [];
    return seeded.contains(ledgerUuid);
  }

  static Future<void> markSeeded(String ledgerUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await PreferenceScope.key(key);
    final seeded = prefs.getStringList(scopedKey) ?? <String>[];
    if (seeded.contains(ledgerUuid)) return;
    await prefs.setStringList(scopedKey, [...seeded, ledgerUuid]);
  }
}
