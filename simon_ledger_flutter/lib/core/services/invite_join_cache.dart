import '../database/database_service.dart';
import '../models/invite_join_result.dart';
import '../models/ledger.dart';
import '../models/person.dart';
import '../network/cache_session.dart';

class InviteJoinCache {
  const InviteJoinCache(this._database);

  final DatabaseService _database;

  Future<void> apply(InviteJoinResult result, {String? accountUuid}) async {
    return CacheSession.run(
      () => _database.exclusive(() async {
        if (!result.isComplete) {
          await _database.restoreLedgerAccess(result.invite.ledgerUuid);
          return;
        }
        accountUuid ??= _database.scope.accountUuid;
        if (accountUuid == null || accountUuid!.isEmpty) {
          throw StateError('加入账本需要登录账号');
        }
        if (!result.isValid) {
          throw StateError('加入响应身份校验失败，请重试');
        }

        if (result.member!.userUuid != accountUuid ||
            result.person!.linkedUserUuid != accountUuid ||
            (_database.scope.isAccount &&
                _database.scope.accountUuid != accountUuid)) {
          throw StateError('加入响应与当前账号不匹配');
        }
        final remoteLedger = result.ledger!;
        final remotePerson = result.person!;
        final ledgers = await _database.getAllLedgers(includeDeleted: true);
        var ledger = ledgers.where((item) {
          return item.uuid == remoteLedger.uuid ||
              item.syncedRemoteUuid == remoteLedger.uuid;
        }).firstOrNull;
        ledger ??= Ledger()..uuid = remoteLedger.uuid;
        final ledgerHasPendingChanges =
            ledger.pendingSync ||
            await _database.hasUnresolvedConflict('ledger', ledger.uuid);

        if (!ledgerHasPendingChanges) {
          ledger
            ..name = remoteLedger.name
            ..baseCurrencyCode = remoteLedger.baseCurrencyCode
            ..exchangeRateToCNY = remoteLedger.exchangeRateToCny
            ..currencyRatesToCny = Map.of(remoteLedger.currencyRatesToCny)
            ..customCategories = Ledger.decodeCustomCategories(
              remoteLedger.customCategories,
            )
            ..version = remoteLedger.version;
        }
        ledger
          ..syncedRemoteUuid = remoteLedger.uuid
          ..localAccountUuid = accountUuid
          ..cacheOwnerUserUuid = accountUuid
          ..cloudPolicy = LedgerCloudPolicy.cloudManaged
          ..role = remoteLedger.role
          ..memberCount = remoteLedger.memberCount
          ..members = remoteLedger.members
          ..isDeleted = false;
        if (!ledgerHasPendingChanges) {
          ledger
            ..pendingSync = false
            ..syncError = null;
        }

        final people = await _database.getAllPeople(includeDeleted: true);
        var person = people.where((item) {
          final isRemoteMatch =
              item.uuid == remotePerson.uuid ||
              item.syncedRemoteUuid == remotePerson.uuid;
          final isLinkedLedgerMatch =
              ledger!.personUuids.contains(item.uuid) &&
              item.linkedUserUuid == remotePerson.linkedUserUuid;
          return isRemoteMatch || isLinkedLedgerMatch;
        }).firstOrNull;
        person ??= Person()..uuid = remotePerson.uuid;
        final personHasPendingChanges =
            person.pendingSync ||
            await _database.hasUnresolvedConflict('person', person.uuid);
        final localPersonUuid = person.uuid;
        if (!personHasPendingChanges) {
          person
            ..name = remotePerson.name
            ..avatar = remotePerson.avatar ?? '🧑'
            ..version = remotePerson.version;
        }
        person
          ..localAccountUuid = accountUuid
          ..linkedUserUuid = remotePerson.linkedUserUuid
          ..syncedRemoteUuid = remotePerson.uuid
          ..isDeleted = false;
        if (!personHasPendingChanges) {
          person
            ..pendingSync = false
            ..syncError = null;
        }

        await _database.savePerson(person);
        ledger.personUuids = {
          ...ledger.personUuids.where(
            (uuid) => uuid != remotePerson.uuid && uuid != localPersonUuid,
          ),
          localPersonUuid,
        }.toList();
        await _database.saveLedger(ledger);
      }),
    );
  }
}
