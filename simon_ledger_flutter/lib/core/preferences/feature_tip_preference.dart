import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which one-off feature tips a guest or account has already used.
///
/// Keys are scoped exactly like other local preferences so a guest who later
/// signs in still sees the tips for the signed-in account.
abstract final class FeatureTipPreference {
  static const keyPrefix = 'feature_tip';

  static Future<bool> hasSeen(String? accountUuid, String tipId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(accountUuid, tipId)) ?? false;
  }

  static Future<void> markSeen(String? accountUuid, String tipId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(accountUuid, tipId), true);
  }

  static String _key(String? accountUuid, String tipId) {
    final scope = accountUuid?.trim();
    final normalizedScope = scope == null || scope.isEmpty ? 'guest' : scope;
    return '$keyPrefix.$normalizedScope.$tipId.v1';
  }
}
