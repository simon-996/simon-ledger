import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/conflict_record.dart';
import 'package:simon_ledger_flutter/core/preferences/local_profile_store.dart';
import 'package:simon_ledger_flutter/core/services/conflict_snapshot_codec.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/models/invite_join_result.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/api_exception.dart';
import 'package:simon_ledger_flutter/core/services/conflict_coordinator.dart';
import 'package:simon_ledger_flutter/core/services/conflict_store.dart';
import 'package:simon_ledger_flutter/core/services/sync_identity_resolver.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/ledger_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/transaction_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/person_repository.dart';
import 'package:simon_ledger_flutter/core/services/invite_join_cache.dart';

const ledgerId = '11111111111111111111111111111111';
const personId = '22222222222222222222222222222222';
const transactionId = '33333333333333333333333333333333';
const accountA = 'account-a';
Ledger ledger({String uuid = ledgerId}) => Ledger()
  ..uuid = uuid
  ..name = 'Old name'
  ..baseCurrencyCode = 'USD'
  ..exchangeRateToCNY = 7
  ..localAccountUuid = accountA
  ..cacheOwnerUserUuid = accountA
  ..role = 'owner'
  ..cloudPolicy = LedgerCloudPolicy.cloudManaged
  ..personUuids = [personId];
Map<String, dynamic> get remoteLedger => {
  'uuid': ledgerId,
  'name': 'New name',
  'baseCurrencyCode': 'USD',
  'exchangeRateToCny': 8,
  'version': 2,
  'role': 'owner',
};
Map<String, dynamic> get remotePerson => {
  'uuid': personId,
  'name': 'Remote old name',
  'avatar': 'a',
  'version': 1,
};

class FakeApi extends ApiClient {
  FakeApi({this.gate, this.withPeople = false, this.transactions = false})
    : super(tokenStore: TokenStore());
  final Completer<void>? gate;
  final bool withPeople;
  final bool transactions;
  final started = Completer<void>();
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    if (path == '/api/ledgers') {
      if (!started.isCompleted) started.complete();
      if (gate != null) await gate!.future;
      return fromJson!([remoteLedger]);
    }
    if (path == '/api/ledgers/people') {
      return fromJson!({
        ledgerId: withPeople ? [remotePerson] : [],
      });
    }
    if (path.endsWith('/transactions')) {
      return fromJson!({'records': [], 'total': 0});
    }
    throw StateError('Unexpected GET $path');
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('audit: soft deleting a person persists deletion', () async {
    final db = DatabaseService();
    await db.savePerson(
      Person()
        ..uuid = 'local-person'
        ..name = 'Alice'
        ..avatar = 'a',
    );
    await db.deletePerson('local-person');
    expect(
      (await db.getAllPeople()).map((p) => '${p.uuid}:${p.isDeleted}').toList(),
      isEmpty,
    );
  });
  test('audit: ledger list refresh preserves pending person edit', () async {
    final db = DatabaseService(scope: const LocalDataScope.account(accountA));
    final tokenStore = TokenStore();
    await tokenStore.saveAccountUuid(accountA);
    await db.saveLedger(ledger());
    await db.savePerson(
      Person()
        ..uuid = personId
        ..localAccountUuid = accountA
        ..name = 'Unsynced new name'
        ..avatar = 'a'
        ..pendingSync = true
        ..pendingLedgerUuid = ledgerId,
    );
    await RemoteLedgerRepository(
      apiClient: FakeApi(withPeople: true),
      database: db,
      tokenStore: tokenStore,
    ).getAllLedgers();
    final person = (await db.getAllPeople()).single;
    expect((person.name, person.pendingSync), ('Unsynced new name', true));
  });
  test(
    'audit: imported local identity receives remote exchange rate',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final tokenStore = TokenStore();
      await tokenStore.saveAccountUuid(accountA);
      await db.saveLedger(
        ledger(uuid: 'local-ledger')..syncedRemoteUuid = ledgerId,
      );
      final result = await RemoteLedgerRepository(
        apiClient: FakeApi(),
        database: db,
        tokenStore: tokenStore,
      ).getAllLedgers();
      expect(result.single.exchangeRateToCNY, 8);
      expect(result.single.version, 2);
    },
  );
  test(
    'audit: remote deleted transaction removed from offline cache',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      await db.saveLedger(ledger());
      await db.saveTransaction(
        TransactionRecord()
          ..uuid = transactionId
          ..ledgerUuid = ledgerId
          ..amount = 50
          ..currencyCode = 'CNY'
          ..category = 'food'
          ..note = ''
          ..createdAt = DateTime(2026)
          ..localAccountUuid = accountA,
      );
      final repository = RemoteTransactionRepository(
        apiClient: FakeApi(),
        database: db,
      );
      expect(await repository.getTransactionsForLedger(ledgerId), isEmpty);
      expect(
        (await repository.getCachedTransactionsForLedger(
          ledgerId,
        )).map((t) => '${t.uuid}:${t.amount}').toList(),
        isEmpty,
      );
    },
  );
  test('audit: delayed A ledger response cannot be persisted to B', () async {
    final dbA = DatabaseService(scope: const LocalDataScope.account(accountA));
    final tokens = TokenStore();
    await tokens.saveAccountUuid(accountA);
    final gate = Completer<void>();
    final api = FakeApi(gate: gate);
    final future = RemoteLedgerRepository(
      apiClient: api,
      database: dbA,
      tokenStore: tokens,
    ).getAllLedgers();
    await api.started.future;
    await tokens.saveAccountUuid('account-b');
    gate.complete();
    await future;
    final dbB = DatabaseService(
      scope: const LocalDataScope.account('account-b'),
    );
    expect(
      (await dbB.getAllLedgers())
          .map((l) => '${l.uuid}:${l.localAccountUuid}')
          .toList(),
      isEmpty,
    );
  });
  test(
    'audit: joined person and ledger are not written to guest scope',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final result = InviteJoinResult.fromJson({
        'invite': {
          'code': 'ABC',
          'ledgerUuid': ledgerId,
          'ledgerName': 'Private',
          'role': 'editor',
          'expiresAt': '2027-01-01',
        },
        'ledger': {...remoteLedger, 'role': 'editor'},
        'member': {
          'uuid': 'member',
          'userUuid': accountA,
          'status': 1,
          'version': 1,
          'role': 'editor',
        },
        'person': {
          ...remotePerson,
          'ledgerUuid': ledgerId,
          'linkedUserUuid': accountA,
        },
      });
      expect(result.isValid, isTrue);
      await InviteJoinCache(db).apply(result, accountUuid: accountA);
      final guest = DatabaseService();
      expect(
        {
          'people': (await guest.getAllPeople())
              .map((p) => '${p.uuid}:${p.localAccountUuid}')
              .toList(),
          'ledgers': (await guest.getAllLedgers())
              .map((l) => '${l.uuid}:${l.localAccountUuid}')
              .toList(),
        },
        {'people': [], 'ledgers': []},
      );
    },
  );
  test('audit: concurrent local people writes preserve both records', () async {
    final db = DatabaseService();
    await db.init();
    await Future.wait([
      db.savePerson(
        Person()
          ..uuid = 'a'
          ..name = 'A'
          ..avatar = 'a',
      ),
      db.savePerson(
        Person()
          ..uuid = 'b'
          ..name = 'B'
          ..avatar = 'b',
      ),
    ]);
    expect(
      (await db.getAllPeople()).map((person) => person.uuid),
      containsAll(['a', 'b']),
    );
  });

  test(
    'concurrent writes from separate database instances preserve all entities',
    () async {
      final left = DatabaseService();
      final right = DatabaseService();
      await Future.wait([
        left.savePerson(
          Person()
            ..uuid = 'left'
            ..name = 'Left',
        ),
        right.savePerson(
          Person()
            ..uuid = 'right'
            ..name = 'Right',
        ),
        left.saveLedger(ledger(uuid: 'left-ledger')..localAccountUuid = null),
        right.saveLedger(ledger(uuid: 'right-ledger')..localAccountUuid = null),
        left.saveTransaction(tx('left')),
        right.saveTransaction(tx('right')),
      ]);
      expect(
        (await left.getAllPeople()).map((p) => p.uuid),
        containsAll(['left', 'right']),
      );
      expect(await left.getAllLedgers(), hasLength(2));
      expect(await left.getTransactionsForLedger(ledgerId), hasLength(2));
    },
  );
  test(
    'refresh preserves person conflict after pending flag has been cleared',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final tokens = TokenStore();
      await tokens.saveAccountUuid(accountA);
      await db.saveLedger(ledger());
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'Conflict edit',
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'local_store.account.$accountA.conflicts.v2',
        jsonEncode([
          {
            'accountUuid': accountA,
            'entityType': 'person',
            'localUuid': personId,
            'remoteUuid': personId,
          },
        ]),
      );
      await RemoteLedgerRepository(
        apiClient: FakeApi(withPeople: true),
        database: db,
        tokenStore: tokens,
      ).getAllLedgers();
      expect((await db.getAllPeople()).single.name, 'Conflict edit');
    },
  );
  test('partial pagination never removes cached transactions', () async {
    final db = DatabaseService();
    await db.saveLedger(ledger()..localAccountUuid = null);
    await db.saveTransaction(tx(transactionId));
    final repository = RemoteTransactionRepository(
      apiClient: PartialApi(),
      database: db,
    );
    await repository.getTransactionsForLedger(ledgerId);
    expect(
      (await db.getTransactionsForLedger(ledgerId)).map((t) => t.uuid),
      contains(transactionId),
    );
  });
  test('a delayed refresh preserves a new pending edit', () async {
    final db = DatabaseService(scope: const LocalDataScope.account(accountA));
    final tokens = TokenStore();
    await tokens.saveAccountUuid(accountA);
    await db.saveLedger(ledger());
    final api = DelayedPeopleApi();
    final future = RemoteLedgerRepository(
      apiClient: api,
      database: db,
      tokenStore: tokens,
    ).getAllLedgers();
    await api.peopleStarted.future;
    await db.savePerson(
      Person()
        ..uuid = personId
        ..name = 'New local edit'
        ..localAccountUuid = accountA
        ..pendingSync = true
        ..pendingLedgerUuid = ledgerId,
    );
    api.peopleGate.complete();
    await future;
    expect((await db.getAllPeople()).single.name, 'New local edit');
  });
  test(
    'a delayed ledger update response preserves a newer pending edit',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final tokens = TokenStore();
      await tokens.saveAccountUuid(accountA);
      await db.saveLedger(
        ledger()
          ..pendingSync = true
          ..name = 'First edit',
      );
      final api = DelayedUpdateApi();
      final future = RemoteLedgerRepository(
        apiClient: api,
        database: db,
        tokenStore: tokens,
      ).syncPendingWrites();
      await api.started.future;
      await db.saveLedger(
        ledger()
          ..pendingSync = true
          ..name = 'Second edit',
      );
      api.updateGate.complete();
      await future;
      final cached = (await db.getAllLedgers()).single;
      expect(
        (cached.name, cached.pendingSync, cached.version),
        ('Second edit', true, 2),
      );
    },
  );
  test(
    'a delayed person update response preserves a newer pending edit',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      await db.saveLedger(ledger());
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'First edit'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      final api = DelayedUpdateApi();
      final future = RemotePersonRepository(
        apiClient: api,
        database: db,
        ledgerRepository: LocalLedgerRepository(db),
      ).syncPendingPeople(ledgerId);
      await api.started.future;
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'Second edit'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      api.updateGate.complete();
      await future;
      final cached = (await db.getAllPeople()).single;
      expect(
        (cached.name, cached.pendingSync, cached.version),
        ('Second edit', true, 2),
      );
    },
  );
  test('legacy guest cloud cache moves only to its proven owner', () async {
    SharedPreferences.setMockInitialValues({
      'local_store.scope_migration.v2': true,
      'local_store.guest.ledgers.v2': jsonEncode([
        {
          'uuid': ledgerId,
          'name': 'Private',
          'baseCurrencyCode': 'CNY',
          'cloudPolicy': 'cloudManaged',
          'cacheOwnerUserUuid': accountA,
          'personUuids': [personId],
        },
      ]),
      'local_store.guest.people.v2': jsonEncode([
        {
          'uuid': personId,
          'name': 'Private person',
          'syncedRemoteUuid': personId,
        },
      ]),
      'local_store.guest.transactions.v2': jsonEncode([
        {'uuid': transactionId, 'ledgerUuid': ledgerId, 'amount': 1},
      ]),
    });
    final guest = DatabaseService();
    expect(await guest.getAllPeople(), isEmpty);
    expect(await guest.getAllLedgers(), isEmpty);
    expect(await guest.getTransactionsForLedger(ledgerId), isEmpty);
    final account = DatabaseService(
      scope: const LocalDataScope.account(accountA),
    );
    expect((await account.getAllLedgers()).single.localAccountUuid, accountA);
    expect((await account.getAllPeople()).single.localAccountUuid, accountA);
    expect(
      (await account.getTransactionsForLedger(
        ledgerId,
      )).single.localAccountUuid,
      accountA,
    );
  });
  test('guest cloud cache without proven owner is quarantined', () async {
    SharedPreferences.setMockInitialValues({
      'local_store.scope_migration.v2': true,
      'local_store.guest.ledgers.v2': jsonEncode([
        {
          'uuid': ledgerId,
          'name': 'Private',
          'baseCurrencyCode': 'CNY',
          'cloudPolicy': 'cloudManaged',
          'personUuids': [personId],
        },
      ]),
      'local_store.guest.people.v2': jsonEncode([
        {'uuid': personId, 'name': 'Private person'},
        {'uuid': 'local', 'name': 'Local'},
      ]),
    });
    final guest = DatabaseService();
    expect((await guest.getAllPeople()).map((p) => p.uuid), ['local']);
    expect(await guest.getAllLedgers(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('local_store.guest.cloud_quarantine.v1'),
      contains('Private person'),
    );
  });
  test('switching away and back still invalidates the old response', () async {
    final db = DatabaseService(scope: const LocalDataScope.account(accountA));
    final tokens = TokenStore();
    await tokens.saveAccountUuid(accountA);
    final gate = Completer<void>();
    final api = FakeApi(gate: gate);
    final future = RemoteLedgerRepository(
      apiClient: api,
      database: db,
      tokenStore: tokens,
    ).getAllLedgers();
    await api.started.future;
    await tokens.saveAccountUuid('account-b');
    await tokens.saveAccountUuid(accountA);
    gate.complete();
    await future;
    expect(await db.getAllLedgers(), isEmpty);
  });
  test(
    'person update acknowledgement from an expired session cannot clear pending',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final tokens = TokenStore();
      await tokens.saveAccountUuid(accountA);
      await db.saveLedger(ledger());
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'Local edit'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      final api = DelayedUpdateApi();
      final future = RemotePersonRepository(
        apiClient: api,
        database: db,
        ledgerRepository: LocalLedgerRepository(db),
      ).syncPendingPeople(ledgerId);
      await api.started.future;
      await tokens.saveAccountUuid('account-b');
      api.updateGate.complete();
      await future;
      expect((await db.getAllPeople()).single.pendingSync, isTrue);
    },
  );
  test('refresh cannot replace a newer acknowledged transaction', () async {
    final db = DatabaseService();
    await db.saveLedger(ledger()..localAccountUuid = null);
    await db.saveTransaction(tx(transactionId)..version = 1);
    final api = DelayedTransactionsApi();
    final future = RemoteTransactionRepository(
      apiClient: api,
      database: db,
    ).getTransactionsForLedger(ledgerId);
    await api.transactionStarted.future;
    await db.saveTransaction(
      tx(transactionId)
        ..version = 2
        ..amount = 99,
    );
    api.transactionGate.complete();
    await future;
    expect((await db.getTransactionsForLedger(ledgerId)).single.amount, 99);
  });
  test(
    'refresh cannot prune a synchronized transaction added during the request',
    () async {
      final db = DatabaseService();
      await db.saveLedger(ledger()..localAccountUuid = null);
      final api = DelayedTransactionsApi(empty: true);
      final future = RemoteTransactionRepository(
        apiClient: api,
        database: db,
      ).getTransactionsForLedger(ledgerId);
      await api.transactionStarted.future;
      await db.saveTransaction(
        tx(transactionId)
          ..version = 2
          ..amount = 99,
      );
      api.transactionGate.complete();
      await future;
      expect((await db.getTransactionsForLedger(ledgerId)).single.amount, 99);
    },
  );
  for (final type in [
    ConflictEntityType.ledger,
    ConflictEntityType.person,
    ConflictEntityType.transaction,
  ]) {
    test(
      'new ${type.name} from conflict resolution belongs to its account',
      () async {
        final db = DatabaseService(
          scope: const LocalDataScope.account(accountA),
        );
        final codec = ConflictSnapshotCodec(
          database: db,
          profileStore: const LocalProfileStore(),
        );
        await codec.applyRemote(
          ConflictRecord(
            id: 'id',
            accountUuid: accountA,
            entityType: type,
            ledgerUuid: ledgerId,
            localUuid: type == ConflictEntityType.ledger
                ? ledgerId
                : type == ConflictEntityType.person
                ? personId
                : transactionId,
            remoteUuid: type == ConflictEntityType.ledger
                ? ledgerId
                : type == ConflictEntityType.person
                ? personId
                : transactionId,
            operation: ConflictOperation.update,
            baseVersion: 1,
            remoteVersion: 2,
            localSnapshot: const {},
            remoteSnapshot: const {
              'name': 'Cloud',
              'amount': 5,
              'baseCurrencyCode': 'CNY',
            },
            remoteDeleted: false,
            detectedAt: DateTime(2026),
          ),
        );
        final guest = DatabaseService();
        expect(await guest.getAllLedgers(), isEmpty);
        expect(await guest.getAllPeople(), isEmpty);
        expect(await guest.getTransactionsForLedger(ledgerId), isEmpty);
        if (type == ConflictEntityType.ledger) {
          expect((await db.getAllLedgers()).single.localAccountUuid, accountA);
        }
        if (type == ConflictEntityType.person) {
          expect((await db.getAllPeople()).single.localAccountUuid, accountA);
        }
        if (type == ConflictEntityType.transaction) {
          expect(
            (await db.getTransactionsForLedger(
              ledgerId,
            )).single.localAccountUuid,
            accountA,
          );
        }
      },
    );
  }
  test(
    'late transaction conflict preserves the newest local snapshot',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      final tokens = TokenStore();
      await tokens.saveAccountUuid(accountA);
      await db.saveLedger(ledger());
      await db.saveTransaction(
        tx(transactionId)
          ..localAccountUuid = accountA
          ..pendingSync = true,
      );
      final api = DelayedConflictApi();
      final store = ConflictStore(
        scope: const LocalDataScope.account(accountA),
      );
      final codec = ConflictSnapshotCodec(
        database: db,
        profileStore: const LocalProfileStore(),
      );
      final coordinator = ConflictCoordinator(
        store: store,
        codec: codec,
        tokenStore: tokens,
        gateway: ApiConflictResolutionGateway(
          apiClient: api,
          codec: codec,
          identityResolver: SyncIdentityResolver(db),
        ),
      );
      final future = RemoteTransactionRepository(
        apiClient: api,
        database: db,
        conflictCoordinator: coordinator,
        conflictCodec: codec,
      ).syncPendingTransactions(ledgerId);
      await api.started.future;
      await db.saveTransaction(
        tx(transactionId)
          ..localAccountUuid = accountA
          ..pendingSync = true
          ..amount = 99,
      );
      api.updateGate.complete();
      await future;
      expect((await db.getTransactionsForLedger(ledgerId)).single.amount, 99);
      expect((await store.readAll()).single.localSnapshot['amount'], 99);
    },
  );
  test(
    'a late person delete acknowledgement preserves a newer local intent',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      await db.saveLedger(ledger());
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'Deleted'
          ..isDeleted = true
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      final api = DelayedDeleteApi();
      final future = RemotePersonRepository(
        apiClient: api,
        database: db,
        ledgerRepository: LocalLedgerRepository(db),
      ).syncPendingPeople(ledgerId);
      await api.started.future;
      await db.savePerson(
        Person()
          ..uuid = personId
          ..localAccountUuid = accountA
          ..name = 'New intent'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      api.updateGate.complete();
      await future;
      final latest = (await db.getAllPeople(includeDeleted: true)).single;
      expect(
        (latest.name, latest.isDeleted, latest.pendingSync),
        ('New intent', false, true),
      );
    },
  );
  for (final fails in [false, true]) {
    test(
      'late ledger deletion ${fails ? 'failure' : 'acknowledgement'} preserves a newer intent',
      () async {
        final db = DatabaseService(
          scope: const LocalDataScope.account(accountA),
        );
        final tokens = TokenStore();
        await tokens.saveAccountUuid(accountA);
        await db.saveLedger(
          ledger()
            ..isDeleted = true
            ..pendingSync = true,
        );
        final api = DelayedDeleteApi(fails: fails);
        final future = RemoteLedgerRepository(
          apiClient: api,
          database: db,
          tokenStore: tokens,
        ).syncPendingWrites();
        await api.started.future;
        await db.saveLedger(
          ledger()
            ..name = 'New intent'
            ..pendingSync = true,
        );
        api.updateGate.complete();
        await future;
        final latest = (await db.getAllLedgers(includeDeleted: true)).single;
        expect(
          (latest.name, latest.isDeleted, latest.pendingSync),
          ('New intent', false, true),
        );
      },
    );
  }
  test(
    'direct people refresh returns one preserved local identity for pending remote alias',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      await db.saveLedger(ledger()..personUuids = ['local-person']);
      await db.savePerson(
        Person()
          ..uuid = 'local-person'
          ..syncedRemoteUuid = personId
          ..localAccountUuid = accountA
          ..name = 'Local pending'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      final result = await RemotePersonRepository(
        apiClient: OfflineWritesPeopleApi(),
        database: db,
        ledgerRepository: LocalLedgerRepository(db),
      ).getAllPeople(ledgerUuid: ledgerId);
      expect(result.map((p) => (p.uuid, p.name)), [
        ('local-person', 'Local pending'),
      ]);
    },
  );
  for (final batch in [false, true]) {
    test(
      '${batch ? 'batch' : 'direct'} people refresh retains a missing person awaiting conflict resolution',
      () async {
        final db = DatabaseService(
          scope: const LocalDataScope.account(accountA),
        );
        final tokens = TokenStore();
        await tokens.saveAccountUuid(accountA);
        await db.saveLedger(ledger());
        await db.savePerson(
          Person()
            ..uuid = personId
            ..localAccountUuid = accountA
            ..name = 'Conflict edit',
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'local_store.account.$accountA.conflicts.v2',
          jsonEncode([
            {
              'accountUuid': accountA,
              'entityType': 'person',
              'localUuid': personId,
              'remoteUuid': personId,
            },
          ]),
        );
        if (batch) {
          await RemoteLedgerRepository(
            apiClient: FakeApi(),
            database: db,
            tokenStore: tokens,
          ).getAllLedgers();
        } else {
          await RemotePersonRepository(
            apiClient: OfflineWritesPeopleApi(empty: true),
            database: db,
            ledgerRepository: LocalLedgerRepository(db),
          ).getAllPeople(ledgerUuid: ledgerId);
        }
        expect(
          (await db.getAllLedgers()).single.personUuids,
          contains(personId),
        );
      },
    );
  }
  test(
    'self identity repair preserves an edit made while verification is waiting',
    () async {
      final db = DatabaseService(scope: const LocalDataScope.account(accountA));
      await db.saveLedger(ledger()..personUuids = ['self']);
      final source = Person()
        ..uuid = 'self'
        ..syncedRemoteUuid = personId
        ..localAccountUuid = accountA
        ..name = 'Legacy self';
      await db.savePerson(source);
      final api = DelayedSelfRepairApi();
      final future = RemotePersonRepository(
        apiClient: api,
        database: db,
        ledgerRepository: LocalLedgerRepository(db),
      ).syncPendingPeople(ledgerId);
      await api.startedRepair.future;
      await db.savePerson(
        Person.copy(source)
          ..name = 'New local edit'
          ..pendingSync = true
          ..pendingLedgerUuid = ledgerId,
      );
      api.releaseRepair.complete();
      await future;
      expect((await db.getAllPeople()).single.name, 'New local edit');
    },
  );
}

TransactionRecord tx(String uuid) => TransactionRecord()
  ..uuid = uuid
  ..ledgerUuid = ledgerId
  ..amount = 50
  ..currencyCode = 'CNY'
  ..category = 'food'
  ..note = ''
  ..createdAt = DateTime(2026);

class PartialApi extends FakeApi {
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    if (path.endsWith('/transactions')) {
      return fromJson!({'records': [], 'total': 2});
    }
    return super.get(
      path,
      queryParameters: queryParameters,
      fromJson: fromJson,
    );
  }
}

class DelayedPeopleApi extends FakeApi {
  final peopleStarted = Completer<void>();
  final peopleGate = Completer<void>();
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    if (path == '/api/ledgers/people') {
      peopleStarted.complete();
      await peopleGate.future;
      return fromJson!({
        ledgerId: [remotePerson],
      });
    }
    return super.get(
      path,
      queryParameters: queryParameters,
      fromJson: fromJson,
    );
  }
}

class DelayedUpdateApi extends FakeApi {
  final updateGate = Completer<void>();
  @override
  Future<T> put<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object?)? fromJson,
  }) async {
    if (!started.isCompleted) started.complete();
    await updateGate.future;
    return fromJson!(
      path.contains('/people/')
          ? {...remotePerson, 'version': 2}
          : remoteLedger,
    );
  }
}

class DelayedTransactionsApi extends FakeApi {
  DelayedTransactionsApi({this.empty = false});
  final bool empty;
  final transactionStarted = Completer<void>();
  final transactionGate = Completer<void>();
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    if (path.endsWith('/transactions')) {
      transactionStarted.complete();
      await transactionGate.future;
      return fromJson!({
        'records': empty
            ? []
            : [
                {
                  'uuid': transactionId,
                  'ledgerUuid': ledgerId,
                  'amount': 50,
                  'version': 1,
                  'currencyCode': 'CNY',
                  'category': 'food',
                  'happenedAt': '2026-01-01',
                },
              ],
        'total': empty ? 0 : 1,
      });
    }
    return super.get(
      path,
      queryParameters: queryParameters,
      fromJson: fromJson,
    );
  }
}

class DelayedConflictApi extends DelayedUpdateApi {
  @override
  Future<T> put<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object?)? fromJson,
  }) async {
    if (!started.isCompleted) started.complete();
    await updateGate.future;
    throw const ApiException(
      code: 409001,
      statusCode: 409,
      message: 'Conflict',
      conflict: ApiConflictPayload(
        entityType: ConflictEntityType.transaction,
        entityUuid: transactionId,
        submittedVersion: 1,
        remoteVersion: 2,
        remoteDeleted: false,
        remoteSnapshot: {'uuid': transactionId, 'version': 2, 'amount': 80},
      ),
    );
  }
}

class DelayedDeleteApi extends DelayedUpdateApi {
  DelayedDeleteApi({this.fails = false});
  final bool fails;
  @override
  Future<void> deleteVoid(
    String path, {
    Object? data,
    String? idempotencyKey,
  }) async {
    started.complete();
    await updateGate.future;
    if (fails) throw StateError('Offline');
  }
}

class OfflineWritesPeopleApi extends FakeApi {
  OfflineWritesPeopleApi({this.empty = false});
  final bool empty;
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    if (path.endsWith('/people')) return fromJson!(empty ? [] : [remotePerson]);
    return super.get(
      path,
      queryParameters: queryParameters,
      fromJson: fromJson,
    );
  }

  @override
  Future<T> put<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object?)? fromJson,
  }) async {
    throw StateError('Offline');
  }
}

class DelayedSelfRepairApi extends OfflineWritesPeopleApi {
  final startedRepair = Completer<void>();
  final releaseRepair = Completer<void>();
  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object?)? fromJson,
  }) async {
    startedRepair.complete();
    await releaseRepair.future;
    return fromJson!([
      {...remotePerson, 'linkedUserUuid': accountA},
    ]);
  }
}
