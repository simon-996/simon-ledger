import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_data_scope.dart';
import 'ledger_store.dart';
import '../network/cache_session.dart';
import '../models/ledger.dart';
import '../models/local_profile.dart';
import '../models/person.dart';
import '../models/transaction_date_precision.dart';
import '../models/transaction_record.dart';
import '../preferences/local_profile_store.dart';

class LocalStorageCorruptionException implements Exception {
  const LocalStorageCorruptionException(this.key, this.detail);

  final String key;
  final String detail;

  @override
  String toString() => '本地数据损坏（$key）：$detail，且没有可用备份。';
}

class DatabaseService {
  static const _legacyPeopleKey = 'local_store.people.v1';
  static const _legacyLedgersKey = 'local_store.ledgers.v1';
  static const _legacyTransactionsKey = 'local_store.transactions.v1';
  static const _migrationKey = 'local_store.scope_migration.v2';

  DatabaseService({
    this.scope = const LocalDataScope.guest(),
    LedgerStore? store,
  }) : _store = store;

  final LedgerStore? _store;
  static LedgerStore? _defaultStore;
  LedgerStore? get _activeStore => _store ?? _defaultStore;

  /// Old v1 rows must first be assigned to their account by the v2 migrator.
  /// Each v2 collection is imported once, on first use in a v3 transaction.
  static Future<void> enableStorage(LedgerStore store) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_migrationKey) != true) {
      await DatabaseService().init();
    }
    _defaultStore = store;
  }

  final LocalDataScope scope;

  // One queue for every instance and scope. Composite mutations (claims and
  // reference replacement) hold the same lock, so they cannot lose row writes.
  static bool _storageBusy = false;
  static final _storageQueue = <void Function()>[];
  static final _storageZoneKey = Object();
  static final Map<String, _CachedJsonList> _jsonCache = {};

  static void _drainStorageQueue() {
    if (_storageBusy || _storageQueue.isEmpty) return;
    _storageBusy = true;
    _storageQueue.removeAt(0)();
  }

  Future<T> exclusive<T>(Future<T> Function() action) {
    if (Zone.current[_storageZoneKey] == true) return action();
    final result = Completer<T>();
    final callerZone = Zone.current;
    _storageQueue.add(() {
      callerZone.run(() async {
        try {
          final value = await runZoned(
            () => _activeStore?.atomic(action) ?? action(),
            zoneValues: {_storageZoneKey: true},
          );
          _storageBusy = false;
          _drainStorageQueue();
          result.complete(value);
        } catch (error, stack) {
          _storageBusy = false;
          _drainStorageQueue();
          result.completeError(error, stack);
        }
      });
    });
    _drainStorageQueue();
    return result.future;
  }

  Future<void>? _migrationFuture;

  Future<void> init() async {
    return exclusive(() async {
      await _ensureReady();
      if (!scope.isGuest) return;

      final profile = await const LocalProfileStore().read();
      final people = await _readPeople();
      if (people.isEmpty) {
        await _writePeople([
          Person()
            ..id = 1
            ..uuid = 'self'
            ..isLocalSelf = true
            ..name = profile.normalizedNickname
            ..avatar = profile.personAvatar,
        ]);
        return;
      }
      await _syncLocalSelfPerson(people, profile);
    });
  }

  Future<void> _ensureReady() {
    return _migrationFuture ??= _migrateLegacyStore();
  }

  Future<void> _migrateLegacyStore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await CacheSession.isCurrent()) return;
    if (prefs.getBool(_migrationKey) != true) {
      final oldLedgers = (await _readJsonList(
        _legacyLedgersKey,
      )).map(_ledgerFromJson).toList();
      final oldPeople = (await _readJsonList(
        _legacyPeopleKey,
      )).map(_personFromJson).toList();
      final oldTransactions = (await _readJsonList(
        _legacyTransactionsKey,
      )).map(_transactionFromJson).toList();

      final ledgerByUuid = {
        for (final ledger in oldLedgers) ledger.uuid: ledger,
      };
      for (final ledger in oldLedgers) {
        final owner = ledger.cacheOwnerUserUuid?.trim();
        ledger.localAccountUuid = owner == null || owner.isEmpty ? null : owner;
        if (ledger.localAccountUuid == null && ledger.isCloudManaged) {
          ledger.isDeleted = true;
        }
      }

      final peopleByLedgerUuid = <String, String?>{};
      for (final ledger in oldLedgers) {
        for (final personUuid in ledger.personUuids) {
          final previous = peopleByLedgerUuid[personUuid];
          final current = ledger.localAccountUuid;
          if (!peopleByLedgerUuid.containsKey(personUuid) ||
              previous == current) {
            peopleByLedgerUuid[personUuid] = current;
          } else {
            peopleByLedgerUuid[personUuid] = null;
          }
        }
      }
      for (final person in oldPeople) {
        person.localAccountUuid = peopleByLedgerUuid[person.uuid];
      }
      for (final transaction in oldTransactions) {
        transaction.localAccountUuid =
            ledgerByUuid[transaction.ledgerUuid]?.localAccountUuid;
      }

      await _writeMigratedLedgers(oldLedgers);
      await _writeMigratedPeople(oldPeople);
      await _writeMigratedTransactions(oldTransactions);
      if (!await CacheSession.isCurrent()) return;
      await prefs.setBool(_migrationKey, true);
      await prefs.remove(_legacyPeopleKey);
      await prefs.remove(_legacyLedgersKey);
      await prefs.remove(_legacyTransactionsKey);
    }
    await _repairGuestCloudOwnership();
  }

  Future<void> _repairGuestCloudOwnership() async {
    const guest = LocalDataScope.guest();
    final ledgers = await _readLedgersForScope(guest);
    final cloud = ledgers.where((l) => l.isCloudManaged).toList();
    final people = await _readPeopleForScope(guest);
    if (cloud.isEmpty && !people.any((p) => p.hasSyncedRemoteCopy)) return;
    final transactions = await _readTransactionsForScope(guest);
    final cloudIds = {for (final l in cloud) l.uuid};
    final localReferences = {
      for (final l in ledgers.where((l) => !cloudIds.contains(l.uuid)))
        ...l.personUuids,
      for (final t in transactions.where(
        (t) => !cloudIds.contains(t.ledgerUuid),
      ))
        ...t.personUuids,
      for (final t in transactions.where(
        (t) => !cloudIds.contains(t.ledgerUuid),
      ))
        if (t.payerPersonUuid != null) t.payerPersonUuid!,
    };
    final ownersByPerson = <String, Set<String?>>{};
    final ownerByLedger = <String, String?>{};
    final quarantine = await _readJsonList(
      'local_store.guest.cloud_quarantine.v1',
    );
    for (final l in cloud) {
      final candidate = l.cacheOwnerUserUuid?.trim();
      final owner = candidate == null || candidate.isEmpty ? null : candidate;
      ownerByLedger[l.uuid] = owner;
      final refs = {
        ...l.personUuids,
        for (final t in transactions.where((t) => t.ledgerUuid == l.uuid))
          ...t.personUuids,
        for (final t in transactions.where((t) => t.ledgerUuid == l.uuid))
          if (t.payerPersonUuid != null) t.payerPersonUuid!,
      };
      for (final id in refs) {
        ownersByPerson.putIfAbsent(id, () => {}).add(owner);
      }
      if (owner == null) {
        quarantine.add({'entityType': 'ledger', 'value': _ledgerToJson(l)});
      } else {
        final target = LocalDataScope.account(owner);
        final existing = await _readLedgersForScope(target);
        if (!existing.any(
          (item) =>
              item.uuid == l.uuid || item.remoteSyncUuid == l.remoteSyncUuid,
        )) {
          l.localAccountUuid = owner;
          existing.add(l);
          await _writeLedgersForScope(target, existing);
        }
      }
    }
    // A crash between the old invite's person and ledger saves could leave an
    // orphan cloud person. Its explicit linked account is the only safe owner.
    for (final person in people) {
      if (ownersByPerson.containsKey(person.uuid) ||
          localReferences.contains(person.uuid) ||
          !person.hasSyncedRemoteCopy) {
        continue;
      }
      final owner = person.linkedUserUuid?.trim();
      ownersByPerson[person.uuid] = {
        owner == null || owner.isEmpty ? null : owner,
      };
    }
    for (final p in people.where((p) => ownersByPerson.containsKey(p.uuid))) {
      final owners = ownersByPerson[p.uuid]!;
      final owner = owners.length == 1 ? owners.single : null;
      if (owner == null) {
        quarantine.add({'entityType': 'person', 'value': _personToJson(p)});
      } else {
        final target = LocalDataScope.account(owner);
        final existing = await _readPeopleForScope(target);
        if (!existing.any((item) => item.uuid == p.uuid)) {
          existing.add(Person.copy(p)..localAccountUuid = owner);
          await _writePeopleForScope(target, existing);
        }
      }
    }
    for (final t in transactions.where(
      (t) => cloudIds.contains(t.ledgerUuid),
    )) {
      final owner = ownerByLedger[t.ledgerUuid];
      if (owner == null) {
        quarantine.add({
          'entityType': 'transaction',
          'value': _transactionToJson(t),
        });
      } else {
        final target = LocalDataScope.account(owner);
        final existing = await _readTransactionsForScope(target);
        if (!existing.any((item) => item.uuid == t.uuid)) {
          t.localAccountUuid = owner;
          existing.add(t);
          await _writeTransactionsForScope(target, existing);
        }
      }
    }
    // Preserve uncertain records for recovery, outside all visible namespaces.
    if (quarantine.isNotEmpty) {
      await _writeJsonList('local_store.guest.cloud_quarantine.v1', quarantine);
    }
    ledgers.removeWhere((l) => cloudIds.contains(l.uuid));
    people.removeWhere(
      (p) =>
          ownersByPerson.containsKey(p.uuid) &&
          !localReferences.contains(p.uuid),
    );
    transactions.removeWhere((t) => cloudIds.contains(t.ledgerUuid));
    await _writeLedgersForScope(guest, ledgers);
    await _writePeopleForScope(guest, people);
    await _writeTransactionsForScope(guest, transactions);
  }

  Future<void> _writeMigratedLedgers(List<Ledger> ledgers) async {
    final byScope = <String, List<Ledger>>{};
    for (final ledger in ledgers) {
      byScope
          .putIfAbsent(_scopeKey(ledger.localAccountUuid), () => [])
          .add(ledger);
    }
    for (final entry in byScope.entries) {
      await _writeJsonList(
        'local_store.${entry.key}.ledgers.v2',
        entry.value.map(_ledgerToJson).toList(),
      );
    }
  }

  Future<void> _writeMigratedPeople(List<Person> people) async {
    final byScope = <String, List<Person>>{};
    for (final person in people) {
      byScope
          .putIfAbsent(_scopeKey(person.localAccountUuid), () => [])
          .add(person);
    }
    for (final entry in byScope.entries) {
      await _writeJsonList(
        'local_store.${entry.key}.people.v2',
        entry.value.map(_personToJson).toList(),
      );
    }
  }

  Future<void> _writeMigratedTransactions(
    List<TransactionRecord> transactions,
  ) async {
    final byScope = <String, List<TransactionRecord>>{};
    for (final transaction in transactions) {
      byScope
          .putIfAbsent(_scopeKey(transaction.localAccountUuid), () => [])
          .add(transaction);
    }
    for (final entry in byScope.entries) {
      await _writeJsonList(
        'local_store.${entry.key}.transactions.v2',
        entry.value.map(_transactionToJson).toList(),
      );
    }
  }

  String _scopeKey(String? accountUuid) {
    return accountUuid == null || accountUuid.isEmpty
        ? 'guest'
        : 'account.$accountUuid';
  }

  Future<void> _syncLocalSelfPerson(
    List<Person> people,
    LocalProfile profile,
  ) async {
    var changed = false;
    for (final person in people) {
      if (!person.representsLocalSelf) continue;
      final name = profile.normalizedNickname;
      final avatar = profile.personAvatar;
      if (person.name == name && person.avatar == avatar) continue;
      person
        ..name = name
        ..avatar = avatar;
      changed = true;
    }
    if (changed) await _writePeople(people);
  }

  // Person operations
  Future<List<Person>> getAllPeople({bool includeDeleted = false}) async {
    return exclusive(() async {
      await _ensureReady();
      final people = await _visiblePeople();
      if (includeDeleted) return people;
      return people.where((person) => !person.isDeleted).toList();
    });
  }

  Future<void> savePerson(Person person) async {
    return exclusive(() async {
      await _ensureReady();
      final target = await _personTargetScope(person);
      final people = await _readPeopleForScope(target);
      _upsertByUuid<Person>(
        people,
        person,
        uuidOf: (value) => value.uuid,
        assignId: (value) => value.id = _nextId(people.map((item) => item.id)),
      );
      await _writePeopleForScope(target, people);
    });
  }

  Future<void> deletePerson(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      final found = await _findPersonWithScope(uuid);
      if (found == null) return;
      final people = await _readPeopleForScope(found.key);
      final person = people.where((item) => item.uuid == uuid).firstOrNull;
      if (person == null) return;
      person.isDeleted = true;
      await _writePeopleForScope(found.key, people);
    });
  }

  Future<void> replacePersonUuidReferences({
    required String oldUuid,
    required String newUuid,
  }) async {
    return exclusive(() async {
      await _ensureReady();
      if (oldUuid == newUuid) return;

      for (final target in _visibleScopes()) {
        final people = await _readPeopleForScope(target);
        final oldIndex = people.indexWhere((person) => person.uuid == oldUuid);
        final newIndex = people.indexWhere((person) => person.uuid == newUuid);
        if (oldIndex != -1 && newIndex != -1) {
          people.removeAt(oldIndex);
        } else if (oldIndex != -1) {
          people[oldIndex].uuid = newUuid;
        }
        await _writePeopleForScope(target, people);

        final ledgers = await _readLedgersForScope(target);
        var ledgersChanged = false;
        for (final ledger in ledgers) {
          if (!ledger.personUuids.contains(oldUuid)) continue;
          ledger.personUuids = ledger.personUuids
              .map((uuid) => uuid == oldUuid ? newUuid : uuid)
              .toSet()
              .toList();
          ledgersChanged = true;
        }
        if (ledgersChanged) await _writeLedgersForScope(target, ledgers);

        final transactions = await _readTransactionsForScope(target);
        var transactionsChanged = false;
        for (final transaction in transactions) {
          if (transaction.personUuids.contains(oldUuid)) {
            transaction.personUuids = transaction.personUuids
                .map((uuid) => uuid == oldUuid ? newUuid : uuid)
                .toSet()
                .toList();
            transactionsChanged = true;
          }
          if (transaction.payerPersonUuid == oldUuid) {
            transaction.payerPersonUuid = newUuid;
            transactionsChanged = true;
          }
        }
        if (transactionsChanged) {
          await _writeTransactionsForScope(target, transactions);
        }
      }
    });
  }

  // Ledger operations
  Future<List<Ledger>> getAllLedgers({bool includeDeleted = false}) async {
    return exclusive(() async {
      await _ensureReady();
      final ledgers = await _visibleLedgers();
      final visible = includeDeleted
          ? ledgers
          : ledgers.where((ledger) => !ledger.isDeleted).toList();
      visible.sort((left, right) => right.sortOrder.compareTo(left.sortOrder));
      return visible;
    });
  }

  Future<void> saveLedger(Ledger ledger) async {
    return exclusive(() async {
      await _ensureReady();
      final target = await _ledgerTargetScope(ledger);
      final ledgers = await _readLedgersForScope(target);
      _upsertByUuid<Ledger>(
        ledgers,
        ledger,
        uuidOf: (value) => value.uuid,
        assignId: (value) => value.id = _nextId(ledgers.map((item) => item.id)),
      );
      await _writeLedgersForScope(target, ledgers);
    });
  }

  /// Append validated, re-keyed copies without touching another account or
  /// promoting the imported ledgers to cloud-managed ledgers.
  Future<void> appendLocalCopies(
    List<Ledger> ledgers,
    List<Person> people,
    List<TransactionRecord> transactions,
  ) => exclusive(() async {
    await _ensureReady();
    final books = await _readLedgersForScope(scope);
    final members = await _readPeopleForScope(scope);
    final entries = await _readTransactionsForScope(scope);
    var bookId = _nextId(books.map((row) => row.id));
    var personId = _nextId(members.map((row) => row.id));
    var entryId = _nextId(entries.map((row) => row.id));
    for (final book in ledgers) {
      if (!book.isLocalOnly) throw StateError('只能恢复为本机账本');
      books.add(
        book
          ..id = bookId++
          ..localAccountUuid = scope.accountUuid,
      );
    }
    for (final person in people) {
      members.add(
        person
          ..id = personId++
          ..localAccountUuid = scope.accountUuid,
      );
    }
    for (final entry in transactions) {
      entries.add(
        entry
          ..id = entryId++
          ..localAccountUuid = scope.accountUuid,
      );
    }
    await _writePeopleForScope(scope, members);
    await _writeLedgersForScope(scope, books);
    await _writeTransactionsForScope(scope, entries);
  });

  Future<void> claimLedger(String uuid, String accountUuid) async {
    return exclusive(() async {
      await _ensureReady();
      final guestScope = const LocalDataScope.guest();
      final accountScope = LocalDataScope.account(accountUuid);
      final guestLedgers = await _readLedgersForScope(guestScope);
      final ledger = guestLedgers
          .where((item) => item.uuid == uuid)
          .firstOrNull;
      if (ledger == null) return;

      final guestPeople = await _readPeopleForScope(guestScope);
      final guestTransactions = await _readTransactionsForScope(guestScope);
      final personUuids = <String>{
        ...ledger.personUuids,
        for (final transaction in guestTransactions)
          if (transaction.ledgerUuid == uuid) ...transaction.personUuids,
        for (final transaction in guestTransactions)
          if (transaction.ledgerUuid == uuid &&
              transaction.payerPersonUuid != null)
            transaction.payerPersonUuid!,
      };
      final accountPeople = await _readPeopleForScope(accountScope);
      final referencedByOtherGuestLedger = <String>{
        for (final item in guestLedgers)
          if (item.uuid != uuid) ...item.personUuids,
        for (final item in guestTransactions)
          if (item.ledgerUuid != uuid) ...item.personUuids,
        for (final item in guestTransactions)
          if (item.ledgerUuid != uuid && item.payerPersonUuid != null)
            item.payerPersonUuid!,
      };
      final profile = await LocalProfileStore(scope: accountScope).read();
      final claimedUuidByGuestUuid = <String, String>{};
      final people = <Person>[];
      for (final source in guestPeople) {
        if (!personUuids.contains(source.uuid)) continue;
        final needsCopyUuid =
            referencedByOtherGuestLedger.contains(source.uuid) ||
            accountPeople.any((person) => person.uuid == source.uuid);
        final person = Person.copy(source)
          ..uuid = needsCopyUuid ? 'claimed:$uuid:${source.uuid}' : source.uuid
          ..localAccountUuid = accountUuid
          ..pendingLedgerUuid = uuid;
        if (!ledger.hasSyncedRemoteCopy) {
          person
            ..syncedRemoteUuid = null
            ..version = 1;
        }
        if (person.representsLocalSelf) {
          person
            ..linkedUserUuid = accountUuid
            ..name = profile.normalizedNickname
            ..avatar = profile.personAvatar;
        }
        claimedUuidByGuestUuid[source.uuid] = person.uuid;
        people.add(person);
      }
      String claimedUuid(String original) =>
          claimedUuidByGuestUuid[original] ?? original;
      final transactions = guestTransactions
          .where((transaction) => transaction.ledgerUuid == uuid)
          .map(
            (transaction) => transaction
              ..localAccountUuid = accountUuid
              ..personUuids = transaction.personUuids.map(claimedUuid).toList()
              ..payerPersonUuid = transaction.payerPersonUuid == null
                  ? null
                  : claimedUuid(transaction.payerPersonUuid!),
          )
          .toList();
      final claimedLedger = ledger
        ..localAccountUuid = accountUuid
        ..personUuids = ledger.personUuids.map(claimedUuid).toList()
        ..claimPending = true;

      final accountLedgers = await _readLedgersForScope(accountScope);
      _upsertByUuid<Ledger>(
        accountLedgers,
        claimedLedger,
        uuidOf: (value) => value.uuid,
        assignId: (value) =>
            value.id = _nextId(accountLedgers.map((item) => item.id)),
      );
      await _writeLedgersForScope(accountScope, accountLedgers);

      for (final person in people) {
        _upsertByUuid<Person>(
          accountPeople,
          person,
          uuidOf: (value) => value.uuid,
          assignId: (value) =>
              value.id = _nextId(accountPeople.map((item) => item.id)),
        );
      }
      await _writePeopleForScope(accountScope, accountPeople);

      final accountTransactions = await _readTransactionsForScope(accountScope);
      for (final transaction in transactions) {
        _upsertByUuid<TransactionRecord>(
          accountTransactions,
          transaction,
          uuidOf: (value) => value.uuid,
          assignId: (value) =>
              value.id = _nextId(accountTransactions.map((item) => item.id)),
        );
      }
      await _writeTransactionsForScope(accountScope, accountTransactions);

      guestLedgers.removeWhere((item) => item.uuid == uuid);
      guestTransactions.removeWhere((item) => item.ledgerUuid == uuid);
      guestPeople.removeWhere(
        (person) =>
            personUuids.contains(person.uuid) &&
            !referencedByOtherGuestLedger.contains(person.uuid),
      );
      // Older claims mutated retained guest records in place. Restore their scope.
      for (final person in guestPeople) {
        if (personUuids.contains(person.uuid)) person.localAccountUuid = null;
      }
      await _writeLedgersForScope(guestScope, guestLedgers);
      await _writePeopleForScope(guestScope, guestPeople);
      await _writeTransactionsForScope(guestScope, guestTransactions);
    });
  }

  Future<void> releaseLedgerClaim(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      if (!scope.isAccount) return;
      final accountScope = scope;
      final accountLedgers = await _readLedgersForScope(accountScope);
      final ledger = accountLedgers
          .where((item) => item.uuid == uuid)
          .firstOrNull;
      if (ledger == null || !ledger.claimPending) return;
      final guestScope = const LocalDataScope.guest();
      final accountPeople = await _readPeopleForScope(accountScope);
      final accountTransactions = await _readTransactionsForScope(accountScope);
      final guestLedgers = await _readLedgersForScope(guestScope);
      final guestPeople = await _readPeopleForScope(guestScope);
      final guestTransactions = await _readTransactionsForScope(guestScope);

      ledger
        ..localAccountUuid = null
        ..claimPending = false
        ..cloudPolicy = LedgerCloudPolicy.localOnly
        ..pendingSync = false
        ..syncError = null;
      _upsertByUuid<Ledger>(
        guestLedgers,
        ledger,
        uuidOf: (value) => value.uuid,
        assignId: (value) =>
            value.id = _nextId(guestLedgers.map((item) => item.id)),
      );
      for (final transaction in accountTransactions.where(
        (item) => item.ledgerUuid == uuid,
      )) {
        transaction.localAccountUuid = null;
        _upsertByUuid<TransactionRecord>(
          guestTransactions,
          transaction,
          uuidOf: (value) => value.uuid,
          assignId: (value) =>
              value.id = _nextId(guestTransactions.map((item) => item.id)),
        );
      }
      for (final personUuid in ledger.personUuids) {
        final person = accountPeople
            .where((item) => item.uuid == personUuid)
            .firstOrNull;
        if (person == null) continue;
        person.localAccountUuid = null;
        _upsertByUuid<Person>(
          guestPeople,
          person,
          uuidOf: (value) => value.uuid,
          assignId: (value) =>
              value.id = _nextId(guestPeople.map((item) => item.id)),
        );
      }
      accountLedgers.removeWhere((item) => item.uuid == uuid);
      accountTransactions.removeWhere((item) => item.ledgerUuid == uuid);
      accountPeople.removeWhere(
        (item) => ledger.personUuids.contains(item.uuid),
      );
      await _writeLedgersForScope(accountScope, accountLedgers);
      await _writePeopleForScope(accountScope, accountPeople);
      await _writeTransactionsForScope(accountScope, accountTransactions);
      await _writeLedgersForScope(guestScope, guestLedgers);
      await _writePeopleForScope(guestScope, guestPeople);
      await _writeTransactionsForScope(guestScope, guestTransactions);
    });
  }

  Future<void> deleteLedger(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      final found = await _findLedgerWithScope(uuid);
      if (found == null) return;
      final ledgers = await _readLedgersForScope(found.key);
      final ledger = ledgers
          .where((item) => item.uuid == found.value.uuid)
          .firstOrNull;
      if (ledger == null) return;
      ledger.isDeleted = true;
      await _writeLedgersForScope(found.key, ledgers);

      final transactions = await _readTransactionsForScope(found.key);
      var changed = false;
      for (final transaction in transactions) {
        if (transaction.ledgerUuid == ledger.uuid && !transaction.isDeleted) {
          transaction.isDeleted = true;
          changed = true;
        }
      }
      if (changed) await _writeTransactionsForScope(found.key, transactions);
    });
  }

  Future<void> hideLedger(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      final found = await _findLedgerWithScope(uuid);
      if (found == null) return;
      final ledgers = await _readLedgersForScope(found.key);
      final ledger = ledgers
          .where((item) => item.uuid == uuid || item.syncedRemoteUuid == uuid)
          .firstOrNull;
      if (ledger == null) return;
      ledger.isDeleted = true;
      await _writeLedgersForScope(found.key, ledgers);
    });
  }

  Future<void> restoreLedgerAccess(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      final found = await _findLedgerWithScope(uuid);
      if (found == null) return;
      final ledgers = await _readLedgersForScope(found.key);
      final ledger = ledgers
          .where((item) => item.uuid == uuid || item.syncedRemoteUuid == uuid)
          .firstOrNull;
      if (ledger == null) return;
      ledger
        ..isDeleted = false
        ..pendingSync = false
        ..syncError = null;
      await _writeLedgersForScope(found.key, ledgers);
    });
  }

  // Transaction operations
  Future<List<TransactionRecord>> getTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) async {
    return exclusive(() async {
      await _ensureReady();
      final ledger = await _findLedgerWithScope(ledgerUuid);
      final transactions = ledger == null
          ? await _visibleTransactions()
          : await _readTransactionsForScope(ledger.key);
      final visible = transactions.where((transaction) {
        if (transaction.ledgerUuid != ledgerUuid) return false;
        return includeDeleted || !transaction.isDeleted;
      }).toList();
      visible.sort((left, right) => right.createdAt.compareTo(left.createdAt));
      return visible;
    });
  }

  Future<List<TransactionRecord>> getTransactionsForLedgers(
    List<String> ledgerUuids, {
    bool includeDeleted = false,
  }) async {
    return exclusive(() async {
      if (ledgerUuids.isEmpty) return [];
      await _ensureReady();
      final scopes = _visibleScopes();
      final ledgersByScope = <LocalDataScope, List<Ledger>>{
        for (final target in scopes) target: await _readLedgersForScope(target),
      };
      final ledgerSetByScope = <LocalDataScope, Set<String>>{};
      final unmappedLedgers = <String>{};
      for (final ledgerUuid in ledgerUuids) {
        LocalDataScope? matchedScope;
        for (final target in scopes.reversed) {
          final ledgers = ledgersByScope[target]!;
          if (ledgers.any(
            (item) =>
                item.uuid == ledgerUuid || item.syncedRemoteUuid == ledgerUuid,
          )) {
            matchedScope = target;
            break;
          }
        }
        if (matchedScope != null) {
          ledgerSetByScope.putIfAbsent(matchedScope, () => {}).add(ledgerUuid);
        } else {
          unmappedLedgers.add(ledgerUuid);
        }
      }

      final all = <TransactionRecord>[];
      for (final entry in ledgerSetByScope.entries) {
        final transactions = await _readTransactionsForScope(entry.key);
        for (final transaction in transactions) {
          if (!entry.value.contains(transaction.ledgerUuid)) continue;
          if (includeDeleted || !transaction.isDeleted) {
            all.add(transaction);
          }
        }
      }
      if (unmappedLedgers.isNotEmpty) {
        final visible = await _visibleTransactions();
        for (final transaction in visible) {
          if (!unmappedLedgers.contains(transaction.ledgerUuid)) continue;
          if (includeDeleted || !transaction.isDeleted) {
            all.add(transaction);
          }
        }
      }
      all.sort((left, right) => right.createdAt.compareTo(left.createdAt));
      return all;
    });
  }

  Future<void> saveTransaction(TransactionRecord transaction) async {
    return exclusive(() async {
      await _ensureReady();
      final target = await _transactionTargetScope(transaction);
      final transactions = await _readTransactionsForScope(target);
      _upsertByUuid<TransactionRecord>(
        transactions,
        transaction,
        uuidOf: (value) => value.uuid,
        assignId: (value) =>
            value.id = _nextId(transactions.map((item) => item.id)),
      );
      await _writeTransactionsForScope(target, transactions);
    });
  }

  Future<void> deleteTransaction(String uuid) async {
    return exclusive(() async {
      await _ensureReady();
      final found = await _findTransactionWithScope(uuid);
      if (found == null) return;
      final transactions = await _readTransactionsForScope(found.key);
      final transaction = transactions
          .where((item) => item.uuid == uuid)
          .firstOrNull;
      if (transaction == null) return;
      transaction.isDeleted = true;
      await _writeTransactionsForScope(found.key, transactions);
    });
  }

  /// True while a local decision is awaiting conflict resolution. Pending is
  /// deliberately false for these entities, so refreshing must consult the store.
  Future<bool> hasUnresolvedConflict(String entityType, String uuid) async {
    final keys = {
      'local_store.conflicts.v1',
      if (scope.isAccount) 'local_store.${scope.storageKey}.conflicts.v2',
    };
    for (final key in keys) {
      for (final record in await _readJsonList(key)) {
        if (scope.isAccount && record['accountUuid'] != scope.accountUuid) {
          continue;
        }
        if (record['entityType'] == entityType &&
            (record['localUuid'] == uuid || record['remoteUuid'] == uuid)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<void> mergeRemotePerson(Person remote) => exclusive(() async {
    final people = await getAllPeople(includeDeleted: true);
    final aliases = people
        .where(
          (p) =>
              p.localAccountUuid == remote.localAccountUuid &&
              (p.uuid == remote.uuid || p.remoteSyncUuid == remote.uuid),
        )
        .toList();
    if (aliases.any((p) => p.pendingSync || p.version > remote.version) ||
        await hasUnresolvedConflict('person', remote.uuid)) {
      return;
    }
    for (final local in aliases) {
      await savePerson(
        Person.copy(local)
          ..name = remote.name
          ..avatar = remote.avatar
          ..linkedUserUuid = remote.linkedUserUuid
          ..version = remote.version
          ..isDeleted = remote.isDeleted,
      );
    }
    if (!aliases.any((p) => p.uuid == remote.uuid)) await savePerson(remote);
  });

  Future<void> reconcileRemoteTransactions(
    String ledgerUuid,
    Set<String> remoteUuids,
    Set<String> unchangedBeforeFetchUuids,
  ) => exclusive(() async {
    final found = await _findLedgerWithScope(ledgerUuid);
    final target = found?.key ?? scope;
    final records = await _readTransactionsForScope(target);
    final removeUuids = <String>{};
    for (final record in records) {
      if (record.ledgerUuid != ledgerUuid ||
          record.pendingSync ||
          !unchangedBeforeFetchUuids.contains(record.uuid) ||
          !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(record.uuid) ||
          record.uuid == record.clientOperationId ||
          remoteUuids.contains(record.uuid) ||
          await hasUnresolvedConflict('transaction', record.uuid)) {
        continue;
      }
      removeUuids.add(record.uuid);
    }
    records.removeWhere((record) => removeUuids.contains(record.uuid));
    await _writeTransactionsForScope(target, records);
  });

  List<LocalDataScope> _visibleScopes() {
    if (scope.isGuest) return [const LocalDataScope.guest()];
    return [const LocalDataScope.guest(), scope];
  }

  Future<List<Ledger>> _visibleLedgers() async {
    final ledgers = <Ledger>[];
    for (final target in _visibleScopes()) {
      ledgers.addAll(await _readLedgersForScope(target));
    }
    final byScopeAndUuid = <String, Ledger>{};
    for (final ledger in ledgers) {
      byScopeAndUuid['${ledger.localAccountUuid ?? 'guest'}:${ledger.uuid}'] =
          ledger;
    }
    return byScopeAndUuid.values.toList();
  }

  Future<List<Person>> _visiblePeople() async {
    final people = <Person>[];
    for (final target in _visibleScopes()) {
      people.addAll(await _readPeopleForScope(target));
    }
    final byUuid = <String, Person>{};
    for (final person in people) {
      byUuid[person.uuid] = person;
    }
    return byUuid.values.toList();
  }

  Future<List<TransactionRecord>> _visibleTransactions() async {
    final transactions = <TransactionRecord>[];
    for (final target in _visibleScopes()) {
      transactions.addAll(await _readTransactionsForScope(target));
    }
    final byScopeAndUuid = <String, TransactionRecord>{};
    for (final transaction in transactions) {
      byScopeAndUuid['${transaction.localAccountUuid ?? 'guest'}:${transaction.uuid}'] =
          transaction;
    }
    return byScopeAndUuid.values.toList();
  }

  Future<LocalDataScope> _ledgerTargetScope(Ledger ledger) async {
    final owner = ledger.localAccountUuid;
    if (owner != null && owner.isNotEmpty) return LocalDataScope.account(owner);
    if (scope.isAccount) {
      final existing = await _readLedgersForScope(scope);
      if (existing.any((item) => item.uuid == ledger.uuid)) return scope;
    }
    return const LocalDataScope.guest();
  }

  Future<LocalDataScope> _personTargetScope(Person person) async {
    final owner = person.localAccountUuid;
    if (owner != null && owner.isNotEmpty) return LocalDataScope.account(owner);
    final ledgerUuid = person.pendingLedgerUuid;
    if (ledgerUuid != null) {
      final ledger = await _findLedgerWithScope(ledgerUuid);
      if (ledger != null) return ledger.key;
    }
    if (scope.isAccount) {
      final accountPeople = await _readPeopleForScope(scope);
      if (accountPeople.any((item) => item.uuid == person.uuid)) return scope;
    }
    return const LocalDataScope.guest();
  }

  Future<LocalDataScope> _transactionTargetScope(
    TransactionRecord transaction,
  ) async {
    final owner = transaction.localAccountUuid;
    if (owner != null && owner.isNotEmpty) return LocalDataScope.account(owner);
    final ledger = await _findLedgerWithScope(transaction.ledgerUuid);
    if (ledger != null) return ledger.key;
    return const LocalDataScope.guest();
  }

  Future<_Scoped<Ledger>?> _findLedgerWithScope(String uuid) async {
    for (final target in _visibleScopes().reversed) {
      final ledgers = await _readLedgersForScope(target);
      final ledger = ledgers
          .where((item) => item.uuid == uuid || item.syncedRemoteUuid == uuid)
          .firstOrNull;
      if (ledger != null) return _Scoped(target, ledger);
    }
    return null;
  }

  Future<_Scoped<Person>?> _findPersonWithScope(String uuid) async {
    for (final target in _visibleScopes().reversed) {
      final people = await _readPeopleForScope(target);
      final person = people.where((item) => item.uuid == uuid).firstOrNull;
      if (person != null) return _Scoped(target, person);
    }
    return null;
  }

  Future<_Scoped<TransactionRecord>?> _findTransactionWithScope(
    String uuid,
  ) async {
    for (final target in _visibleScopes().reversed) {
      final transactions = await _readTransactionsForScope(target);
      final transaction = transactions
          .where((item) => item.uuid == uuid)
          .firstOrNull;
      if (transaction != null) return _Scoped(target, transaction);
    }
    return null;
  }

  Future<List<Person>> _readPeople() => _readPeopleForScope(scope);

  Future<List<Person>> _readPeopleForScope(LocalDataScope target) async {
    return (await _readJsonList(
      _peopleKeyFor(target),
    )).map(_personFromJson).toList();
  }

  Future<List<Ledger>> _readLedgersForScope(LocalDataScope target) async {
    return (await _readJsonList(
      _ledgersKeyFor(target),
    )).map(_ledgerFromJson).toList();
  }

  Future<List<TransactionRecord>> _readTransactionsForScope(
    LocalDataScope target,
  ) async {
    return (await _readJsonList(
      _transactionsKeyFor(target),
    )).map(_transactionFromJson).toList();
  }

  Future<void> _writePeople(List<Person> people) =>
      _writePeopleForScope(scope, people);

  Future<void> _writePeopleForScope(
    LocalDataScope target,
    List<Person> people,
  ) {
    return _writeJsonList(
      _peopleKeyFor(target),
      people.map(_personToJson).toList(),
    );
  }

  Future<void> _writeLedgersForScope(
    LocalDataScope target,
    List<Ledger> ledgers,
  ) {
    return _writeJsonList(
      _ledgersKeyFor(target),
      ledgers.map(_ledgerToJson).toList(),
    );
  }

  Future<void> _writeTransactionsForScope(
    LocalDataScope target,
    List<TransactionRecord> transactions,
  ) {
    return _writeJsonList(
      _transactionsKeyFor(target),
      transactions.map(_transactionToJson).toList(),
    );
  }

  String _peopleKeyFor(LocalDataScope target) =>
      'local_store.${target.storageKey}.people.v2';

  String _ledgersKeyFor(LocalDataScope target) =>
      'local_store.${target.storageKey}.ledgers.v2';

  String _transactionsKeyFor(LocalDataScope target) =>
      'local_store.${target.storageKey}.transactions.v2';

  Future<List<Map<String, dynamic>>> _readJsonList(String key) async {
    final store = _activeStore;
    if (store != null && LedgerStore.supports(key)) {
      return store.read(key, () => _readLegacyList(key));
    }
    return _readLegacyList(key);
  }

  Future<List<Map<String, dynamic>>> _readLegacyList(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) {
      _jsonCache.remove(key);
      return [];
    }
    final cached = _jsonCache[key];
    if (cached != null && identical(cached.raw, raw)) {
      return List<Map<String, dynamic>>.of(cached.rows);
    }
    try {
      final rows = _decodeJsonList(raw, key);
      _jsonCache[key] = _CachedJsonList(raw, List.unmodifiable(rows));
      return List<Map<String, dynamic>>.of(rows);
    } on FormatException catch (error) {
      final backup = prefs.getString('$key.backup');
      if (backup != null && backup.isNotEmpty) {
        try {
          final recovered = _decodeJsonList(backup, '$key.backup');
          debugPrint('本地数据 $key 损坏，已回退到上一次备份：${error.message}');
          return recovered;
        } on FormatException {
          // Fall through: both primary and backup are unreadable.
        }
      }
      debugPrint('本地数据 $key 损坏且备份不可用：${error.message}');
      throw LocalStorageCorruptionException(key, error.message);
    }
  }

  List<Map<String, dynamic>> _decodeJsonList(String raw, String key) {
    final decoded = jsonDecode(raw);
    if (decoded is! List<dynamic>) {
      throw const FormatException('顶层不是数组');
    }
    final rows = <Map<String, dynamic>>[];
    for (final value in decoded) {
      if (value is! Map<dynamic, dynamic>) {
        throw const FormatException('列表项不是对象');
      }
      rows.add(value.cast<String, dynamic>());
    }
    return rows;
  }

  Future<void> _writeJsonList(String key, List<Map<String, dynamic>> values) {
    final store = _activeStore;
    if (store != null && LedgerStore.supports(key)) {
      return exclusive(() => store.replace(key, values));
    }
    // Serialize every list write, including the backup step, so two saves
    // cannot interleave and leave a half-updated snapshot.
    return exclusive(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!await CacheSession.isCurrent()) {
        throw StateError('账户已切换，已取消本地写入：$key');
      }
      final previous = prefs.getString(key);
      if (previous != null && previous.isNotEmpty) {
        final cached = _jsonCache[key];
        final alreadyValidated =
            cached != null && identical(cached.raw, previous);
        if (alreadyValidated) {
          await prefs.setString('$key.backup', previous);
        } else {
          try {
            // Only replace the backup with a known-good snapshot. A corrupted
            // primary must not destroy the last recoverable copy.
            _decodeJsonList(previous, key);
            await prefs.setString('$key.backup', previous);
          } on FormatException {
            // Keep the previous backup untouched.
          }
        }
      }
      final encoded = jsonEncode(values);
      final saved = await prefs.setString(key, encoded);
      if (!saved) {
        throw StateError('本地数据写入失败：$key');
      }
      _jsonCache[key] = _CachedJsonList(
        encoded,
        List<Map<String, dynamic>>.unmodifiable(values),
      );
    });
  }

  void _upsertByUuid<T>(
    List<T> items,
    T item, {
    required String Function(T value) uuidOf,
    required void Function(T value) assignId,
  }) {
    final index = items.indexWhere((value) => uuidOf(value) == uuidOf(item));
    if (index == -1) {
      assignId(item);
      items.add(item);
      return;
    }
    items[index] = item;
  }

  int _nextId(Iterable<int> ids) {
    return ids.fold<int>(0, (max, id) => id > max ? id : max) + 1;
  }

  static Person _personFromJson(Map<String, dynamic> json) {
    return Person()
      ..id = (json['id'] as num?)?.toInt() ?? 0
      ..version = (json['version'] as num?)?.toInt() ?? 1
      ..uuid = json['uuid']?.toString() ?? ''
      ..name = json['name']?.toString() ?? ''
      ..avatar = json['avatar']?.toString() ?? '🧑'
      ..isLocalSelf = json['isLocalSelf'] == true
      ..linkedUserUuid = json['linkedUserUuid']?.toString()
      ..syncedRemoteUuid = json['syncedRemoteUuid']?.toString()
      ..localAccountUuid = json['localAccountUuid']?.toString()
      ..isDeleted = json['isDeleted'] == true
      ..pendingSync = json['pendingSync'] == true
      ..syncError = json['syncError']?.toString()
      ..pendingLedgerUuid = json['pendingLedgerUuid']?.toString();
  }

  static Map<String, dynamic> _personToJson(Person person) {
    return {
      'id': person.id,
      'version': person.version,
      'uuid': person.uuid,
      'name': person.name,
      'avatar': person.avatar,
      'isLocalSelf': person.representsLocalSelf,
      'linkedUserUuid': person.linkedUserUuid,
      'syncedRemoteUuid': person.syncedRemoteUuid,
      'localAccountUuid': person.localAccountUuid,
      'isDeleted': person.isDeleted,
      'pendingSync': person.pendingSync,
      'syncError': person.syncError,
      'pendingLedgerUuid': person.pendingLedgerUuid,
    };
  }

  static Ledger _ledgerFromJson(Map<String, dynamic> json) {
    return Ledger()
      ..id = (json['id'] as num?)?.toInt() ?? 0
      ..version = (json['version'] as num?)?.toInt() ?? 1
      ..uuid = json['uuid']?.toString() ?? ''
      ..name = json['name']?.toString() ?? ''
      ..baseCurrencyCode = json['baseCurrencyCode']?.toString() ?? 'CNY'
      ..exchangeRateToCNY =
          (json['exchangeRateToCNY'] as num?)?.toDouble() ?? 1.0
      ..currencyRatesToCny = Ledger.decodeCurrencyRates(
        json['currencyRatesToCny'],
      )
      ..customCategories = Ledger.decodeCustomCategories(
        json['customCategories'],
      )
      ..personUuids = (json['personUuids'] as List<dynamic>? ?? [])
          .map((value) => value.toString())
          .toList()
      ..sortOrder = (json['sortOrder'] as num?)?.toInt() ?? 0
      ..isDeleted = json['isDeleted'] == true
      ..role = json['role']?.toString()
      ..memberCount = (json['memberCount'] as num?)?.toInt() ?? 1
      ..members = (json['members'] as List<dynamic>? ?? [])
          .whereType<Map<dynamic, dynamic>>()
          .map((value) => _ledgerMemberFromJson(value.cast<String, dynamic>()))
          .toList()
      ..syncedRemoteUuid = json['syncedRemoteUuid']?.toString()
      ..localAccountUuid = json['localAccountUuid']?.toString()
      ..cacheOwnerUserUuid = json['cacheOwnerUserUuid']?.toString()
      ..cloudPolicy = _ledgerCloudPolicyFromJson(json['cloudPolicy'])
      ..pendingSync = json['pendingSync'] == true
      ..claimPending = json['claimPending'] == true
      ..syncError = json['syncError']?.toString();
  }

  static Map<String, dynamic> _ledgerToJson(Ledger ledger) {
    return {
      'id': ledger.id,
      'version': ledger.version,
      'uuid': ledger.uuid,
      'name': ledger.name,
      'baseCurrencyCode': ledger.baseCurrencyCode,
      'exchangeRateToCNY': ledger.exchangeRateToCNY,
      'currencyRatesToCny': ledger.effectiveCurrencyRatesToCny,
      'customCategories': ledger.customCategories,
      'personUuids': ledger.personUuids,
      'sortOrder': ledger.sortOrder,
      'isDeleted': ledger.isDeleted,
      'role': ledger.role,
      'memberCount': ledger.memberCount,
      'members': ledger.members.map(_ledgerMemberToJson).toList(),
      'syncedRemoteUuid': ledger.syncedRemoteUuid,
      'localAccountUuid': ledger.localAccountUuid,
      'cacheOwnerUserUuid': ledger.cacheOwnerUserUuid,
      'cloudPolicy': ledger.cloudPolicy.name,
      'pendingSync': ledger.pendingSync,
      'claimPending': ledger.claimPending,
      'syncError': ledger.syncError,
    };
  }

  static LedgerCloudPolicy _ledgerCloudPolicyFromJson(Object? value) {
    return LedgerCloudPolicy.values.where((policy) {
          return policy.name == value?.toString();
        }).firstOrNull ??
        LedgerCloudPolicy.localOnly;
  }

  static LedgerMemberSummary _ledgerMemberFromJson(Map<String, dynamic> json) {
    return LedgerMemberSummary(
      uuid: json['uuid']?.toString() ?? '',
      userUuid: json['userUuid']?.toString(),
      nickname: json['nickname']?.toString(),
      avatar: json['avatar']?.toString(),
      role: json['role']?.toString(),
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  static Map<String, dynamic> _ledgerMemberToJson(LedgerMemberSummary member) {
    return {
      'uuid': member.uuid,
      'userUuid': member.userUuid,
      'nickname': member.nickname,
      'avatar': member.avatar,
      'role': member.role,
      'version': member.version,
    };
  }

  static TransactionRecord _transactionFromJson(Map<String, dynamic> json) {
    return TransactionRecord()
      ..id = (json['id'] as num?)?.toInt() ?? 0
      ..uuid = json['uuid']?.toString() ?? ''
      ..ledgerUuid = json['ledgerUuid']?.toString() ?? ''
      ..type = (json['type'] as num?)?.toInt() ?? 0
      ..splitMode = json['splitMode']?.toString() ?? 'EQUAL'
      ..accountingMode = TransactionRecord.normalizeAccountingMode(
        json['accountingMode'],
      )
      ..personShareAmounts = _doubleMap(json['personShareAmounts'])
      ..personShareRatios = _doubleMap(json['personShareRatios'])
      ..payerPersonUuid = json['payerPersonUuid']?.toString()
      ..clientOperationId = json['clientOperationId']?.toString()
      ..version = (json['version'] as num?)?.toInt() ?? 1
      ..amount = (json['amount'] as num?)?.toDouble() ?? 0
      ..currencyCode = json['currencyCode']?.toString() ?? 'CNY'
      ..category = json['category']?.toString() ?? ''
      ..personUuids = (json['personUuids'] as List<dynamic>? ?? [])
          .map((value) => value.toString())
          .toList()
      ..note = json['note']?.toString() ?? ''
      ..createdByUserUuid = json['createdByUserUuid']?.toString()
      ..createdByNickname = json['createdByNickname']?.toString()
      ..createdByAvatar = json['createdByAvatar']?.toString()
      ..localAccountUuid = json['localAccountUuid']?.toString()
      ..datePrecision = TransactionDatePrecision.normalize(
        json['datePrecision'],
      )
      ..createdAt =
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now()
      ..pendingSync = json['pendingSync'] == true
      ..syncError = json['syncError']?.toString()
      ..isDeleted = json['isDeleted'] == true;
  }

  static Map<String, double>? _doubleMap(dynamic raw) {
    if (raw is! Map) return null;
    final result = <String, double>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is num) result[entry.key.toString()] = value.toDouble();
    }
    return result.isEmpty ? null : result;
  }

  static Map<String, dynamic> _transactionToJson(
    TransactionRecord transaction,
  ) {
    return {
      'id': transaction.id,
      'uuid': transaction.uuid,
      'ledgerUuid': transaction.ledgerUuid,
      'type': transaction.type,
      'splitMode': transaction.splitMode,
      'accountingMode': transaction.accountingMode,
      'personShareAmounts': transaction.personShareAmounts,
      'personShareRatios': transaction.personShareRatios,
      'payerPersonUuid': transaction.payerPersonUuid,
      'clientOperationId': transaction.clientOperationId,
      'version': transaction.version,
      'amount': transaction.amount,
      'currencyCode': transaction.currencyCode,
      'category': transaction.category,
      'personUuids': transaction.personUuids,
      'note': transaction.note,
      'createdByUserUuid': transaction.createdByUserUuid,
      'createdByNickname': transaction.createdByNickname,
      'createdByAvatar': transaction.createdByAvatar,
      'localAccountUuid': transaction.localAccountUuid,
      'datePrecision': transaction.datePrecision,
      'createdAt': transaction.createdAt.toIso8601String(),
      'pendingSync': transaction.pendingSync,
      'syncError': transaction.syncError,
      'isDeleted': transaction.isDeleted,
    };
  }
}

class _CachedJsonList {
  const _CachedJsonList(this.raw, this.rows);

  final String raw;
  final List<Map<String, dynamic>> rows;
}

class _Scoped<T> {
  const _Scoped(this.key, this.value);

  final LocalDataScope key;
  final T value;
}

final dbService = DatabaseService();
