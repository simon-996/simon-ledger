import '../models/ledger.dart';
import '../network/api_client.dart';

class MemberRepository {
  MemberRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<List<LedgerMemberSummary>> list(String ledgerUuid) async {
    final members = await _apiClient.get<List<LedgerMemberSummary>>(
      '/api/ledgers/$ledgerUuid/members',
      fromJson: (json) => switch (json) {
        final List<Object?> values =>
          values
              .whereType<Map<String, dynamic>>()
              .map(_memberFromJson)
              .toList(),
        _ => const <LedgerMemberSummary>[],
      },
    );
    return members;
  }

  Future<LedgerMemberSummary> updateRole(
    String ledgerUuid,
    String memberUuid, {
    required String role,
    required int version,
  }) {
    return _apiClient.put<LedgerMemberSummary>(
      '/api/ledgers/$ledgerUuid/members/$memberUuid/role',
      data: {'role': role, 'version': version},
      idempotencyKey: 'member-role-$memberUuid-${_newOperationId()}',
      fromJson: _memberFromJson,
    );
  }

  Future<void> remove(
    String ledgerUuid,
    String memberUuid, {
    required int version,
  }) async {
    await _apiClient.deleteVoid(
      '/api/ledgers/$ledgerUuid/members/$memberUuid',
      data: {'version': version},
      idempotencyKey: 'member-remove-$memberUuid-${_newOperationId()}',
    );
  }

  Future<LedgerMemberSummary> transferOwnership(
    String ledgerUuid, {
    required String targetMemberUuid,
    required int version,
  }) {
    return _apiClient.post<LedgerMemberSummary>(
      '/api/ledgers/$ledgerUuid/transfer-ownership',
      data: {'targetMemberUuid': targetMemberUuid, 'version': version},
      idempotencyKey: 'transfer-$ledgerUuid-${_newOperationId()}',
      fromJson: _memberFromJson,
    );
  }

  static LedgerMemberSummary _memberFromJson(Object? json) {
    final map = json is Map ? json : const {};
    return LedgerMemberSummary(
      uuid: map['uuid']?.toString() ?? '',
      userUuid: map['userUuid']?.toString(),
      nickname: map['nickname']?.toString(),
      avatar: map['avatar']?.toString(),
      role: map['role']?.toString(),
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }
}

int _operationSeed = 0;

String _newOperationId() {
  _operationSeed += 1;
  return '${DateTime.now().microsecondsSinceEpoch}-$_operationSeed';
}
