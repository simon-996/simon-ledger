class AccountDeletionPreview {
  const AccountDeletionPreview({
    required this.userUuid,
    required this.nickname,
    required this.account,
    required this.fingerprint,
    required this.ownedLedgers,
    required this.joinedLedgers,
    required this.summary,
  });

  final String userUuid;
  final String nickname;
  final String account;
  final String fingerprint;
  final List<AccountDeletionLedger> ownedLedgers;
  final List<AccountDeletionLedger> joinedLedgers;
  final AccountDeletionSummary summary;

  factory AccountDeletionPreview.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return AccountDeletionPreview(
      userUuid: map['userUuid']?.toString() ?? '',
      nickname: map['nickname']?.toString() ?? '',
      account: map['account']?.toString() ?? '',
      fingerprint: map['fingerprint']?.toString() ?? '',
      ownedLedgers: _ledgers(map['ownedLedgers']),
      joinedLedgers: _ledgers(map['joinedLedgers']),
      summary: AccountDeletionSummary.fromJson(map['summary']),
    );
  }

  static List<AccountDeletionLedger> _ledgers(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<String, dynamic>>()
        .map(AccountDeletionLedger.fromJson)
        .toList();
  }
}

class AccountDeletionLedger {
  const AccountDeletionLedger({
    required this.uuid,
    required this.name,
    required this.deleted,
    required this.action,
    required this.successors,
    required this.memberCount,
    required this.personCount,
    required this.transactionCount,
    required this.retainedMemberCount,
    required this.deletedMemberCount,
    required this.retainedPersonCount,
    required this.deletedPersonCount,
    required this.retainedTransactionCount,
    required this.deletedTransactionCount,
  });

  final String uuid;
  final String name;
  final bool deleted;
  final String action;
  final List<AccountDeletionMember> successors;
  final int memberCount;
  final int personCount;
  final int transactionCount;
  final int retainedMemberCount;
  final int deletedMemberCount;
  final int retainedPersonCount;
  final int deletedPersonCount;
  final int retainedTransactionCount;
  final int deletedTransactionCount;

  bool get transfersOwnership => action == 'TRANSFER';
  bool get deletesLedger => action == 'DELETE';

  factory AccountDeletionLedger.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    final successorValues = map['successors'];
    final successors = successorValues is List
        ? successorValues
              .whereType<Map<String, dynamic>>()
              .map(AccountDeletionMember.fromJson)
              .toList()
        : const <AccountDeletionMember>[];
    return AccountDeletionLedger(
      uuid: map['uuid']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      deleted: map['deleted'] == true,
      action: map['action']?.toString() ?? 'DETACH',
      successors: successors,
      memberCount: _int(map['memberCount']),
      personCount: _int(map['personCount']),
      transactionCount: _int(map['transactionCount']),
      retainedMemberCount: _int(map['retainedMemberCount']),
      deletedMemberCount: _int(map['deletedMemberCount']),
      retainedPersonCount: _int(map['retainedPersonCount']),
      deletedPersonCount: _int(map['deletedPersonCount']),
      retainedTransactionCount: _int(map['retainedTransactionCount']),
      deletedTransactionCount: _int(map['deletedTransactionCount']),
    );
  }

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;
}

class AccountDeletionMember {
  const AccountDeletionMember({
    required this.userUuid,
    required this.nickname,
    this.account,
    this.role,
  });

  final String userUuid;
  final String nickname;
  final String? account;
  final String? role;

  factory AccountDeletionMember.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return AccountDeletionMember(
      userUuid: map['userUuid']?.toString() ?? '',
      nickname: map['nickname']?.toString() ?? '',
      account: map['account']?.toString(),
      role: map['role']?.toString(),
    );
  }
}

class AccountDeletionSummary {
  const AccountDeletionSummary({
    required this.ledgersToTransfer,
    required this.ledgersToDelete,
    required this.otherLedgers,
    required this.peopleToKeep,
    required this.peopleToDelete,
    required this.transactionsToKeep,
    required this.transactionsToDelete,
  });

  final int ledgersToTransfer;
  final int ledgersToDelete;
  final int otherLedgers;
  final int peopleToKeep;
  final int peopleToDelete;
  final int transactionsToKeep;
  final int transactionsToDelete;

  factory AccountDeletionSummary.fromJson(Object? json) {
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return AccountDeletionSummary(
      ledgersToTransfer: AccountDeletionLedger._int(map['ledgersToTransfer']),
      ledgersToDelete: AccountDeletionLedger._int(map['ledgersToDelete']),
      otherLedgers: AccountDeletionLedger._int(map['otherLedgers']),
      peopleToKeep: AccountDeletionLedger._int(map['peopleToKeep']),
      peopleToDelete: AccountDeletionLedger._int(map['peopleToDelete']),
      transactionsToKeep: AccountDeletionLedger._int(map['transactionsToKeep']),
      transactionsToDelete: AccountDeletionLedger._int(
        map['transactionsToDelete'],
      ),
    );
  }
}
