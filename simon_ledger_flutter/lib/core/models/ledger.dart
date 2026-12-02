enum LedgerCloudPolicy { localOnly, uploadRequested, cloudManaged }

class Ledger {
  int id = 0;

  int version = 1;

  late String uuid;

  late String name;

  late String baseCurrencyCode;

  // Rate to convert baseCurrency to CNY (e.g. if USD, rate might be 7.2)
  double exchangeRateToCNY = 1.0;

  /// Latest manually configured rates. Original transaction amounts never change.
  Map<String, double> currencyRatesToCny = {};

  /// Ledger-scoped categories shared with every member of a cloud ledger.
  ///
  /// Only user additions live here; built-in categories stay in code and are
  /// merged at display time so existing ledgers keep working after upgrades.
  Map<String, List<String>> customCategories = {
    'expense': <String>[],
    'income': <String>[],
  };

  List<String> customCategoriesFor(int transactionType) {
    if (transactionType == 2) return const [];
    final key = transactionType == 1 ? 'income' : 'expense';
    return List.unmodifiable(customCategories[key] ?? const <String>[]);
  }

  void replaceCustomCategories(int transactionType, List<String> categories) {
    if (transactionType == 2) return;
    final key = transactionType == 1 ? 'income' : 'expense';
    customCategories = {
      ...customCategories,
      key: normalizeCategoryNames(categories),
    };
  }

  static List<String> normalizeCategoryNames(Iterable<String> values) {
    final result = <String>[];
    for (final raw in values) {
      final name = raw.trim();
      if (name.isEmpty || result.contains(name)) continue;
      result.add(name);
    }
    return result;
  }

  static Map<String, List<String>> decodeCustomCategories(Object? value) {
    final result = <String, List<String>>{'expense': [], 'income': []};
    if (value is! Map) return result;
    for (final type in const ['expense', 'income']) {
      final raw = value[type];
      if (raw is! List) continue;
      result[type] = normalizeCategoryNames(
        raw.map((item) => item?.toString() ?? ''),
      );
    }
    return result;
  }

  Map<String, double> get effectiveCurrencyRatesToCny {
    final rates = decodeCurrencyRates(currencyRatesToCny);
    final base = baseCurrencyCode.trim().toUpperCase();
    if (base != 'CNY') {
      if (exchangeRateToCNY.isFinite && exchangeRateToCNY > 0) {
        rates[base] = exchangeRateToCNY;
      } else {
        rates.remove(base);
      }
    }
    rates['CNY'] = 1;
    return rates;
  }

  double? rateToCny(String currency) =>
      effectiveCurrencyRatesToCny[currency.trim().toUpperCase()];

  static Map<String, double> decodeCurrencyRates(Object? value) {
    if (value is! Map) return {};
    final result = <String, double>{};
    for (final entry in value.entries) {
      final code = entry.key.toString().trim().toUpperCase();
      final rate = entry.value;
      if (RegExp(r'^[A-Z][A-Z0-9]{2,15}$').hasMatch(code) &&
          rate is num &&
          rate.isFinite &&
          rate > 0) {
        result[code] = rate.toDouble();
      }
    }
    return result;
  }

  // Storing UUIDs of people associated with this ledger
  List<String> personUuids = [];

  int sortOrder = 0;

  bool isDeleted = false; // Soft delete flag

  String? role;

  int memberCount = 1;

  List<LedgerMemberSummary> members = [];

  String? syncedRemoteUuid;

  String? localAccountUuid;

  String? cacheOwnerUserUuid;

  LedgerCloudPolicy cloudPolicy = LedgerCloudPolicy.localOnly;

  bool pendingSync = false;

  bool claimPending = false;

  String? syncError;

  bool get isShared => memberCount > 1 || members.length > 1;

  bool get isLocalTemporary => !_looksLikeRemoteUuid(uuid);

  bool get hasSyncedRemoteCopy =>
      syncedRemoteUuid != null && syncedRemoteUuid!.isNotEmpty;

  bool get shouldUploadToCloud =>
      cloudPolicy == LedgerCloudPolicy.uploadRequested;

  bool get isCloudManaged =>
      cloudPolicy == LedgerCloudPolicy.cloudManaged ||
      hasSyncedRemoteCopy ||
      !isLocalTemporary;

  bool get isLocalOnly =>
      cloudPolicy == LedgerCloudPolicy.localOnly && !isCloudManaged;

  bool get isGuestLocal => localAccountUuid == null && !isCloudManaged;

  bool get isAccountOwned => localAccountUuid != null;

  String get remoteSyncUuid => hasSyncedRemoteCopy ? syncedRemoteUuid! : uuid;

  String? get normalizedRole {
    final value = role?.trim().toLowerCase();
    return value == null || value.isEmpty ? null : value;
  }

  bool get canManageSettings {
    if (!isCloudManaged) return true;
    return normalizedRole == 'owner' || normalizedRole == 'admin';
  }

  bool get canInviteMembers => canManageSettings && isCloudManaged;

  bool get canRecordTransactions {
    if (!isCloudManaged) return true;
    return switch (normalizedRole) {
      'owner' || 'admin' || 'editor' => true,
      _ => false,
    };
  }

  bool get canRemoveFromList {
    if (!isCloudManaged) return true;
    if (normalizedRole == 'owner') return true;
    return normalizedRole != null || isShared;
  }

  String get displayCode {
    final normalizedUuid = uuid.trim();
    final suffix = normalizedUuid.length <= 8
        ? normalizedUuid
        : normalizedUuid.substring(normalizedUuid.length - 8);
    return 'Simon-$suffix';
  }

  String get displayNameWithCode => '$name · $displayCode';

  bool _looksLikeRemoteUuid(String value) {
    return RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(value);
  }
}

class LedgerMemberSummary {
  const LedgerMemberSummary({
    required this.uuid,
    this.userUuid,
    this.nickname,
    this.avatar,
    this.role,
    this.version = 1,
  });

  final String uuid;
  final String? userUuid;
  final String? nickname;
  final String? avatar;
  final String? role;
  final int version;

  String get displayName {
    final value = nickname?.trim();
    return value == null || value.isEmpty ? '成员' : value;
  }

  String get displayAvatar {
    final value = avatar?.trim();
    return value == null || value.isEmpty ? '👤' : value;
  }
}
