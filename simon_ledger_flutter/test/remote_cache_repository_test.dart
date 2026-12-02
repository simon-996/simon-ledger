import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/ledger_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/person_repository.dart';

void main() {
  test('RemoteLedgerRepository falls back to cached ledgers offline', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = 'ledger-1'
        ..name = '离线账本'
        ..baseCurrencyCode = 'CNY'
        ..exchangeRateToCNY = 1
        ..personUuids = ['person-1'],
    );

    final repository = RemoteLedgerRepository(
      apiClient: _OfflineApiClient(),
      database: database,
    );

    final ledgers = await repository.getAllLedgers();

    expect(ledgers, hasLength(1));
    expect(ledgers.single.uuid, 'ledger-1');
    expect(ledgers.single.personUuids, ['person-1']);
  });

  test('RemoteLedgerRepository caches people from batch ledger list', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final apiClient = _LedgerCreateApiClient();
    final repository = RemoteLedgerRepository(
      apiClient: apiClient,
      database: database,
    );

    final ledgers = await repository.getAllLedgers();
    final people = await database.getAllPeople();

    expect(apiClient.getPaths, ['/api/ledgers', '/api/ledgers/people']);
    expect(ledgers.single.personUuids, [_remotePersonUuid]);
    expect(people.single.uuid, _remotePersonUuid);
    expect(people.single.name, '本人');
    expect(people.single.avatar, '😎');
  });

  test(
    'RemoteLedgerRepository shows higher local ledger order first',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '第二个账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 1,
      );
      await database.saveLedger(
        Ledger()
          ..uuid = _anotherRemoteLedgerUuid
          ..name = '第一个账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 0,
      );
      final repository = RemoteLedgerRepository(
        apiClient: _OrderedLedgersApiClient(),
        database: database,
      );

      final ledgers = await repository.getAllLedgers();

      expect(ledgers.map((ledger) => ledger.uuid), [
        _remoteLedgerUuid,
        _anotherRemoteLedgerUuid,
      ]);
    },
  );

  test(
    'RemoteLedgerRepository places newly appeared remote ledgers first',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = _anotherRemoteLedgerUuid
          ..name = '已有账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 10,
      );
      final repository = RemoteLedgerRepository(
        apiClient: _NewRemoteLedgersApiClient(),
        database: database,
      );

      final ledgers = await repository.getAllLedgers();
      final cachedLedgers = await database.getAllLedgers();
      final newLedger = cachedLedgers.firstWhere(
        (ledger) => ledger.uuid == _remoteLedgerUuid,
      );
      final existingLedger = cachedLedgers.firstWhere(
        (ledger) => ledger.uuid == _anotherRemoteLedgerUuid,
      );

      expect(ledgers.map((ledger) => ledger.uuid), [
        _remoteLedgerUuid,
        _anotherRemoteLedgerUuid,
      ]);
      expect(newLedger.sortOrder, greaterThan(existingLedger.sortOrder));
    },
  );

  test(
    'RemoteLedgerRepository exposes only current account cloud cache',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final tokenStore = TokenStore();
      await tokenStore.saveAccountUuid('user-a');
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '账号 A'
          ..baseCurrencyCode = 'CNY'
          ..cacheOwnerUserUuid = 'user-a',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = _anotherRemoteLedgerUuid
          ..name = '账号 B'
          ..baseCurrencyCode = 'CNY'
          ..cacheOwnerUserUuid = 'user-b',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-only-ledger'
          ..name = '设备本地'
          ..baseCurrencyCode = 'CNY',
      );
      final repository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
        tokenStore: tokenStore,
      );

      final ledgers = await repository.getCachedLedgers();

      expect(ledgers.map((ledger) => ledger.name), ['设备本地', '账号 A']);
    },
  );

  test('LocalLedgerRepository hides pure cloud cache after logout', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = _remoteLedgerUuid
        ..name = '云端缓存'
        ..baseCurrencyCode = 'CNY',
    );
    await database.saveLedger(
      Ledger()
        ..uuid = 'local-only-ledger'
        ..name = '设备本地'
        ..baseCurrencyCode = 'CNY',
    );

    final ledgers = await LocalLedgerRepository(database).getAllLedgers();

    expect(ledgers.single.name, '设备本地');
  });

  test(
    'RemoteLedgerRepository creates ledger locally when cloud create is offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final repository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );

      await repository.createLedgerWithPeople(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..name = '离线新账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1,
        [
          Person()
            ..uuid = 'local-person-1'
            ..name = '本人'
            ..avatar = '😎',
        ],
      );

      final ledgers = await database.getAllLedgers();
      final people = await database.getAllPeople();

      expect(ledgers.single.uuid, 'local-ledger-1');
      expect(ledgers.single.isLocalTemporary, isTrue);
      expect(ledgers.single.syncedRemoteUuid, isNull);
      expect(ledgers.single.cloudPolicy, LedgerCloudPolicy.localOnly);
      expect(ledgers.single.claimPending, isFalse);
      expect(ledgers.single.personUuids, ['local-person-1']);
      expect(people.single.uuid, 'local-person-1');
    },
  );

  test(
    'cloud-synced create stores an account pending ledger before upload',
    () async {
      SharedPreferences.setMockInitialValues({});
      final tokenStore = TokenStore();
      await tokenStore.saveAccountUuid('account-a');
      final database = DatabaseService(
        scope: LocalDataScope.account('account-a'),
      );
      final apiClient = _LedgerCreateApiClient();
      final repository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
        tokenStore: tokenStore,
      );

      final created = await repository.createLedgerWithPeople(
        Ledger()
          ..uuid = 'cloud-ledger-1'
          ..name = '云端账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1,
        [
          Person()
            ..uuid = 'cloud-person-1'
            ..name = '本人'
            ..avatar = '😎',
        ],
        syncToCloud: true,
      );

      expect(apiClient.postPaths, isEmpty);
      expect(created.ledger.localAccountUuid, 'account-a');
      expect(created.ledger.cloudPolicy, LedgerCloudPolicy.uploadRequested);
      expect(created.ledger.pendingSync, isTrue);
      expect(created.ledger.claimPending, isFalse);
      final cachedPeople = await database.getAllPeople();
      expect(cachedPeople.single.localAccountUuid, 'account-a');
      expect(cachedPeople.single.pendingLedgerUuid, 'cloud-ledger-1');

      await repository.syncPendingWrites(ledgerUuid: 'cloud-ledger-1');

      final synced = (await database.getAllLedgers()).single;
      expect(synced.cloudPolicy, LedgerCloudPolicy.cloudManaged);
      expect(synced.pendingSync, isFalse);
      expect(synced.syncedRemoteUuid, _remoteLedgerUuid);
      expect(apiClient.postPaths, ['/api/ledgers/with-people']);
    },
  );

  test(
    'explicit claim moves a guest ledger into the account sync scope',
    () async {
      SharedPreferences.setMockInitialValues({});
      final tokenStore = TokenStore();
      await tokenStore.saveAccountUuid('account-a');
      final guestDatabase = DatabaseService();
      await guestDatabase.savePerson(
        Person()
          ..uuid = 'local-person-1'
          ..name = '本人'
          ..avatar = '😎',
      );
      await guestDatabase.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..name = '待同步账本'
          ..baseCurrencyCode = 'CNY'
          ..personUuids = ['local-person-1'],
      );

      final accountDatabase = DatabaseService(
        scope: LocalDataScope.account('account-a'),
      );
      final apiClient = _LedgerCreateApiClient();
      final repository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: accountDatabase,
        tokenStore: tokenStore,
      );

      await repository.claimLedger('local-ledger-1');

      final claimed = (await accountDatabase.getAllLedgers()).single;
      expect(claimed.localAccountUuid, 'account-a');
      expect(claimed.claimPending, isTrue);
      expect((await guestDatabase.getAllLedgers()), isEmpty);
      expect(apiClient.postPaths, isEmpty);

      await repository.syncPendingWrites(ledgerUuid: 'local-ledger-1');

      final synced = (await accountDatabase.getAllLedgers()).single;
      expect(synced.cloudPolicy, LedgerCloudPolicy.cloudManaged);
      expect(apiClient.postPaths, ['/api/ledgers/with-people']);
    },
  );

  test(
    'RemoteLedgerRepository does not upload local-only ledger automatically',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-only-ledger'
          ..name = '仅本地账本'
          ..baseCurrencyCode = 'CNY',
      );
      final apiClient = _LedgerCreateApiClient();
      final repository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );

      await repository.syncPendingWrites();

      expect(apiClient.postPaths, isEmpty);
      expect((await database.getAllLedgers()).single.syncedRemoteUuid, isNull);
    },
  );

  test(
    'RemoteLedgerRepository keeps local temporary ledger after syncing remote copy',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.savePerson(
        Person()
          ..uuid = 'local-person-1'
          ..name = '本人'
          ..avatar = '😎',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..name = '离线新账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1
          ..cloudPolicy = LedgerCloudPolicy.uploadRequested
          ..personUuids = ['local-person-1'],
      );

      final repository = RemoteLedgerRepository(
        apiClient: _LedgerCreateApiClient(),
        database: database,
      );

      final ledgers = await repository.getAllLedgers();
      final cachedLedgers = await database.getAllLedgers();

      expect(ledgers, hasLength(1));
      expect(ledgers.single.uuid, 'local-ledger-1');
      final localLedger = cachedLedgers.firstWhere(
        (ledger) => ledger.uuid == 'local-ledger-1',
      );
      expect(localLedger.syncedRemoteUuid, _remoteLedgerUuid);
      expect(localLedger.isLocalTemporary, isTrue);
      expect(localLedger.role, 'owner');
      final localPerson = (await database.getAllPeople()).firstWhere(
        (person) => person.uuid == 'local-person-1',
      );
      expect(localPerson.syncedRemoteUuid, _remotePersonUuid);
      final cachedVisibleLedgers = await repository.getCachedLedgers();
      expect(cachedVisibleLedgers, hasLength(1));
      expect(cachedVisibleLedgers.single.uuid, 'local-ledger-1');
    },
  );

  test(
    'RemoteLedgerRepository merges cached ledgers with the same cloud identity',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..syncedRemoteUuid = _remoteLedgerUuid
          ..name = '本地副本一'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-2'
          ..syncedRemoteUuid = _remoteLedgerUuid
          ..name = '本地副本二'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '云端缓存'
          ..baseCurrencyCode = 'CNY',
      );
      final repository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );

      final ledgers = await repository.getCachedLedgers();

      expect(ledgers, hasLength(1));
      expect(ledgers.single.uuid, 'local-ledger-1');
    },
  );

  test(
    'RemoteLedgerRepository uploads a pending local ledger only once concurrently',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-concurrent'
          ..name = '并发同步账本'
          ..baseCurrencyCode = 'CNY'
          ..cloudPolicy = LedgerCloudPolicy.uploadRequested
          ..pendingSync = true,
      );
      final apiClient = _DelayedLedgerCreateApiClient();
      final firstRepository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );
      final secondRepository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );

      final first = firstRepository.syncPendingWrites(
        ledgerUuid: 'local-ledger-concurrent',
      );
      final second = secondRepository.syncPendingWrites(
        ledgerUuid: 'local-ledger-concurrent',
      );
      await apiClient.postStarted.future;

      expect(apiClient.postCount, 1);

      apiClient.releasePost.complete();
      await Future.wait([first, second]);

      expect(apiClient.postCount, 1);
      final ledger = (await database.getAllLedgers()).single;
      expect(ledger.syncedRemoteUuid, _remoteLedgerUuid);
    },
  );

  test(
    'RemoteLedgerRepository queues historical transactions when syncing selected local ledger',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.savePerson(
        Person()
          ..uuid = 'local-person-1'
          ..name = '本人'
          ..avatar = '😎',
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..name = '待导入账本'
          ..baseCurrencyCode = 'CNY'
          ..cloudPolicy = LedgerCloudPolicy.uploadRequested
          ..personUuids = ['local-person-1'],
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-2'
          ..name = '暂不导入账本'
          ..baseCurrencyCode = 'CNY'
          ..personUuids = ['local-person-1'],
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'local-transaction-1'
          ..ledgerUuid = 'local-ledger-1'
          ..type = 0
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..personUuids = ['local-person-1']
          ..createdAt = DateTime(2026),
      );
      final repository = RemoteLedgerRepository(
        apiClient: _LedgerCreateApiClient(),
        database: database,
      );

      await repository.syncPendingWrites(ledgerUuid: 'local-ledger-1');

      final ledgers = await database.getAllLedgers();
      expect(
        ledgers
            .firstWhere((ledger) => ledger.uuid == 'local-ledger-1')
            .syncedRemoteUuid,
        _remoteLedgerUuid,
      );
      expect(
        ledgers
            .firstWhere((ledger) => ledger.uuid == 'local-ledger-2')
            .syncedRemoteUuid,
        isNull,
      );
      final transaction = (await database.getTransactionsForLedger(
        'local-ledger-1',
      )).single;
      expect(transaction.pendingSync, isTrue);
      expect(transaction.clientOperationId, 'local-transaction-1');
    },
  );

  test(
    'RemoteLedgerRepository saves remote ledger edits locally while offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '旧名称'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1,
      );
      final repository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );

      await repository.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '新名称'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1,
      );
      await _flushBackgroundTasks();

      final ledger = (await database.getAllLedgers()).single;
      expect(ledger.name, '新名称');
      expect(ledger.pendingSync, isTrue);
      expect(ledger.syncError, isNotEmpty);
    },
  );

  test(
    'RemoteLedgerRepository deletes remote ledger locally while offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '云端账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1,
      );
      final repository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );

      await repository.deleteLedger(_remoteLedgerUuid);
      await _flushBackgroundTasks();

      expect(await database.getAllLedgers(), isEmpty);
      final deleted = (await database.getAllLedgers(
        includeDeleted: true,
      )).single;
      expect(deleted.isDeleted, isTrue);
      expect(deleted.pendingSync, isTrue);
      expect(deleted.syncError, isNotEmpty);
    },
  );

  test(
    'RemoteLedgerRepository leaves non-owner remote ledger instead of deleting',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final apiClient = _LedgerLeaveApiClient();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '共享账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1
          ..role = 'editor'
          ..memberCount = 2,
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'shared-tx'
          ..ledgerUuid = _remoteLedgerUuid
          ..type = 0
          ..amount = 20
          ..currencyCode = 'CNY'
          ..category = 'food'
          ..note = ''
          ..createdAt = DateTime(2026, 6, 8),
      );
      final repository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );

      await repository.deleteLedger(_remoteLedgerUuid);
      await _flushBackgroundTasks();

      expect(apiClient.postVoidPaths, [
        '/api/ledgers/$_remoteLedgerUuid/leave',
      ]);
      expect(apiClient.deleteVoidPaths, isEmpty);
      expect(await database.getAllLedgers(), isEmpty);
      final ledger = (await database.getAllLedgers(
        includeDeleted: true,
      )).single;
      expect(ledger.isDeleted, isTrue);
      expect(ledger.pendingSync, isFalse);
      expect(ledger.syncError, isNull);
      expect(
        (await database.getTransactionsForLedger(
          _remoteLedgerUuid,
        )).single.uuid,
        'shared-tx',
      );
    },
  );

  test(
    'RemoteLedgerRepository keeps left shared ledger hidden when leave sync fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final apiClient = _LeaveFailsButLedgerStillRemoteApiClient();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = 'shared ledger'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1
          ..role = 'editor'
          ..memberCount = 2,
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'shared-tx'
          ..ledgerUuid = _remoteLedgerUuid
          ..type = 0
          ..amount = 20
          ..currencyCode = 'CNY'
          ..category = 'food'
          ..note = ''
          ..createdAt = DateTime(2026, 6, 8),
      );
      final repository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );

      await repository.deleteLedger(_remoteLedgerUuid);
      await _flushBackgroundTasks();

      expect(await database.getAllLedgers(), isEmpty);
      expect(
        (await database.getTransactionsForLedger(
          _remoteLedgerUuid,
        )).single.uuid,
        'shared-tx',
      );

      final ledgers = await repository.getAllLedgers();

      expect(ledgers, isEmpty);
      expect(apiClient.getPaths, ['/api/ledgers']);
      expect(await database.getAllLedgers(), isEmpty);
      final hiddenLedger = (await database.getAllLedgers(
        includeDeleted: true,
      )).single;
      expect(hiddenLedger.isDeleted, isTrue);
      expect(hiddenLedger.pendingSync, isTrue);
      expect(hiddenLedger.syncError, isNotEmpty);
      expect(
        (await database.getTransactionsForLedger(
          _remoteLedgerUuid,
        )).single.uuid,
        'shared-tx',
      );
    },
  );

  test(
    'RemotePersonRepository falls back to cached ledger people offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-1'
          ..name = '离线账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1
          ..personUuids = ['person-1'],
      );
      await database.savePerson(
        Person()
          ..uuid = 'person-1'
          ..name = '历史人员'
          ..avatar = '🙂',
      );
      await database.savePerson(
        Person()
          ..uuid = 'person-2'
          ..name = '其他人员'
          ..avatar = '😎',
      );

      final ledgerRepository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );
      final repository = RemotePersonRepository(
        apiClient: _OfflineApiClient(),
        ledgerRepository: ledgerRepository,
        database: database,
      );

      final people = await repository.getAllPeople(ledgerUuid: 'ledger-1');

      expect(people, hasLength(1));
      expect(people.single.uuid, 'person-1');
      expect(people.single.name, '历史人员');
    },
  );

  test('RemotePersonRepository saves person locally while offline', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledgerRepository = RemoteLedgerRepository(
      apiClient: _OfflineApiClient(),
      database: database,
    );
    final repository = RemotePersonRepository(
      apiClient: _OfflineApiClient(),
      ledgerRepository: ledgerRepository,
      database: database,
    );

    await repository.savePerson(
      Person()
        ..uuid = 'local-person-1'
        ..name = '离线人员'
        ..avatar = '🙂',
      ledgerUuid: _remoteLedgerUuid,
    );
    await _flushBackgroundTasks();

    final person = (await database.getAllPeople()).single;
    expect(person.name, '离线人员');
    expect(person.pendingSync, isTrue);
    expect(person.pendingLedgerUuid, _remoteLedgerUuid);
    expect(person.syncError, isNotEmpty);
  });

  test(
    'RemotePersonRepository keeps local-only ledger person on device',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-only-ledger'
          ..name = '仅本地'
          ..baseCurrencyCode = 'CNY',
      );
      final apiClient = _PersonCreateApiClient();
      final ledgerRepository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );
      final repository = RemotePersonRepository(
        apiClient: apiClient,
        ledgerRepository: ledgerRepository,
        database: database,
      );

      await repository.savePerson(
        Person()
          ..uuid = 'local-person'
          ..name = '本地人员',
        ledgerUuid: 'local-only-ledger',
      );

      final person = (await database.getAllPeople()).single;
      final ledger = (await database.getAllLedgers()).single;
      final cachedPeople = await repository.getCachedPeople(
        ledgerUuid: 'local-only-ledger',
      );
      expect(person.pendingSync, isFalse);
      expect(person.pendingLedgerUuid, isNull);
      expect(ledger.personUuids, ['local-person']);
      expect(cachedPeople.single.uuid, 'local-person');
      expect(apiClient.postPaths, isEmpty);
    },
  );

  test(
    'RemotePersonRepository uploads person through mapped remote ledger',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger-1'
          ..syncedRemoteUuid = _remoteLedgerUuid
          ..name = '离线新账本'
          ..baseCurrencyCode = 'CNY'
          ..personUuids = ['local-person-1'],
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'local-tx-1'
          ..ledgerUuid = 'local-ledger-1'
          ..type = 0
          ..payerPersonUuid = 'local-person-1'
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..personUuids = ['local-person-1']
          ..note = ''
          ..createdAt = DateTime(2026, 6, 1),
      );
      final apiClient = _PersonCreateApiClient();
      final ledgerRepository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );
      final repository = RemotePersonRepository(
        apiClient: apiClient,
        ledgerRepository: ledgerRepository,
        database: database,
      );

      await repository.savePerson(
        Person()
          ..uuid = 'local-person-1'
          ..name = '离线人员'
          ..avatar = '🙂',
        ledgerUuid: 'local-ledger-1',
      );
      await _flushBackgroundTasks();

      expect(apiClient.postPaths, ['/api/ledgers/$_remoteLedgerUuid/people']);
      final ledger = (await database.getAllLedgers()).single;
      final transaction = (await database.getTransactionsForLedger(
        'local-ledger-1',
      )).single;
      expect(ledger.personUuids, [_remotePersonUuid]);
      expect(transaction.personUuids, [_remotePersonUuid]);
      expect(transaction.payerPersonUuid, _remotePersonUuid);
    },
  );

  test(
    'RemotePersonRepository keeps deleted people referenced by history offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-1'
          ..name = '离线账本'
          ..baseCurrencyCode = 'CNY'
          ..exchangeRateToCNY = 1
          ..personUuids = const [],
      );
      await database.savePerson(
        Person()
          ..uuid = 'person-1'
          ..name = '历史人员'
          ..avatar = '🙂'
          ..isDeleted = true,
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-1'
          ..ledgerUuid = 'ledger-1'
          ..type = 0
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..personUuids = ['person-1']
          ..note = ''
          ..createdAt = DateTime(2026, 5, 28),
      );

      final ledgerRepository = RemoteLedgerRepository(
        apiClient: _OfflineApiClient(),
        database: database,
      );
      final repository = RemotePersonRepository(
        apiClient: _OfflineApiClient(),
        ledgerRepository: ledgerRepository,
        database: database,
      );

      final people = await repository.getAllPeople(
        includeDeleted: true,
        ledgerUuid: 'ledger-1',
      );

      expect(people, hasLength(1));
      expect(people.single.uuid, 'person-1');
      expect(people.single.isDeleted, isTrue);
    },
  );

  test(
    'RemotePersonRepository preserves person added while stale refresh is pending',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = _remoteLedgerUuid
          ..name = '云端账本'
          ..baseCurrencyCode = 'CNY'
          ..personUuids = [_remotePersonUuid],
      );
      await database.savePerson(
        Person()
          ..uuid = _remotePersonUuid
          ..name = '已有人员',
      );
      final apiClient = _StalePeopleRefreshApiClient();
      final ledgerRepository = RemoteLedgerRepository(
        apiClient: apiClient,
        database: database,
      );
      final repository = RemotePersonRepository(
        apiClient: apiClient,
        ledgerRepository: ledgerRepository,
        database: database,
      );

      final refresh = repository.getAllPeople(ledgerUuid: _remoteLedgerUuid);
      await apiClient.getStarted.future;
      await repository.savePerson(
        Person()
          ..uuid = 'local-person'
          ..name = '刚添加的人员',
        ledgerUuid: _remoteLedgerUuid,
      );
      await apiClient.postCompleted.future;
      await _flushBackgroundTasks();
      apiClient.releaseGet.complete();

      final people = await refresh;
      final ledger = (await database.getAllLedgers()).single;

      expect(ledger.personUuids, [_remotePersonUuid, _secondRemotePersonUuid]);
      expect(people.map((person) => person.uuid), [
        _remotePersonUuid,
        _secondRemotePersonUuid,
      ]);
    },
  );
}

class _OfflineApiClient extends ApiClient {
  _OfflineApiClient() : super(tokenStore: TokenStore());

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) {
    throw Exception('offline');
  }

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) {
    throw Exception('offline');
  }

  @override
  Future<void> postVoid(String path, {Object? data, String? idempotencyKey}) {
    throw Exception('offline');
  }

  @override
  Future<T> put<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) {
    throw Exception('offline');
  }

  @override
  Future<void> deleteVoid(String path, {Object? data, String? idempotencyKey}) {
    throw Exception('offline');
  }
}

Future<void> _flushBackgroundTasks() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

const _remoteLedgerUuid = '0123456789abcdef0123456789abcdef';
const _anotherRemoteLedgerUuid = 'fedcba9876543210fedcba9876543210';
const _remotePersonUuid = 'abcdef0123456789abcdef0123456789';
const _secondRemotePersonUuid = '1234567890abcdef1234567890abcdef';

class _LedgerCreateApiClient extends ApiClient {
  _LedgerCreateApiClient() : super(tokenStore: TokenStore());

  final List<String> getPaths = [];
  final List<String> postPaths = [];

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    getPaths.add(path);
    if (path == '/api/ledgers') {
      return fromJson!(<Map<String, dynamic>>[
        {
          'uuid': _remoteLedgerUuid,
          'name': '离线新账本',
          'baseCurrencyCode': 'CNY',
          'exchangeRateToCny': 1,
          'role': 'owner',
          'memberCount': 1,
          'members': const [],
        },
      ]);
    }
    if (path == '/api/ledgers/people') {
      return fromJson!({
        _remoteLedgerUuid: [
          {
            'uuid': _remotePersonUuid,
            'name': '本人',
            'avatar': '😎',
            'linkedUserUuid': null,
          },
        ],
      });
    }
    throw UnimplementedError(path);
  }

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) async {
    postPaths.add(path);
    if (path != '/api/ledgers/with-people') {
      throw UnimplementedError(path);
    }
    return fromJson!({
      'ledger': {
        'uuid': _remoteLedgerUuid,
        'name': '离线新账本',
        'baseCurrencyCode': 'CNY',
        'exchangeRateToCny': 1,
        'role': 'owner',
        'memberCount': 1,
        'members': const [],
      },
      'people': [
        {
          'uuid': _remotePersonUuid,
          'name': '本人',
          'avatar': '😎',
          'linkedUserUuid': null,
        },
      ],
    });
  }
}

class _PersonCreateApiClient extends ApiClient {
  _PersonCreateApiClient() : super(tokenStore: TokenStore());

  final List<String> postPaths = [];

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) async {
    postPaths.add(path);
    return fromJson!({
      'uuid': _remotePersonUuid,
      'name': '离线人员',
      'avatar': '🙂',
      'linkedUserUuid': null,
    });
  }
}

class _LedgerLeaveApiClient extends ApiClient {
  _LedgerLeaveApiClient() : super(tokenStore: TokenStore());

  final List<String> postVoidPaths = [];
  final List<String> deleteVoidPaths = [];

  @override
  Future<void> postVoid(
    String path, {
    Object? data,
    String? idempotencyKey,
  }) async {
    postVoidPaths.add(path);
  }

  @override
  Future<void> deleteVoid(
    String path, {
    Object? data,
    String? idempotencyKey,
  }) async {
    deleteVoidPaths.add(path);
  }
}

class _LeaveFailsButLedgerStillRemoteApiClient extends ApiClient {
  _LeaveFailsButLedgerStillRemoteApiClient() : super(tokenStore: TokenStore());

  final List<String> getPaths = [];

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    getPaths.add(path);
    if (path == '/api/ledgers') {
      return fromJson!([
        {
          'uuid': _remoteLedgerUuid,
          'name': 'shared ledger',
          'baseCurrencyCode': 'CNY',
          'exchangeRateToCny': 1,
          'role': 'editor',
          'memberCount': 2,
          'members': const [],
        },
      ]);
    }
    if (path == '/api/ledgers/people') {
      return fromJson!({_remoteLedgerUuid: const []});
    }
    throw UnimplementedError(path);
  }

  @override
  Future<void> postVoid(String path, {Object? data, String? idempotencyKey}) {
    throw Exception('offline');
  }
}

class _DelayedLedgerCreateApiClient extends ApiClient {
  _DelayedLedgerCreateApiClient() : super(tokenStore: TokenStore());

  final postStarted = Completer<void>();
  final releasePost = Completer<void>();
  int postCount = 0;

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) async {
    if (path != '/api/ledgers/with-people') {
      throw UnimplementedError(path);
    }
    postCount += 1;
    if (!postStarted.isCompleted) {
      postStarted.complete();
    }
    await releasePost.future;
    return fromJson!({
      'ledger': {
        'uuid': _remoteLedgerUuid,
        'name': '并发同步账本',
        'baseCurrencyCode': 'CNY',
        'exchangeRateToCny': 1,
        'role': 'owner',
        'memberCount': 1,
        'members': const [],
      },
      'people': const [],
    });
  }
}

class _StalePeopleRefreshApiClient extends ApiClient {
  _StalePeopleRefreshApiClient() : super(tokenStore: TokenStore());

  final getStarted = Completer<void>();
  final releaseGet = Completer<void>();
  final postCompleted = Completer<void>();

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    if (path != '/api/ledgers/$_remoteLedgerUuid/people') {
      throw UnimplementedError(path);
    }
    getStarted.complete();
    await releaseGet.future;
    return fromJson!([
      {
        'uuid': _remotePersonUuid,
        'name': '已有人员',
        'avatar': '🧑',
        'linkedUserUuid': null,
      },
    ]);
  }

  @override
  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) async {
    if (path != '/api/ledgers/$_remoteLedgerUuid/people') {
      throw UnimplementedError(path);
    }
    postCompleted.complete();
    return fromJson!({
      'uuid': _secondRemotePersonUuid,
      'name': '刚添加的人员',
      'avatar': '🧑',
      'linkedUserUuid': null,
    });
  }
}

class _OrderedLedgersApiClient extends ApiClient {
  _OrderedLedgersApiClient() : super(tokenStore: TokenStore());

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    if (path == '/api/ledgers') {
      return fromJson!([
        {'uuid': _remoteLedgerUuid, 'name': '第二个账本', 'baseCurrencyCode': 'CNY'},
        {
          'uuid': _anotherRemoteLedgerUuid,
          'name': '第一个账本',
          'baseCurrencyCode': 'CNY',
        },
      ]);
    }
    if (path == '/api/ledgers/people') {
      return fromJson!({
        _remoteLedgerUuid: const [],
        _anotherRemoteLedgerUuid: const [],
      });
    }
    throw UnimplementedError(path);
  }
}

class _NewRemoteLedgersApiClient extends ApiClient {
  _NewRemoteLedgersApiClient() : super(tokenStore: TokenStore());

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) async {
    if (path == '/api/ledgers') {
      return fromJson!([
        {'uuid': _remoteLedgerUuid, 'name': '新加入账本', 'baseCurrencyCode': 'CNY'},
        {
          'uuid': _anotherRemoteLedgerUuid,
          'name': '已有账本',
          'baseCurrencyCode': 'CNY',
        },
      ]);
    }
    if (path == '/api/ledgers/people') {
      return fromJson!({
        _remoteLedgerUuid: const [],
        _anotherRemoteLedgerUuid: const [],
      });
    }
    throw UnimplementedError(path);
  }
}
