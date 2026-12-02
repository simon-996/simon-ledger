import 'dart:async';

import '../database/database_service.dart';
import '../models/conflict_record.dart';
import '../models/ledger.dart';
import '../models/person.dart';
import '../network/api_client.dart';
import '../network/cache_session.dart';
import '../network/api_exception.dart';
import '../network/token_store.dart';
import '../services/conflict_coordinator.dart';
import '../services/conflict_snapshot_codec.dart';
import '../services/sync_identity_resolver.dart';

class CreatedLedgerWithPeople {
  const CreatedLedgerWithPeople({required this.ledger, required this.people});

  final Ledger ledger;
  final List<Person> people;
}

class _LedgerPeopleBatch {
  const _LedgerPeopleBatch({
    required this.peopleByLedgerUuid,
    required this.people,
  });

  final Map<String, List<String>> peopleByLedgerUuid;
  final List<Person> people;
}

abstract class LedgerRepository {
  Future<List<Ledger>> getCachedLedgers({bool includeDeleted = false});

  Future<List<Ledger>> getAllLedgers({bool includeDeleted = false});

  Future<void> saveLedger(Ledger ledger);

  Future<CreatedLedgerWithPeople> createLedgerWithPeople(
    Ledger ledger,
    List<Person> people, {
    bool syncToCloud = false,
  });

  Future<void> deleteLedger(String uuid);

  Future<void> claimLedger(String uuid);

  Future<void> syncPendingWrites({String? ledgerUuid});
}

class LocalLedgerRepository implements LedgerRepository {
  const LocalLedgerRepository(this._db);

  final DatabaseService _db;

  @override
  Future<List<Ledger>> getCachedLedgers({bool includeDeleted = false}) {
    return getAllLedgers(includeDeleted: includeDeleted);
  }

  @override
  Future<List<Ledger>> getAllLedgers({bool includeDeleted = false}) async {
    final ledgers = await _db.getAllLedgers(includeDeleted: includeDeleted);
    return ledgers.where((ledger) => ledger.isLocalTemporary).toList();
  }

  @override
  Future<void> saveLedger(Ledger ledger) {
    return _db.saveLedger(ledger);
  }

  @override
  Future<CreatedLedgerWithPeople> createLedgerWithPeople(
    Ledger ledger,
    List<Person> people, {
    bool syncToCloud = false,
  }) async {
    for (final person in people) {
      await _db.savePerson(person);
    }
    ledger.personUuids = people.map((person) => person.uuid).toList();
    await _db.saveLedger(ledger);
    return CreatedLedgerWithPeople(ledger: ledger, people: people);
  }

  @override
  Future<void> deleteLedger(String uuid) {
    return _db.deleteLedger(uuid);
  }

  @override
  Future<void> claimLedger(String uuid) async {}

  @override
  Future<void> syncPendingWrites({String? ledgerUuid}) async {}
}

class RemoteLedgerRepository implements LedgerRepository {
  RemoteLedgerRepository({
    required ApiClient apiClient,
    required DatabaseService database,
    TokenStore? tokenStore,
    SyncIdentityResolver? identityResolver,
    ConflictCoordinator? conflictCoordinator,
    ConflictSnapshotCodec? conflictCodec,
  }) : _apiClient = apiClient,
       _db = database,
       _tokenStore = tokenStore,
       _identityResolver = identityResolver ?? SyncIdentityResolver(database),
       _conflictCoordinator = conflictCoordinator,
       _conflictCodec = conflictCodec;

  final ApiClient _apiClient;
  final DatabaseService _db;
  final TokenStore? _tokenStore;
  final SyncIdentityResolver _identityResolver;
  final ConflictCoordinator? _conflictCoordinator;
  final ConflictSnapshotCodec? _conflictCodec;
  static final Map<String, Future<void>> _pendingLocalLedgerUploads = {};

  @override
  Future<List<Ledger>> getCachedLedgers({bool includeDeleted = false}) async {
    final ledgers = await _db.getAllLedgers(includeDeleted: includeDeleted);
    return _visibleCachedLedgers(ledgers);
  }

  @override
  Future<List<Ledger>> getAllLedgers({bool includeDeleted = false}) async {
    return CacheSession.run(() async {
      final accountUuid =
          await _tokenStore?.readAccountUuid() ?? _db.scope.accountUuid;
      try {
        await syncPendingWrites();
        await CacheSession.ensureCurrent();
        var remote = await _apiClient.get<List<Ledger>>(
          '/api/ledgers',
          fromJson: (json) =>
              (json! as List<dynamic>).map(_ledgerFromJson).toList(),
        );
        await CacheSession.ensureCurrent();
        final hiddenBeforeBatch = _hiddenRemoteLedgerIdentities(
          await _db.getAllLedgers(includeDeleted: true),
          accountUuid,
        );
        remote = remote
            .where((l) => !hiddenBeforeBatch.contains(l.remoteSyncUuid))
            .toList();
        _LedgerPeopleBatch? batch;
        if (remote.isNotEmpty) {
          try {
            batch = await _apiClient.get<_LedgerPeopleBatch>(
              '/api/ledgers/people',
              queryParameters: {
                'ledgerUuids': remote.map((l) => l.uuid).join(','),
              },
              fromJson: _ledgerPeopleBatchFromJson,
            );
          } catch (_) {
            /* Preserve cached membership if the batch is unavailable. */
          }
        }
        await _db.exclusive(() async {
          await CacheSession.ensureCurrent();
          final cached = await _db.getAllLedgers(includeDeleted: true);
          final hidden = _hiddenRemoteLedgerIdentities(cached, accountUuid);
          if (batch != null) {
            for (final person in batch.people) {
              person.localAccountUuid = accountUuid;
              await _db.mergeRemotePerson(person);
            }
          }
          var maxOrder = cached.fold<int>(
            -1,
            (value, l) => l.sortOrder > value ? l.sortOrder : value,
          );
          for (final cloud in remote.reversed) {
            if (hidden.contains(cloud.remoteSyncUuid)) continue;
            final aliases = cached
                .where(
                  (l) =>
                      l.remoteSyncUuid == cloud.uuid &&
                      (l.localAccountUuid == accountUuid ||
                          accountUuid == null),
                )
                .toList();
            final targets = aliases.isEmpty ? [cloud] : aliases;
            for (final local in targets) {
              if (local.pendingSync ||
                  local.version > cloud.version ||
                  await _db.hasUnresolvedConflict('ledger', local.uuid) ||
                  await _db.hasUnresolvedConflict('ledger', cloud.uuid)) {
                continue;
              }
              final remotePeople = batch?.peopleByLedgerUuid[cloud.uuid];
              final localPeople = remotePeople == null
                  ? local.personUuids
                  : await _identityResolver.resolveLocalPersonUuids(
                      remotePeople,
                    );
              final pendingPeople = <Person>[];
              for (final person in await _db.getAllPeople(
                includeDeleted: true,
              )) {
                final belongsToLedger =
                    local.personUuids.contains(person.uuid) ||
                    person.pendingLedgerUuid == local.uuid ||
                    person.pendingLedgerUuid == cloud.uuid;
                if (!belongsToLedger) continue;
                if (person.pendingSync ||
                    await _db.hasUnresolvedConflict('person', person.uuid) ||
                    await _db.hasUnresolvedConflict(
                      'person',
                      person.remoteSyncUuid,
                    )) {
                  pendingPeople.add(person);
                }
              }
              local
                ..name = cloud.name
                ..baseCurrencyCode = cloud.baseCurrencyCode
                ..exchangeRateToCNY = cloud.exchangeRateToCNY
                ..currencyRatesToCny = Map.of(cloud.currencyRatesToCny)
                ..customCategories = _copyCategories(cloud.customCategories)
                ..version = cloud.version
                ..role = cloud.role
                ..members = cloud.members
                ..memberCount = cloud.memberCount
                ..personUuids = {
                  ...localPeople,
                  ...pendingPeople.map((p) => p.uuid),
                }.toList()
                ..cacheOwnerUserUuid = accountUuid
                ..localAccountUuid = accountUuid
                ..cloudPolicy = LedgerCloudPolicy.cloudManaged;
              if (aliases.isEmpty) local.sortOrder = ++maxOrder;
              await _db.saveLedger(local);
            }
          }
        });
        return await getCachedLedgers(includeDeleted: includeDeleted);
      } catch (_) {
        return getCachedLedgers(includeDeleted: includeDeleted);
      }
    }, tokenStore: _tokenStore);
  }

  @override
  Future<void> saveLedger(Ledger ledger) async {
    return CacheSession.run(() async {
      if (ledger.isLocalOnly) {
        await _db.saveLedger(
          ledger
            ..pendingSync = false
            ..syncError = null,
        );
        return;
      }

      await _db.saveLedger(
        ledger
          ..pendingSync = true
          ..syncError = null,
      );

      if (ledger.shouldUploadToCloud) {
        unawaited(
          syncPendingWrites(ledgerUuid: ledger.uuid).catchError((_) {}),
        );
        return;
      }

      unawaited(_pushRemoteLedgerUpdate(ledger));
    }, tokenStore: _tokenStore);
  }

  bool _sameRates(Map<String, double> left, Map<String, double> right) =>
      left.length == right.length &&
      left.entries.every((entry) => right[entry.key] == entry.value);

  static Map<String, List<String>> _copyCategories(
    Map<String, List<String>> categories,
  ) => {
    for (final type in const ['expense', 'income'])
      type: List<String>.of(categories[type] ?? const []),
  };

  static bool _sameCategories(
    Map<String, List<String>> left,
    Map<String, List<String>> right,
  ) {
    for (final type in const ['expense', 'income']) {
      final a = left[type] ?? const <String>[];
      final b = right[type] ?? const <String>[];
      if (a.length != b.length) return false;
      for (var index = 0; index < a.length; index++) {
        if (a[index] != b[index]) return false;
      }
    }
    return true;
  }

  Future<void> _pushRemoteLedgerUpdate(Ledger ledger) async {
    final submittedRates = Map.of(ledger.currencyRatesToCny);
    final submittedCategories = _copyCategories(ledger.customCategories);
    final data = {
      'name': ledger.name,
      'baseCurrencyCode': ledger.baseCurrencyCode,
      'exchangeRateToCny': ledger.exchangeRateToCNY,
      'currencyRatesToCny': ledger.effectiveCurrencyRatesToCny,
      'customCategories': submittedCategories,
      'version': ledger.version,
    };
    try {
      await CacheSession.ensureCurrent();
      final saved = await _apiClient.put<Ledger>(
        '/api/ledgers/${ledger.remoteSyncUuid}',
        data: data,
        idempotencyKey:
            'update-ledger-${ledger.remoteSyncUuid}-${ledger.version}',
        fromJson: _ledgerFromJson,
      );
      await _db.exclusive(() async {
        final latest = (await _db.getAllLedgers(
          includeDeleted: true,
        )).where((l) => l.uuid == ledger.uuid).firstOrNull;
        if (latest == null || latest.version > saved.version) return;
        final changed =
            latest.name != data['name'] ||
            latest.baseCurrencyCode != data['baseCurrencyCode'] ||
            latest.exchangeRateToCNY != data['exchangeRateToCny'] ||
            !_sameRates(latest.currencyRatesToCny, submittedRates) ||
            !_sameCategories(latest.customCategories, submittedCategories) ||
            latest.isDeleted;
        await _db.saveLedger(
          latest
            ..version = saved.version
            ..customCategories = _copyCategories(saved.customCategories)
            ..pendingSync = changed
            ..syncError = null,
        );
      });
    } catch (error) {
      return _db.exclusive(() async {
        if (!await CacheSession.isCurrent()) return;
        final latest = (await _db.getAllLedgers(
          includeDeleted: true,
        )).where((l) => l.uuid == ledger.uuid).firstOrNull;
        if (latest == null) return;
        final changed =
            latest.name != data['name'] ||
            latest.baseCurrencyCode != data['baseCurrencyCode'] ||
            latest.exchangeRateToCNY != data['exchangeRateToCny'] ||
            !_sameRates(latest.currencyRatesToCny, submittedRates) ||
            !_sameCategories(latest.customCategories, submittedCategories) ||
            latest.isDeleted;
        ledger = latest;
        if (changed) {
          await _db.saveLedger(ledger..syncError = error.toString());
          return;
        }
        if (await _captureLedgerConflict(
          error,
          ledger,
          ConflictOperation.update,
        )) {
          await _db.saveLedger(
            ledger
              ..pendingSync = false
              ..syncError = null,
          );
          return;
        }
        await _db.saveLedger(ledger..syncError = error.toString());
      });
    }
  }

  @override
  Future<CreatedLedgerWithPeople> createLedgerWithPeople(
    Ledger ledger,
    List<Person> people, {
    bool syncToCloud = false,
  }) async {
    return CacheSession.run(() async {
      if (syncToCloud) {
        final accountUuid =
            await _tokenStore?.readAccountUuid() ?? _db.scope.accountUuid;
        if (accountUuid == null || accountUuid.isEmpty) {
          throw StateError('请先登录后再同步账本。');
        }
        final accountPeople = people
            .map(
              (person) => Person()
                ..uuid = person.uuid
                ..version = person.version
                ..name = person.name
                ..avatar = person.avatar
                ..isLocalSelf = person.representsLocalSelf
                ..linkedUserUuid = person.linkedUserUuid
                ..pendingLedgerUuid = ledger.uuid
                ..localAccountUuid = accountUuid,
            )
            .toList();
        for (final person in accountPeople) {
          await _db.savePerson(person);
        }
        ledger
          ..personUuids = accountPeople.map((person) => person.uuid).toList()
          ..localAccountUuid = accountUuid
          ..cloudPolicy = LedgerCloudPolicy.uploadRequested
          ..pendingSync = true
          ..claimPending = false
          ..syncedRemoteUuid = null
          ..syncError = null;
        await _db.saveLedger(ledger);
        return CreatedLedgerWithPeople(ledger: ledger, people: accountPeople);
      }

      final guestPeople = people
          .map(
            (person) => Person()
              ..uuid = _db.scope.isAccount
                  ? 'guest:${person.uuid}'
                  : person.uuid
              ..version = person.version
              ..name = person.name
              ..avatar = person.avatar
              ..isLocalSelf = person.representsLocalSelf
              ..linkedUserUuid = person.linkedUserUuid
              ..pendingLedgerUuid = ledger.uuid
              ..localAccountUuid = null,
          )
          .toList();
      for (final person in guestPeople) {
        await _db.savePerson(person);
      }
      ledger
        ..personUuids = guestPeople.map((person) => person.uuid).toList()
        ..localAccountUuid = null
        ..cloudPolicy = LedgerCloudPolicy.localOnly
        ..pendingSync = false
        ..claimPending = false
        ..syncError = null;
      await _db.saveLedger(ledger);
      return CreatedLedgerWithPeople(ledger: ledger, people: guestPeople);
    }, tokenStore: _tokenStore);
  }

  @override
  Future<void> claimLedger(String uuid) async {
    return CacheSession.run(() async {
      final accountUuid =
          await _tokenStore?.readAccountUuid() ?? _db.scope.accountUuid;
      if (accountUuid == null || accountUuid.isEmpty) {
        throw StateError('请先登录后再同步账本。');
      }
      await _db.claimLedger(uuid, accountUuid);
      final ledger = (await _db.getAllLedgers(
        includeDeleted: true,
      )).where((item) => item.uuid == uuid).firstOrNull;
      if (ledger == null) return;
      ledger
        ..localAccountUuid = accountUuid
        ..cloudPolicy = LedgerCloudPolicy.uploadRequested
        ..pendingSync = true
        ..claimPending = true
        ..syncError = null;
      await _db.saveLedger(ledger);
    }, tokenStore: _tokenStore);
  }

  Future<CreatedLedgerWithPeople> _createLedgerWithPeopleRemote(
    Ledger ledger,
    List<Person> people,
  ) async {
    final saved = await _apiClient.post<CreatedLedgerWithPeople>(
      '/api/ledgers/with-people',
      data: {
        'name': ledger.name,
        'baseCurrencyCode': ledger.baseCurrencyCode,
        'exchangeRateToCny': ledger.exchangeRateToCNY,
        'currencyRatesToCny': ledger.effectiveCurrencyRatesToCny,
        'customCategories': ledger.customCategories,
        'people': people.map(_personToJson).toList(),
      },
      idempotencyKey: ledger.uuid,
      fromJson: _createdLedgerWithPeopleFromJson,
    );

    return saved;
  }

  Future<void> _syncPendingLocalLedgers({String? ledgerUuid}) async {
    final cachedLedgers = await _db.getAllLedgers(includeDeleted: true);
    for (final ledger in cachedLedgers) {
      if (ledgerUuid != null && ledger.uuid != ledgerUuid) {
        continue;
      }
      await _syncPendingLocalLedger(ledger.uuid);
    }
  }

  Future<void> _syncPendingLocalLedger(String ledgerUuid) {
    final uploadKey = '${_db.scope.storageKey}:$ledgerUuid';
    final current = _pendingLocalLedgerUploads[uploadKey];
    if (current != null) {
      return current;
    }
    late final Future<void> sync;
    sync = _syncPendingLocalLedgerNow(ledgerUuid).whenComplete(() {
      if (identical(_pendingLocalLedgerUploads[uploadKey], sync)) {
        _pendingLocalLedgerUploads.remove(uploadKey);
      }
    });
    _pendingLocalLedgerUploads[uploadKey] = sync;
    return sync;
  }

  Future<void> _syncPendingLocalLedgerNow(String ledgerUuid) async {
    final cachedLedgers = await _db.getAllLedgers(includeDeleted: true);
    final ledger = cachedLedgers
        .where((ledger) => ledger.uuid == ledgerUuid)
        .firstOrNull;
    if (ledger == null ||
        _looksLikeRemoteUuid(ledger.uuid) ||
        ledger.hasSyncedRemoteCopy ||
        !ledger.shouldUploadToCloud ||
        ledger.isDeleted) {
      return;
    }

    final cachedPeople = await _db.getAllPeople(includeDeleted: true);
    final peopleByUuid = {
      for (final person in cachedPeople) person.uuid: person,
    };
    final transactions = await _db.getTransactionsForLedger(ledger.uuid);
    final referencedPersonUuids = <String>{
      ...ledger.personUuids,
      for (final transaction in transactions) ...transaction.personUuids,
      for (final transaction in transactions)
        if (transaction.payerPersonUuid != null) transaction.payerPersonUuid!,
    };
    final people = referencedPersonUuids
        .map((uuid) => peopleByUuid[uuid])
        .whereType<Person>()
        .toList();
    final localLedgerUuid = ledger.uuid;
    final submittedName = ledger.name;
    final submittedBase = ledger.baseCurrencyCode;
    final submittedRate = ledger.exchangeRateToCNY;
    final submittedRates = Map.of(ledger.currencyRatesToCny);
    final submittedCategories = _copyCategories(ledger.customCategories);
    await CacheSession.ensureCurrent();
    final created = await _createLedgerWithPeopleRemote(ledger, people);
    await _db.exclusive(() async {
      final latest = (await _db.getAllLedgers(
        includeDeleted: true,
      )).where((l) => l.uuid == localLedgerUuid).firstOrNull;
      if (latest == null) return;
      final changed =
          latest.name != submittedName ||
          latest.baseCurrencyCode != submittedBase ||
          latest.exchangeRateToCNY != submittedRate ||
          !_sameCategories(latest.customCategories, submittedCategories) ||
          latest.isDeleted ||
          latest.currencyRatesToCny.length != submittedRates.length ||
          latest.currencyRatesToCny.entries.any(
            (e) => submittedRates[e.key] != e.value,
          );
      latest
        ..syncedRemoteUuid = created.ledger.uuid
        ..cloudPolicy = LedgerCloudPolicy.cloudManaged
        ..version = created.ledger.version
        ..role = created.ledger.role
        ..memberCount = created.ledger.memberCount
        ..members = created.ledger.members
        ..pendingSync = changed
        ..syncError = null;
      await _db.saveLedger(latest);
      for (
        var index = 0;
        index < people.length && index < created.people.length;
        index += 1
      ) {
        await _identityResolver.recordPersonMapping(
          localUuid: people[index].uuid,
          remoteUuid: created.people[index].uuid,
        );
      }
      final latestTransactions = await _db.getTransactionsForLedger(
        localLedgerUuid,
        includeDeleted: true,
      );
      for (final transaction in latestTransactions) {
        await _db.saveTransaction(
          transaction
            ..clientOperationId ??= transaction.uuid
            ..pendingSync = true
            ..syncError = null,
        );
      }
    });
  }

  Future<void> _syncPendingLedgerWrites({String? ledgerUuid}) async {
    final cachedLedgers = await _db.getAllLedgers(includeDeleted: true);
    for (final ledger in cachedLedgers) {
      if (ledgerUuid != null && ledger.uuid != ledgerUuid) {
        continue;
      }
      if (!ledger.pendingSync) {
        continue;
      }
      if (ledger.isDeleted) {
        try {
          await _removeRemoteLedgerAccess(ledger);
        } catch (error) {
          // The removal path already stored the error on the latest row.
        }
      } else {
        await _pushRemoteLedgerUpdate(ledger);
      }
    }
  }

  @override
  Future<void> syncPendingWrites({String? ledgerUuid}) async {
    return CacheSession.run(() async {
      await _syncPendingLocalLedgers(ledgerUuid: ledgerUuid);
      await _syncPendingLedgerWrites(ledgerUuid: ledgerUuid);
    }, tokenStore: _tokenStore);
  }

  List<Ledger> _mergeSyncedLocalTemporaryLedgers(List<Ledger> ledgers) {
    final mergedByIdentity = <String, Ledger>{};
    final localTemporaryLedgers = ledgers
        .where((ledger) => ledger.isLocalTemporary)
        .toList();
    final cloudLedgers = ledgers
        .where((ledger) => !ledger.isLocalTemporary)
        .toList();
    for (final ledger in [...localTemporaryLedgers, ...cloudLedgers]) {
      final identity = ledger.remoteSyncUuid;
      mergedByIdentity.putIfAbsent(identity, () => ledger);
    }
    final merged = mergedByIdentity.values.toList();
    merged.sort((left, right) {
      final order = right.sortOrder.compareTo(left.sortOrder);
      if (order != 0) return order;
      if (left.isLocalTemporary == right.isLocalTemporary) return 0;
      return left.isLocalTemporary ? -1 : 1;
    });
    return merged;
  }

  Future<List<Ledger>> _visibleCachedLedgers(List<Ledger> ledgers) async {
    final tokenStore = _tokenStore;
    if (tokenStore == null) {
      return _mergeSyncedLocalTemporaryLedgers(ledgers);
    }
    final accountUuid = await tokenStore.readAccountUuid();
    return _mergeSyncedLocalTemporaryLedgers(
      ledgers.where((ledger) {
        return ledger.isLocalTemporary ||
            ledger.cacheOwnerUserUuid == accountUuid && accountUuid != null;
      }).toList(),
    );
  }

  Set<String> _hiddenRemoteLedgerIdentities(
    List<Ledger> cachedLedgers,
    String? accountUuid,
  ) {
    return {
      for (final ledger in cachedLedgers)
        if (ledger.isDeleted &&
            ledger.isCloudManaged &&
            _isCurrentAccountCache(ledger, accountUuid)) ...[
          ledger.uuid,
          ledger.remoteSyncUuid,
        ],
    };
  }

  bool _isCurrentAccountCache(Ledger ledger, String? accountUuid) {
    if (accountUuid == null) {
      return true;
    }
    final owner = ledger.cacheOwnerUserUuid;
    return owner == null || owner == accountUuid;
  }

  bool _looksLikeRemoteUuid(String uuid) {
    return RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(uuid);
  }

  @override
  Future<void> deleteLedger(String uuid) async {
    return CacheSession.run(() async {
      final currentLedgers = await _db.getAllLedgers(includeDeleted: true);
      final currentLedger = currentLedgers
          .where((item) => item.uuid == uuid || item.syncedRemoteUuid == uuid)
          .firstOrNull;
      final isLeaveAction =
          currentLedger != null && _shouldLeaveRemoteLedger(currentLedger);

      if (isLeaveAction) {
        await _db.hideLedger(uuid);
      } else {
        await _db.deleteLedger(uuid);
      }

      final ledgers = await _db.getAllLedgers(includeDeleted: true);
      final ledger = ledgers
          .where((item) => item.uuid == uuid || item.syncedRemoteUuid == uuid)
          .firstOrNull;
      if (ledger == null) {
        return;
      }
      if (ledger.isLocalOnly) {
        return;
      }
      ledger.cacheOwnerUserUuid ??= await _tokenStore?.readAccountUuid();
      await _db.saveLedger(
        ledger
          ..pendingSync = true
          ..syncError = null,
      );
      unawaited(_removeRemoteLedgerAccess(ledger).catchError((_) {}));
    }, tokenStore: _tokenStore);
  }

  Future<void> _removeRemoteLedgerAccess(Ledger ledger) async {
    final isRemote = _looksLikeRemoteUuid(ledger.remoteSyncUuid);
    final isLeave = _shouldLeaveRemoteLedger(ledger);
    final version = await _accessMutationVersion(ledger, isLeave: isLeave);
    try {
      await CacheSession.ensureCurrent();
      if (isRemote && isLeave) {
        await _apiClient.postVoid(
          '/api/ledgers/${ledger.remoteSyncUuid}/leave',
          data: {'version': version},
          idempotencyKey: 'leave-ledger-${ledger.remoteSyncUuid}-$version',
        );
      } else if (isRemote) {
        await _apiClient.deleteVoid(
          '/api/ledgers/${ledger.remoteSyncUuid}',
          data: {'version': version},
          idempotencyKey: 'delete-ledger-${ledger.remoteSyncUuid}-$version',
        );
      }
    } catch (error) {
      if (!await CacheSession.isCurrent()) return;
      final captured = await _db.exclusive(() async {
        final latest = (await _db.getAllLedgers(
          includeDeleted: true,
        )).where((l) => l.uuid == ledger.uuid).firstOrNull;
        if (latest == null) return false;
        final operation = latest.isDeleted
            ? ConflictOperation.delete
            : ConflictOperation.update;
        if (await _captureLedgerConflict(
          error,
          latest,
          operation,
          isLeave: isLeave && latest.isDeleted,
        )) {
          await _db.saveLedger(
            latest
              ..pendingSync = false
              ..syncError = null,
          );
          return true;
        }
        await _db.saveLedger(latest..syncError = error.toString());
        return false;
      });
      if (captured) return;
      rethrow;
    }
    await _db.exclusive(() async {
      final latest = (await _db.getAllLedgers(
        includeDeleted: true,
      )).where((l) => l.uuid == ledger.uuid).firstOrNull;
      if (latest == null) return;
      if (isRemote && !isLeave && latest.version <= version) {
        latest.version = version + 1;
      }
      await _db.saveLedger(
        latest
          ..pendingSync = !latest.isDeleted
          ..syncError = null,
      );
    });
  }

  Future<int> _accessMutationVersion(
    Ledger ledger, {
    required bool isLeave,
  }) async {
    if (!isLeave) return ledger.version;
    final accountUuid = await _tokenStore?.readAccountUuid();
    final member = ledger.members.where((item) {
      return accountUuid != null && item.userUuid == accountUuid;
    }).firstOrNull;
    return member?.version ?? ledger.version;
  }

  Future<bool> _captureLedgerConflict(
    Object error,
    Ledger ledger,
    ConflictOperation operation, {
    bool isLeave = false,
  }) async {
    if (!await CacheSession.isCurrent()) return false;
    final coordinator = _conflictCoordinator;
    final codec = _conflictCodec;
    if (coordinator == null ||
        codec == null ||
        error is! ApiException ||
        !error.isConflict) {
      return false;
    }
    final payload = error.conflict!;
    if (payload.entityType == ConflictEntityType.member) {
      final member = ledger.members.where((item) {
        return item.uuid == payload.entityUuid;
      }).firstOrNull;
      final snapshot = member == null
          ? <String, Object?>{
              'uuid': payload.entityUuid,
              'role': ledger.role,
              'version': payload.submittedVersion,
            }
          : codec.memberSnapshot(member);
      if (isLeave) snapshot['leaveLedger'] = true;
      return coordinator.capture(
        error: error,
        operation: operation,
        ledgerUuid: ledger.uuid,
        localUuid: payload.entityUuid,
        localSnapshot: snapshot,
      );
    }
    return coordinator.capture(
      error: error,
      operation: operation,
      ledgerUuid: ledger.uuid,
      localUuid: ledger.uuid,
      localSnapshot: codec.ledgerSnapshot(ledger),
    );
  }

  bool _shouldLeaveRemoteLedger(Ledger ledger) {
    if (ledger.isLocalOnly) {
      return false;
    }
    final role = ledger.role?.trim().toLowerCase();
    if (role == 'owner') {
      return false;
    }
    return role != null || ledger.isShared;
  }

  static Ledger _ledgerFromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Ledger()
      ..uuid = map['uuid'].toString()
      ..version = (map['version'] as num?)?.toInt() ?? 1
      ..name = map['name'].toString()
      ..baseCurrencyCode = map['baseCurrencyCode'].toString()
      ..exchangeRateToCNY =
          (map['exchangeRateToCny'] as num?)?.toDouble() ?? 1.0
      ..currencyRatesToCny = Ledger.decodeCurrencyRates(
        map['currencyRatesToCny'],
      )
      ..customCategories = Ledger.decodeCustomCategories(
        map['customCategories'],
      )
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = map['role']?.toString()
      ..memberCount = (map['memberCount'] as num?)?.toInt() ?? 1
      ..members = (map['members'] as List<dynamic>? ?? [])
          .map(_memberFromJson)
          .toList();
  }

  static Map<String, dynamic> _personToJson(Person person) {
    return {
      'name': person.name,
      'avatar': person.avatar,
      'linkedUserUuid': person.linkedUserUuid,
    };
  }

  static Person _personFromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Person()
      ..uuid = map['uuid'].toString()
      ..version = (map['version'] as num?)?.toInt() ?? 1
      ..name = map['name'].toString()
      ..avatar = map['avatar']?.toString() ?? ''
      ..linkedUserUuid = map['linkedUserUuid']?.toString();
  }

  static CreatedLedgerWithPeople _createdLedgerWithPeopleFromJson(
    Object? json,
  ) {
    final map = json! as Map<String, dynamic>;
    final ledger = _ledgerFromJson(map['ledger']);
    final people = (map['people'] as List<dynamic>? ?? [])
        .map(_personFromJson)
        .toList();
    ledger.personUuids = people.map((person) => person.uuid).toList();
    return CreatedLedgerWithPeople(ledger: ledger, people: people);
  }

  static LedgerMemberSummary _memberFromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return LedgerMemberSummary(
      uuid: map['uuid']?.toString() ?? '',
      userUuid: map['userUuid']?.toString(),
      nickname: map['nickname']?.toString(),
      avatar: map['avatar']?.toString(),
      role: map['role']?.toString(),
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  static _LedgerPeopleBatch _ledgerPeopleBatchFromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    final peopleByUuid = <String, Person>{};
    final peopleByLedgerUuid = map.map((ledgerUuid, peopleJson) {
      final people = (peopleJson as List<dynamic>)
          .map(_personFromJson)
          .toList();
      for (final person in people) {
        peopleByUuid[person.uuid] = person;
      }
      return MapEntry(ledgerUuid, people.map((person) => person.uuid).toList());
    });
    return _LedgerPeopleBatch(
      peopleByLedgerUuid: peopleByLedgerUuid,
      people: peopleByUuid.values.toList(),
    );
  }
}
