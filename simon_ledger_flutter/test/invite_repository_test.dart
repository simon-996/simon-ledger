import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/invite_repository.dart';

void main() {
  test('invite preview parses ledger details and shared members', () {
    final invite = LedgerInvite.fromJson(_inviteJson);

    expect(invite.code, 'ABCD1234');
    expect(invite.ledgerBaseCurrencyCode, 'USD');
    expect(invite.ledgerMemberCount, 2);
    expect(invite.ledgerMembers.first.displayName, 'Simon');
    expect(invite.ledgerMembers.last.displayAvatar, '👤');
    expect(invite.remainingUses, 18);
    expect(invite.isUsable, isTrue);
    expect(invite.ledgerDisplayCode, 'Simon-12345678');
    expect(invite.uuid, 'invite-uuid');
    expect(invite.claimablePeople.single.name, '小林');
  });

  test(
    'preview normalizes the invitation code before requesting details',
    () async {
      final apiClient = _InviteApiClient();
      final repository = InviteRepository(apiClient);

      await repository.preview('  abcd1234 ');

      expect(apiClient.requestedPath, '/api/invites/ABCD1234');
    },
  );

  test(
    'current invite returns null when server has no usable invite',
    () async {
      final apiClient = _InviteApiClient(nextGetJson: null);
      final repository = InviteRepository(apiClient);

      final invite = await repository.getCurrentInvite('ledger-uuid');

      expect(invite, isNull);
      expect(
        apiClient.requestedPath,
        '/api/ledgers/ledger-uuid/invites/current',
      );
    },
  );

  test('regenerate invite sends selected days and max uses', () async {
    final apiClient = _InviteApiClient();
    final repository = InviteRepository(apiClient);

    await repository.regenerateInvite('ledger-uuid', days: 3, maxUses: 5);

    expect(
      apiClient.requestedPath,
      '/api/ledgers/ledger-uuid/invites/regenerate',
    );
    expect(apiClient.requestedData, {
      'role': 'editor',
      'days': 3,
      'maxUses': 5,
    });
    expect(apiClient.requestedIdempotencyKey, startsWith('regenerate-invite-'));
  });

  test('regenerate invite forwards a caller-owned operation id', () async {
    final apiClient = _InviteApiClient();
    final repository = InviteRepository(apiClient);

    await repository.regenerateInvite(
      'ledger-uuid',
      days: 3,
      maxUses: 5,
      operationId: 'retry-safe-operation',
    );

    expect(apiClient.requestedIdempotencyKey, 'retry-safe-operation');
  });

  test('exhausted invite cannot be joined', () {
    final invite = LedgerInvite.fromJson({..._inviteJson, 'usedCount': 20});

    expect(invite.isUsable, isFalse);
    expect(invite.unavailableReason, '该邀请码的使用次数已达上限');
  });

  test('join restores a locally hidden ledger', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = _inviteJson['ledgerUuid'].toString()
        ..name = 'hidden'
        ..baseCurrencyCode = 'CNY'
        ..isDeleted = true
        ..pendingSync = true
        ..syncError = 'offline',
    );
    final repository = InviteRepository(_InviteApiClient(), database: database);

    await repository.join('abcd1234');

    final ledger = (await database.getAllLedgers()).single;
    expect(ledger.uuid, _inviteJson['ledgerUuid']);
    expect(ledger.isDeleted, isFalse);
    expect(ledger.pendingSync, isFalse);
    expect(ledger.syncError, isNull);
  });

  test(
    'join accepts the complete envelope and caches the linked person',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService(
        scope: const LocalDataScope.account('remote-user'),
      );
      final apiClient = _InviteApiClient(nextPostJson: _completeJoinJson);
      final repository = InviteRepository(apiClient, database: database);

      final invite = await repository.join('abcd1234');

      expect(invite.ledgerUuid, 'remote-ledger');
      expect(apiClient.requestedIdempotencyKey, startsWith('join-invite-v2-'));
      final people = await database.getAllPeople(includeDeleted: true);
      expect(people.single.uuid, 'remote-person');
    },
  );

  test('join sends the claimable person uuid in the request body', () async {
    final apiClient = _InviteApiClient(nextPostJson: _completeJoinJson);
    final repository = InviteRepository(apiClient);

    await repository.join('abcd1234', claimPersonUuid: 'person-claim');

    expect(apiClient.requestedData, {'claimPersonUuid': 'person-claim'});
  });

  test('revoke calls the invite-specific delete endpoint', () async {
    final apiClient = _InviteApiClient();
    final repository = InviteRepository(apiClient);

    await repository.revokeInvite('ledger-uuid', 'invite-uuid');

    expect(
      apiClient.deletedPath,
      '/api/ledgers/ledger-uuid/invites/invite-uuid',
    );
  });

  test(
    'join aborts before cache write when the account changes mid-request',
    () async {
      final tokenStore = _ChangingTokenStore();
      final repository = InviteRepository(
        _InviteApiClient(nextPostJson: _completeJoinJson),
        tokenStore: tokenStore,
      );

      expect(repository.join('abcd1234'), throwsStateError);
    },
  );
}

final _inviteJson = <String, dynamic>{
  'uuid': 'invite-uuid',
  'code': 'ABCD1234',
  'ledgerUuid': '00000000000000000000000012345678',
  'ledgerName': '旅行账本',
  'ledgerBaseCurrencyCode': 'USD',
  'ledgerMemberCount': 2,
  'ledgerMembers': [
    {'nickname': 'Simon', 'avatar': '😎', 'role': 'owner'},
    {'nickname': '', 'avatar': '', 'role': 'editor'},
  ],
  'role': 'editor',
  'maxUses': 20,
  'usedCount': 2,
  'expiresAt': '2026-06-09T20:00:00',
  'expired': false,
  'disabled': false,
  'claimablePeople': [
    {'uuid': 'person-claim', 'name': '小林', 'avatar': '🙂'},
  ],
};

const _defaultGetJson = Object();

class _InviteApiClient extends ApiClient {
  _InviteApiClient({
    this.nextGetJson = _defaultGetJson,
    this.nextPostJson = _defaultPostJson,
  }) : super(tokenStore: TokenStore());

  final Object? nextGetJson;
  final Object? nextPostJson;
  String? requestedPath;
  Object? requestedData;
  String? requestedIdempotencyKey;
  String? deletedPath;

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    requestedPath = path;
    final json = identical(nextGetJson, _defaultGetJson)
        ? _inviteJson
        : nextGetJson;
    return fromJson!(json);
  }

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) async {
    requestedPath = path;
    requestedData = data;
    requestedIdempotencyKey = idempotencyKey;
    final json = identical(nextPostJson, _defaultPostJson)
        ? _inviteJson
        : nextPostJson;
    return fromJson!(json);
  }

  @override
  Future<void> deleteVoid(
    String path, {
    Object? data,
    String? idempotencyKey,
  }) async {
    deletedPath = path;
  }
}

class _ChangingTokenStore extends TokenStore {
  int _tokenReads = 0;
  int _accountReads = 0;

  @override
  Future<AuthToken?> read() async {
    final value = _tokenReads++ == 0 ? 'before' : 'after';
    return AuthToken(name: 'token', value: value);
  }

  @override
  Future<String?> readAccountUuid() async {
    return _accountReads++ == 0 ? 'user-before' : 'user-after';
  }
}

const _defaultPostJson = Object();

final _completeJoinJson = <String, dynamic>{
  ..._inviteJson,
  'invite': {..._inviteJson, 'ledgerUuid': 'remote-ledger'},
  'ledger': {
    'uuid': 'remote-ledger',
    'name': '旅行账本',
    'baseCurrencyCode': 'CNY',
    'exchangeRateToCny': 1,
    'version': 2,
    'role': 'editor',
    'memberCount': 1,
    'members': [],
  },
  'member': {
    'uuid': 'remote-member',
    'userUuid': 'remote-user',
    'nickname': 'Simon',
    'avatar': '😎',
    'role': 'editor',
    'status': 1,
    'version': 1,
  },
  'person': {
    'uuid': 'remote-person',
    'ledgerUuid': 'remote-ledger',
    'linkedUserUuid': 'remote-user',
    'name': 'Simon',
    'avatar': '😎',
    'version': 1,
  },
};
