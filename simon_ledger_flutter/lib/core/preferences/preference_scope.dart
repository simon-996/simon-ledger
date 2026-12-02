import '../network/token_store.dart';

/// SharedPreferences keys must never cross the local guest/account boundary.
///
/// Guest data keeps the historical base key; signed-in accounts append their
/// account uuid. Existing unscoped values are intentionally not migrated into
/// an account: a guest draft must not become another account's draft.
abstract final class PreferenceScope {
  static Future<String> key(String base) async {
    final accountUuid = await TokenStore().readAccountUuid();
    final normalized = accountUuid?.trim() ?? '';
    if (normalized.isEmpty) return base;
    return '$base.account.$normalized';
  }
}
