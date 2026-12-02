import 'dart:async';

import '../database/database_service.dart';
import '../models/conflict_record.dart';
import '../models/ledger.dart';
import '../models/person.dart';
import '../preferences/local_profile_store.dart';
import '../network/api_client.dart';
import '../network/cache_session.dart';
import '../network/api_exception.dart';
import '../services/conflict_coordinator.dart';
import '../services/conflict_snapshot_codec.dart';
import '../services/sync_identity_resolver.dart';
import 'ledger_repository.dart';

abstract class PersonRepository {
  Future<List<Person>> getCachedPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  });

  Future<List<Person>> getAllPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  });

  Future<void> savePerson(Person person, {String? ledgerUuid});

  Future<void> deletePerson(String uuid, {String? ledgerUuid});

  Future<void> syncPendingPeople(String ledgerUuid);
}

class LocalPersonRepository implements PersonRepository {
  const LocalPersonRepository(this._db);

  final DatabaseService _db;

  @override
  Future<List<Person>> getCachedPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) {
    return _db.getAllPeople(includeDeleted: includeDeleted);
  }

  @override
  Future<List<Person>> getAllPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) {
    return _db.getAllPeople(includeDeleted: includeDeleted);
  }

  @override
  Future<void> savePerson(Person person, {String? ledgerUuid}) {
    return _db.savePerson(person);
  }

  @override
  Future<void> deletePerson(String uuid, {String? ledgerUuid}) {
    return _db.deletePerson(uuid);
  }

  @override
  Future<void> syncPendingPeople(String ledgerUuid) async {}
}

class RemotePersonRepository implements PersonRepository {
  RemotePersonRepository({
    required ApiClient apiClient,
    required LedgerRepository ledgerRepository,
    required DatabaseService database,
    SyncIdentityResolver? identityResolver,
    ConflictCoordinator? conflictCoordinator,
    ConflictSnapshotCodec? conflictCodec,
  }) : _apiClient = apiClient,
       _ledgerRepository = ledgerRepository,
       _db = database,
       _identityResolver = identityResolver ?? SyncIdentityResolver(database),
       _conflictCoordinator = conflictCoordinator,
       _conflictCodec = conflictCodec;

  final ApiClient _apiClient;
  final LedgerRepository _ledgerRepository;
  final DatabaseService _db;
  final SyncIdentityResolver _identityResolver;
  final ConflictCoordinator? _conflictCoordinator;
  final ConflictSnapshotCodec? _conflictCodec;

  @override
  Future<List<Person>> getCachedPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) {
    if (ledgerUuid == null) {
      return _db.getAllPeople(includeDeleted: includeDeleted);
    }
    return _cachedPeopleForLedger(ledgerUuid, includeDeleted: includeDeleted);
  }

  @override
  Future<List<Person>> getAllPeople({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) async {
    return CacheSession.run(() async {
      if (ledgerUuid != null) {
        if (await _isLocalOnlyLedger(ledgerUuid)) {
          return _cachedPeopleForLedger(
            ledgerUuid,
            includeDeleted: includeDeleted,
          );
        }
        try {
          await syncPendingPeople(ledgerUuid);
          final remoteLedgerUuid = await _identityResolver.resolveLedgerUuid(
            ledgerUuid,
          );
          final cachedPersonUuidsBeforeRefresh = await _ledgerPersonUuids(
            ledgerUuid,
          );
          await CacheSession.ensureCurrent();
          final people = await _apiClient.get<List<Person>>(
            '/api/ledgers/$remoteLedgerUuid/people',
            fromJson: (json) =>
                (json! as List<dynamic>).map(_personFromJson).toList(),
          );
          for (final person in people) {
            person.localAccountUuid = _db.scope.accountUuid;
            await _db.mergeRemotePerson(person);
          }
          await _cacheLedgerPeople(
            ledgerUuid,
            people,
            cachedPersonUuidsBeforeRefresh: cachedPersonUuidsBeforeRefresh,
          );
          return await _cachedPeopleForLedger(
            ledgerUuid,
            includeDeleted: includeDeleted,
          );
        } catch (_) {
          return await _cachedPeopleForLedger(
            ledgerUuid,
            includeDeleted: includeDeleted,
          );
        }
      }

      try {
        final ledgers = await _ledgerRepository.getAllLedgers();
        final people = <Person>[];
        for (final ledger in ledgers) {
          people.addAll(
            await getAllPeople(
              includeDeleted: includeDeleted,
              ledgerUuid: ledger.uuid,
            ),
          );
        }
        return people;
      } catch (_) {
        return _db.getAllPeople(includeDeleted: includeDeleted);
      }
    });
  }

  Future<List<Person>> _cachedPeopleForLedger(
    String ledgerUuid, {
    required bool includeDeleted,
  }) async {
    final ledgers = await _db.getAllLedgers(includeDeleted: true);
    final ledger = ledgers
        .where((ledger) => ledger.uuid == ledgerUuid)
        .firstOrNull;
    if (ledger == null) {
      return const [];
    }

    final personUuidSet = await _cachedPersonUuidsForLedger(
      ledger,
      includeDeleted: includeDeleted,
    );
    if (personUuidSet.isEmpty) {
      return const [];
    }

    final people = await _db.getAllPeople(includeDeleted: includeDeleted);
    return people
        .where((person) => personUuidSet.contains(person.uuid))
        .toList();
  }

  Future<Set<String>> _cachedPersonUuidsForLedger(
    Ledger ledger, {
    required bool includeDeleted,
  }) async {
    final personUuids = ledger.personUuids.toSet();
    if (!includeDeleted) {
      return personUuids;
    }

    final transactions = await _db.getTransactionsForLedger(
      ledger.uuid,
      includeDeleted: true,
    );
    for (final transaction in transactions) {
      personUuids.addAll(transaction.personUuids);
      final payerPersonUuid = transaction.payerPersonUuid;
      if (payerPersonUuid != null && payerPersonUuid.isNotEmpty) {
        personUuids.add(payerPersonUuid);
      }
    }
    return personUuids;
  }

  Future<void> _savePersonLocally(Person person) async {
    await _db.savePerson(person);
  }

  Future<void> _deletePersonLocally(String uuid) async {
    await _db.deletePerson(uuid);
  }

  Future<void> _cacheLedgerPeople(
    String ledgerUuid,
    List<Person> remotePeople, {
    required Set<String> cachedPersonUuidsBeforeRefresh,
  }) async {
    return _db.exclusive(() async {
      final ledgers = await _db.getAllLedgers(includeDeleted: true);
      final ledger = ledgers
          .where((ledger) => ledger.uuid == ledgerUuid)
          .firstOrNull;
      if (ledger == null) {
        return;
      }
      final activePeople = await _db.getAllPeople();
      final activePersonUuids = activePeople
          .map((person) => person.uuid)
          .toSet();
      final localPersonUuidsAddedDuringRefresh = ledger.personUuids
          .where((uuid) => !cachedPersonUuidsBeforeRefresh.contains(uuid))
          .where(activePersonUuids.contains);
      final pendingPersonUuids = <String>{};
      for (final person in await _db.getAllPeople(includeDeleted: true)) {
        if (person.pendingLedgerUuid == ledgerUuid && person.pendingSync ||
            ledger.personUuids.contains(person.uuid) &&
                (await _db.hasUnresolvedConflict('person', person.uuid) ||
                    await _db.hasUnresolvedConflict(
                      'person',
                      person.remoteSyncUuid,
                    ))) {
          pendingPersonUuids.add(person.uuid);
        }
      }
      ledger.personUuids = {
        ...await _identityResolver.resolveLocalPersonUuids(
          remotePeople.map((person) => person.uuid),
        ),
        ...localPersonUuidsAddedDuringRefresh,
        ...pendingPersonUuids,
      }.toList();
      await _db.saveLedger(ledger);
    });
  }

  Future<Set<String>> _ledgerPersonUuids(String ledgerUuid) async {
    final ledgers = await _db.getAllLedgers(includeDeleted: true);
    final ledger = ledgers
        .where((ledger) => ledger.uuid == ledgerUuid)
        .firstOrNull;
    return ledger?.personUuids.toSet() ?? const {};
  }

  Future<void> _saveRemotePerson(Person person, String ledgerUuid) async {
    if (await _isLocalOnlyLedger(ledgerUuid)) {
      await _savePersonLocally(
        person
          ..pendingSync = false
          ..syncError = null
          ..pendingLedgerUuid = null,
      );
      return;
    }
    await _savePersonLocally(
      person
        ..localAccountUuid = person.localAccountUuid ?? _db.scope.accountUuid
        ..pendingSync = true
        ..syncError = null
        ..pendingLedgerUuid = ledgerUuid,
    );

    final remoteLedgerUuid = await _identityResolver.resolveLedgerUuid(
      ledgerUuid,
    );
    if (!_looksLikeRemoteUuid(remoteLedgerUuid)) {
      return;
    }

    final data = {
      'name': person.name,
      'avatar': person.avatar,
      'linkedUserUuid': person.linkedUserUuid,
    };
    try {
      await CacheSession.ensureCurrent();
      final remotePersonUuid = await _identityResolver.resolvePersonUuid(
        person.uuid,
      );
      if (_looksLikeRemoteUuid(remotePersonUuid)) {
        final saved = await _apiClient.put<Person>(
          '/api/ledgers/$remoteLedgerUuid/people/$remotePersonUuid',
          data: {...data, 'version': person.version},
          idempotencyKey: 'update-person-$remotePersonUuid-${person.version}',
          fromJson: _personFromJson,
        );
        await _db.exclusive(() async {
          final latest = (await _db.getAllPeople(
            includeDeleted: true,
          )).where((p) => p.uuid == person.uuid).firstOrNull;
          if (latest == null || latest.version > saved.version) return;
          final changed =
              latest.name != data['name'] ||
              latest.avatar != data['avatar'] ||
              latest.linkedUserUuid != data['linkedUserUuid'] ||
              latest.isDeleted;
          latest
            ..version = saved.version
            ..pendingSync = changed
            ..syncError = null
            ..pendingLedgerUuid = changed ? ledgerUuid : null;
          if (!changed) {
            latest
              ..name = saved.name
              ..avatar = saved.avatar
              ..linkedUserUuid = saved.linkedUserUuid;
          }
          await _savePersonLocally(latest);
          await _updateMappedPersonCache(latest);
        });
        return;
      }

      final saved = await _apiClient.post<Person>(
        '/api/ledgers/$remoteLedgerUuid/people',
        data: data,
        idempotencyKey: person.uuid,
        fromJson: _personFromJson,
      );
      final localUuid = person.uuid;
      await _db.exclusive(() async {
        final latest = (await _db.getAllPeople(
          includeDeleted: true,
        )).where((p) => p.uuid == localUuid).firstOrNull;
        if (latest == null) return;
        final changed =
            latest.name != data['name'] ||
            latest.avatar != data['avatar'] ||
            latest.linkedUserUuid != data['linkedUserUuid'] ||
            latest.isDeleted;
        latest
          ..uuid = saved.uuid
          ..syncedRemoteUuid = saved.uuid
          ..localAccountUuid = latest.localAccountUuid ?? _db.scope.accountUuid
          ..version = saved.version
          ..pendingSync = changed
          ..syncError = null
          ..pendingLedgerUuid = changed ? ledgerUuid : null;
        if (!changed) {
          latest
            ..name = saved.name
            ..avatar = saved.avatar
            ..linkedUserUuid = saved.linkedUserUuid;
        }
        await _savePersonLocally(latest);
        await _db.replacePersonUuidReferences(
          oldUuid: localUuid,
          newUuid: saved.uuid,
        );
      });
    } catch (error) {
      return _db.exclusive(() async {
        if (!await CacheSession.isCurrent()) return;
        final latest = (await _db.getAllPeople(
          includeDeleted: true,
        )).where((p) => p.uuid == person.uuid).firstOrNull;
        if (latest != null &&
            (latest.name != data['name'] ||
                latest.avatar != data['avatar'] ||
                latest.linkedUserUuid != data['linkedUserUuid'] ||
                latest.isDeleted != person.isDeleted)) {
          await _savePersonLocally(latest..syncError = error.toString());
          return;
        }
        if (await _capturePersonConflict(
          error,
          person,
          ledgerUuid,
          ConflictOperation.update,
        )) {
          await _savePersonLocally(
            person
              ..pendingSync = false
              ..syncError = null
              ..pendingLedgerUuid = null,
          );
          return;
        }
        await _savePersonLocally(person..syncError = error.toString());
      });
    }
  }

  @override
  Future<void> savePerson(Person person, {String? ledgerUuid}) async {
    return CacheSession.run(() async {
      if (ledgerUuid == null) {
        throw ArgumentError('Remote person writes require ledgerUuid.');
      }

      if (await _isLocalOnlyLedger(ledgerUuid)) {
        await _savePersonLocally(
          person
            ..pendingSync = false
            ..syncError = null
            ..pendingLedgerUuid = null,
        );
        await _attachPersonToLedger(ledgerUuid, person.uuid);
        return;
      }
      await _savePersonLocally(
        person
          ..localAccountUuid = person.localAccountUuid ?? _db.scope.accountUuid
          ..pendingSync = true
          ..syncError = null
          ..pendingLedgerUuid = ledgerUuid,
      );
      await _attachPersonToLedger(ledgerUuid, person.uuid);
      unawaited(_saveRemotePerson(person, ledgerUuid));
    });
  }

  @override
  Future<void> deletePerson(String uuid, {String? ledgerUuid}) async {
    return CacheSession.run(() async {
      if (ledgerUuid == null) {
        throw ArgumentError('Remote person deletes require ledgerUuid.');
      }
      await _deletePersonLocally(uuid);
      if (await _isLocalOnlyLedger(ledgerUuid)) {
        return;
      }
      final people = await _db.getAllPeople(includeDeleted: true);
      final person = people.where((item) => item.uuid == uuid).firstOrNull;
      if (person == null) return;
      person
        ..pendingSync = true
        ..syncError = null
        ..pendingLedgerUuid = ledgerUuid;
      await _savePersonLocally(person);
      final remoteLedgerUuid = await _identityResolver.resolveLedgerUuid(
        ledgerUuid,
      );
      final remotePersonUuid = await _identityResolver.resolvePersonUuid(uuid);
      if (!_looksLikeRemoteUuid(remoteLedgerUuid) ||
          !_looksLikeRemoteUuid(remotePersonUuid)) {
        return;
      }
      unawaited(_deleteRemotePerson(person, ledgerUuid).catchError((_) {}));
    });
  }

  @override
  Future<void> syncPendingPeople(String ledgerUuid) async {
    return CacheSession.run(() async {
      if (await _isLocalOnlyLedger(ledgerUuid)) {
        return;
      }
      await _repairUnlinkedLocalSelf(ledgerUuid);
      final people = await _db.getAllPeople(includeDeleted: true);
      final pending = people.where((person) {
        return person.pendingSync && person.pendingLedgerUuid == ledgerUuid;
      });
      for (final person in pending) {
        if (person.isDeleted) {
          await _deleteRemotePerson(person, ledgerUuid);
          continue;
        }
        await _saveRemotePerson(person, ledgerUuid);
      }
    });
  }

  Future<void> _repairUnlinkedLocalSelf(String ledgerUuid) async {
    final accountUuid = _db.scope.accountUuid;
    if (accountUuid == null) return;
    final ledger = (await _db.getAllLedgers(
      includeDeleted: true,
    )).where((item) => item.uuid == ledgerUuid).firstOrNull;
    if (ledger == null ||
        ledger.isDeleted ||
        !ledger.isCloudManaged ||
        !ledger.canManageSettings) {
      return;
    }
    final referencedUuids = await _cachedPersonUuidsForLedger(
      ledger,
      includeDeleted: true,
    );
    final candidates = (await _db.getAllPeople())
        .where(
          (person) =>
              person.localAccountUuid == accountUuid &&
              person.representsLocalSelf &&
              (person.linkedUserUuid?.trim().isEmpty ?? true) &&
              !person.pendingSync &&
              person.hasSyncedRemoteCopy &&
              (referencedUuids.contains(person.uuid) ||
                  referencedUuids.contains(person.remoteSyncUuid)),
        )
        .toList();
    if (candidates.isEmpty) return;

    // Verify the mapped UUID in this ledger before changing a legacy record.
    await CacheSession.ensureCurrent();
    final remotePeople = await _apiClient.get<List<Person>>(
      '/api/ledgers/${ledger.remoteSyncUuid}/people',
      fromJson: (json) =>
          (json! as List<dynamic>).map(_personFromJson).toList(),
    );
    final profile = await LocalProfileStore(scope: _db.scope).read();
    for (final source in candidates) {
      await _db.exclusive(() async {
        final person = (await _db.getAllPeople(
          includeDeleted: true,
        )).where((p) => p.uuid == source.uuid).firstOrNull;
        if (person == null ||
            person.pendingSync ||
            person.isDeleted ||
            person.version != source.version ||
            person.name != source.name ||
            person.avatar != source.avatar ||
            person.linkedUserUuid != source.linkedUserUuid ||
            await _db.hasUnresolvedConflict('person', person.uuid)) {
          return;
        }

        final remote = remotePeople
            .where(
              (item) => item.uuid == person.remoteSyncUuid && !item.isDeleted,
            )
            .firstOrNull;
        if (remote == null ||
            (remote.linkedUserUuid != null &&
                remote.linkedUserUuid != accountUuid)) {
          return;
        }
        person
          ..version = remote.version
          ..linkedUserUuid = accountUuid
          ..name = remote.linkedUserUuid == accountUuid
              ? remote.name
              : profile.normalizedNickname
          ..avatar = remote.linkedUserUuid == accountUuid
              ? remote.avatar
              : profile.personAvatar
          ..pendingSync = remote.linkedUserUuid != accountUuid
          ..pendingLedgerUuid = remote.linkedUserUuid == accountUuid
              ? null
              : ledgerUuid
          ..syncError = null;
        await _savePersonLocally(person);
        if (!person.pendingSync) await _updateMappedPersonCache(person);
      });
    }
  }

  Future<void> _updateMappedPersonCache(Person person) async {
    if (!person.hasSyncedRemoteCopy) return;
    final alias = (await _db.getAllPeople(includeDeleted: true))
        .where(
          (item) =>
              item.uuid == person.remoteSyncUuid &&
              item.uuid != person.uuid &&
              item.localAccountUuid == person.localAccountUuid &&
              !item.pendingSync,
        )
        .firstOrNull;
    if (alias == null || await _db.hasUnresolvedConflict('person', alias.uuid)) {
      return;
    }
    await _savePersonLocally(
      Person.copy(alias)
        ..name = person.name
        ..avatar = person.avatar
        ..linkedUserUuid = person.linkedUserUuid
        ..version = person.version
        ..isLocalSelf = person.representsLocalSelf || alias.representsLocalSelf,
    );
  }

  Future<void> _deleteRemotePerson(Person person, String ledgerUuid) async {
    final remoteLedgerUuid = await _identityResolver.resolveLedgerUuid(
      ledgerUuid,
    );
    final remotePersonUuid = await _identityResolver.resolvePersonUuid(
      person.uuid,
    );
    if (!_looksLikeRemoteUuid(remoteLedgerUuid) ||
        !_looksLikeRemoteUuid(remotePersonUuid)) {
      return;
    }
    final submittedVersion = person.version;
    try {
      await CacheSession.ensureCurrent();
      await _apiClient.deleteVoid(
        '/api/ledgers/$remoteLedgerUuid/people/$remotePersonUuid',
        data: {'version': submittedVersion},
        idempotencyKey: 'delete-person-$remotePersonUuid-$submittedVersion',
      );
    } catch (error) {
      if (!await CacheSession.isCurrent()) return;
      final captured = await _db.exclusive(() async {
        final latest = (await _db.getAllPeople(
          includeDeleted: true,
        )).where((p) => p.uuid == person.uuid).firstOrNull;
        if (latest == null) return false;
        final operation = latest.isDeleted
            ? ConflictOperation.delete
            : ConflictOperation.update;
        if (await _capturePersonConflict(
          error,
          latest,
          ledgerUuid,
          operation,
        )) {
          await _savePersonLocally(
            latest
              ..pendingSync = false
              ..syncError = null
              ..pendingLedgerUuid = null,
          );
          return true;
        }
        await _savePersonLocally(latest..syncError = error.toString());
        return false;
      });
      if (captured) return;
      rethrow;
    }
    await _db.exclusive(() async {
      final latest = (await _db.getAllPeople(
        includeDeleted: true,
      )).where((p) => p.uuid == person.uuid).firstOrNull;
      if (latest == null) return;
      latest
        ..version = latest.version > submittedVersion
            ? latest.version
            : submittedVersion + 1
        ..pendingSync = !latest.isDeleted
        ..syncError = null
        ..pendingLedgerUuid = latest.isDeleted ? null : ledgerUuid;
      await _savePersonLocally(latest);
    });
  }

  Future<bool> _capturePersonConflict(
    Object error,
    Person person,
    String ledgerUuid,
    ConflictOperation operation,
  ) async {
    if (!await CacheSession.isCurrent()) return false;
    final coordinator = _conflictCoordinator;
    final codec = _conflictCodec;
    if (coordinator == null ||
        codec == null ||
        error is! ApiException ||
        !error.isConflict) {
      return false;
    }
    return coordinator.capture(
      error: error,
      operation: operation,
      ledgerUuid: ledgerUuid,
      localUuid: person.uuid,
      localSnapshot: codec.personSnapshot(person),
    );
  }

  bool _looksLikeRemoteUuid(String uuid) {
    return RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(uuid);
  }

  Future<bool> _isLocalOnlyLedger(String ledgerUuid) async {
    final ledgers = await _db.getAllLedgers(includeDeleted: true);
    final ledger = ledgers
        .where((ledger) => ledger.uuid == ledgerUuid)
        .firstOrNull;
    return ledger?.isLocalOnly == true;
  }

  Future<void> _attachPersonToLedger(
    String ledgerUuid,
    String personUuid,
  ) async {
    return _db.exclusive(() async {
      final ledgers = await _db.getAllLedgers(includeDeleted: true);
      final ledger = ledgers
          .where((ledger) => ledger.uuid == ledgerUuid)
          .firstOrNull;
      if (ledger == null || ledger.personUuids.contains(personUuid)) {
        return;
      }
      ledger.personUuids = [...ledger.personUuids, personUuid];
      await _db.saveLedger(ledger);
    });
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
}
