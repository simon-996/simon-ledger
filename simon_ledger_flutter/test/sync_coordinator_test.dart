import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/conflict_record.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/ledger_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/person_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/transaction_repository.dart';
import 'package:simon_ledger_flutter/core/services/sync_coordinator.dart';
import 'package:simon_ledger_flutter/core/preferences/local_profile_store.dart';
import 'package:simon_ledger_flutter/core/services/conflict_coordinator.dart';
import 'package:simon_ledger_flutter/core/services/conflict_snapshot_codec.dart';
import 'package:simon_ledger_flutter/core/services/conflict_store.dart';
import 'package:simon_ledger_flutter/core/services/sync_overview_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('syncs ledger, people, and transactions in dependency order', () async {
    final calls = <String>[];
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: DatabaseService(),
    );

    final result = await coordinator.syncLedger('local-ledger');

    expect(calls, [
      'ledger:local-ledger',
      'people:local-ledger',
      'tx:local-ledger',
    ]);
    expect(result.synced, 1);
  });

  test(
    'claims a visible guest ledger before syncing from an account scope',
    () async {
      final calls = <String>[];
      final database = DatabaseService(
        scope: LocalDataScope.account('account-a'),
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger'
          ..name = '离线账本'
          ..baseCurrencyCode = 'CNY',
      );
      final coordinator = SyncCoordinator(
        ledgerRepository: _ClaimingLedgerRepository(calls),
        personRepository: _PersonRepository(calls),
        transactionRepository: _TransactionRepository(calls),
        database: database,
      );

      await coordinator.syncLedger('local-ledger');

      expect(calls, [
        'claim:local-ledger',
        'ledger:local-ledger',
        'people:local-ledger',
        'tx:local-ledger',
      ]);
    },
  );

  test('does not sync all when local cache has no pending writes', () async {
    final calls = <String>[];
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = '1234567890abcdef1234567890abcdef'
        ..name = 'remote ledger'
        ..baseCurrencyCode = 'CNY',
    );
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: database,
    );

    final changed = await coordinator.syncAllPending();

    expect(changed, isFalse);
    expect(calls, isEmpty);
  });

  test('does not upload local-only ledger during automatic sync', () async {
    final calls = <String>[];
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = 'local-ledger'
        ..name = 'local only'
        ..baseCurrencyCode = 'CNY',
    );
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: database,
    );

    final changed = await coordinator.syncAllPending();

    expect(changed, isFalse);
    expect(calls, isEmpty);
  });

  test('syncs all when local cache has a pending transaction', () async {
    final calls = <String>[];
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = '1234567890abcdef1234567890abcdef'
        ..name = 'remote ledger'
        ..baseCurrencyCode = 'CNY',
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'local-transaction'
        ..ledgerUuid = '1234567890abcdef1234567890abcdef'
        ..amount = 12
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime(2026)
        ..pendingSync = true,
    );
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: database,
    );

    final changed = await coordinator.syncAllPending();

    expect(changed, isTrue);
    expect(calls, [
      'ledger',
      'people:1234567890abcdef1234567890abcdef',
      'tx:1234567890abcdef1234567890abcdef',
    ]);
  });

  test(
    'retries queued conflict choices before normal pending writes',
    () async {
      final calls = <String>[];
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = '1234567890abcdef1234567890abcdef'
          ..name = 'remote ledger'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'local-transaction'
          ..ledgerUuid = '1234567890abcdef1234567890abcdef'
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026)
          ..pendingSync = true,
      );
      final coordinator = SyncCoordinator(
        ledgerRepository: _LedgerRepository(calls),
        personRepository: _PersonRepository(calls),
        transactionRepository: _TransactionRepository(calls),
        database: database,
        conflictCoordinator: _RecordingConflictCoordinator(calls),
      );

      await coordinator.syncAllPending(force: true);

      expect(calls, [
        'conflicts',
        'ledger',
        'people:1234567890abcdef1234567890abcdef',
        'tx:1234567890abcdef1234567890abcdef',
      ]);
    },
  );

  test('reports a resolved queued conflict as a sync change', () async {
    final calls = <String>[];
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: DatabaseService(),
      conflictCoordinator: _RecordingConflictCoordinator(
        calls,
        result: const ConflictRetrySummary(
          attemptedCount: 1,
          resolvedCount: 1,
          affectedEntityTypes: {ConflictEntityType.profile},
        ),
      ),
    );

    final result = await coordinator.syncAllPendingResult(force: true);

    expect(result.changed, isTrue);
    expect(result.attemptedCount, 1);
    expect(result.syncedCount, 1);
    expect(result.conflictRetry.resolvedCount, 1);
    expect(calls, ['conflicts']);
  });

  test(
    'reports failed sync when repository returns a transaction error',
    () async {
      final calls = <String>[];
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = '1234567890abcdef1234567890abcdef'
          ..name = 'remote ledger'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'local-transaction'
          ..ledgerUuid = '1234567890abcdef1234567890abcdef'
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026)
          ..pendingSync = true,
      );
      final coordinator = SyncCoordinator(
        ledgerRepository: _LedgerRepository(calls),
        personRepository: _PersonRepository(calls),
        transactionRepository: _TransactionErrorResultRepository(calls),
        database: database,
      );

      final result = await coordinator.syncAllPendingResult(force: true);

      expect(result.attempted, isTrue);
      expect(result.hasError, isTrue);
      expect(result.failedCount, 1);
      expect(result.syncedCount, 0);
      expect(result.error, isNotNull);
    },
  );

  test('does not mark ledger sync successful when result has error', () async {
    final calls = <String>[];
    final database = DatabaseService();
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _TransactionErrorResultRepository(calls),
      database: database,
      now: () => DateTime.utc(2026, 6, 1, 8),
    );

    final result = await coordinator.syncLedger('remote-ledger', force: true);
    final overview = await SyncOverviewService(database).read();

    expect(result.error, isNotNull);
    expect(overview.lastSuccessfulSyncAt, isNull);
  });

  test('reports failed sync when pending person keeps sync error', () async {
    final calls = <String>[];
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = '1234567890abcdef1234567890abcdef'
        ..name = 'remote ledger'
        ..baseCurrencyCode = 'CNY',
    );
    await database.savePerson(
      Person()
        ..uuid = 'local-person'
        ..name = '成员'
        ..pendingLedgerUuid = '1234567890abcdef1234567890abcdef'
        ..pendingSync = true,
    );
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _FailingStatePersonRepository(database, calls),
      transactionRepository: _TransactionRepository(calls),
      database: database,
      now: () => DateTime.utc(2026, 6, 1, 8),
    );

    final result = await coordinator.syncAllPendingResult(force: true);
    final overview = await SyncOverviewService(database).read();

    expect(result.attempted, isTrue);
    expect(result.hasError, isTrue);
    expect(result.failedCount, 1);
    expect(overview.lastSuccessfulSyncAt, isNull);
  });

  test('reports incomplete sync when pending person remains queued', () async {
    final calls = <String>[];
    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = '1234567890abcdef1234567890abcdef'
        ..name = 'remote ledger'
        ..baseCurrencyCode = 'CNY',
    );
    await database.savePerson(
      Person()
        ..uuid = 'local-person'
        ..name = '成员'
        ..pendingLedgerUuid = '1234567890abcdef1234567890abcdef'
        ..pendingSync = true,
    );
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PendingStatePersonRepository(calls),
      transactionRepository: _TransactionRepository(calls),
      database: database,
      now: () => DateTime.utc(2026, 6, 1, 8),
    );

    final result = await coordinator.syncAllPendingResult(force: true);
    final overview = await SyncOverviewService(database).read();

    expect(result.attempted, isTrue);
    expect(result.hasError, isTrue);
    expect(result.failedCount, 1);
    expect(overview.lastSuccessfulSyncAt, isNull);
  });

  test('reuses an in-flight sync for the same ledger', () async {
    final calls = <String>[];
    final transactionRepository = _BlockingTransactionRepository(calls);
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: transactionRepository,
      database: DatabaseService(),
    );

    final first = coordinator.syncLedger('remote-ledger');
    final second = coordinator.syncLedger('remote-ledger');
    await Future<void>.delayed(Duration.zero);

    expect(calls, [
      'ledger:remote-ledger',
      'people:remote-ledger',
      'tx:remote-ledger',
    ]);
    transactionRepository.complete();
    await Future.wait([first, second]);
    expect(calls.where((call) => call == 'tx:remote-ledger'), hasLength(1));
  });

  test('backs off automatic retry but allows forced retry', () async {
    final calls = <String>[];
    final coordinator = SyncCoordinator(
      ledgerRepository: _LedgerRepository(calls),
      personRepository: _PersonRepository(calls),
      transactionRepository: _FailingTransactionRepository(calls),
      database: DatabaseService(),
      retryDelay: const Duration(minutes: 1),
      now: () => DateTime(2026),
    );

    await expectLater(coordinator.syncLedger('remote-ledger'), throwsException);
    final skipped = await coordinator.syncLedger('remote-ledger');
    await expectLater(
      coordinator.syncLedger('remote-ledger', force: true),
      throwsException,
    );

    expect(skipped.synced, 0);
    expect(calls.where((call) => call == 'tx:remote-ledger'), hasLength(2));
  });
}

class _LedgerRepository implements LedgerRepository {
  const _LedgerRepository(this.calls);

  final List<String> calls;

  @override
  Future<void> syncPendingWrites({String? ledgerUuid}) async {
    calls.add(ledgerUuid == null ? 'ledger' : 'ledger:$ledgerUuid');
  }

  @override
  Future<List<Ledger>> getAllLedgers({bool includeDeleted = false}) async => [];

  @override
  Future<List<Ledger>> getCachedLedgers({bool includeDeleted = false}) async =>
      [];

  @override
  Future<void> saveLedger(Ledger ledger) async {}

  @override
  Future<CreatedLedgerWithPeople> createLedgerWithPeople(
    Ledger ledger,
    List<Person> people, {
    bool syncToCloud = false,
  }) async {
    return CreatedLedgerWithPeople(ledger: ledger, people: people);
  }

  @override
  Future<void> deleteLedger(String uuid) async {}

  @override
  Future<void> claimLedger(String uuid) async {}
}

class _ClaimingLedgerRepository extends _LedgerRepository {
  const _ClaimingLedgerRepository(super.calls);

  @override
  Future<void> claimLedger(String uuid) async {
    calls.add('claim:$uuid');
  }
}

class _PersonRepository implements PersonRepository {
  const _PersonRepository(this.calls);

  final List<String> calls;

  @override
  Future<void> syncPendingPeople(String ledgerUuid) async {
    calls.add('people:$ledgerUuid');
  }

  @override
  Future<List<Person>> getAllPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) async => [];

  @override
  Future<List<Person>> getCachedPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) async => [];

  @override
  Future<void> savePerson(Person person, {String? ledgerUuid}) async {}

  @override
  Future<void> deletePerson(String uuid, {String? ledgerUuid}) async {}
}

class _FailingStatePersonRepository extends _PersonRepository {
  const _FailingStatePersonRepository(this.database, super.calls);

  final DatabaseService database;

  @override
  Future<void> syncPendingPeople(String ledgerUuid) async {
    calls.add('people:$ledgerUuid');
    final people = await database.getAllPeople(includeDeleted: true);
    for (final person in people) {
      if (person.pendingLedgerUuid != ledgerUuid) continue;
      await database.savePerson(person..syncError = 'offline');
    }
  }
}

class _PendingStatePersonRepository extends _PersonRepository {
  const _PendingStatePersonRepository(super.calls);
}

class _TransactionRepository implements TransactionRepository {
  const _TransactionRepository(this.calls);

  final List<String> calls;

  @override
  Future<TransactionSyncResult> syncPendingTransactions(
    String ledgerUuid,
  ) async {
    calls.add('tx:$ledgerUuid');
    return const TransactionSyncResult(synced: 1);
  }

  @override
  Future<List<TransactionRecord>> getTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) async => [];

  @override
  Future<List<TransactionRecord>> getCachedTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) async => [];

  @override
  Future<List<TransactionRecord>> getTransactionsForLedgers(
    List<String> ledgerUuids, {
    bool includeDeleted = false,
  }) async => [];

  @override
  Future<void> saveTransaction(TransactionRecord transaction) async {}

  @override
  Future<void> deleteTransaction(String ledgerUuid, String uuid) async {}
}

class _BlockingTransactionRepository extends _TransactionRepository {
  _BlockingTransactionRepository(super.calls);

  final Completer<TransactionSyncResult> _completer = Completer();

  @override
  Future<TransactionSyncResult> syncPendingTransactions(String ledgerUuid) {
    calls.add('tx:$ledgerUuid');
    return _completer.future;
  }

  void complete() {
    _completer.complete(const TransactionSyncResult(synced: 1));
  }
}

class _FailingTransactionRepository extends _TransactionRepository {
  const _FailingTransactionRepository(super.calls);

  @override
  Future<TransactionSyncResult> syncPendingTransactions(String ledgerUuid) {
    calls.add('tx:$ledgerUuid');
    throw Exception('offline');
  }
}

class _TransactionErrorResultRepository extends _TransactionRepository {
  const _TransactionErrorResultRepository(super.calls);

  @override
  Future<TransactionSyncResult> syncPendingTransactions(String ledgerUuid) {
    calls.add('tx:$ledgerUuid');
    return Future.value(
      TransactionSyncResult(synced: 0, error: Exception('offline')),
    );
  }
}

class _RecordingConflictCoordinator extends ConflictCoordinator {
  _RecordingConflictCoordinator(
    this.calls, {
    this.result = const ConflictRetrySummary(),
  }) : super(
         store: ConflictStore(),
         codec: ConflictSnapshotCodec(
           database: DatabaseService(),
           profileStore: const LocalProfileStore(),
         ),
         gateway: _UnusedConflictGateway(),
         tokenStore: TokenStore(),
       );

  final List<String> calls;
  final ConflictRetrySummary result;

  @override
  Future<ConflictRetrySummary> retryQueuedLocal() async {
    calls.add('conflicts');
    return result;
  }
}

class _UnusedConflictGateway implements ConflictResolutionGateway {
  @override
  Future<ConflictMutationResult> submit(ConflictRecord record) {
    throw UnimplementedError();
  }
}
