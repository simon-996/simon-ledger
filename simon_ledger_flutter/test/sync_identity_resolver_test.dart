import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/services/sync_identity_resolver.dart';

void main() {
  group('SyncIdentityResolver', () {
    late DatabaseService database;
    late SyncIdentityResolver resolver;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      database = DatabaseService();
      resolver = SyncIdentityResolver(database);
    });

    test('records and resolves ledger remote uuid', () async {
      await database.saveLedger(
        Ledger()
          ..uuid = 'local-ledger'
          ..name = '旅行'
          ..baseCurrencyCode = 'CNY',
      );

      await resolver.recordLedgerMapping(
        localUuid: 'local-ledger',
        remoteUuid: 'remote-ledger',
      );

      expect(await resolver.resolveLedgerUuid('local-ledger'), 'remote-ledger');
      expect(
        await resolver.resolveLedgerUuid('remote-ledger'),
        'remote-ledger',
      );
    });

    test('persists and resolves person remote uuid', () async {
      // Remote mappings are account-owned after a guest ledger is claimed.
      const accountScope = LocalDataScope.account('account-a');
      database = DatabaseService(scope: accountScope);
      resolver = SyncIdentityResolver(database);
      await database.savePerson(
        Person()
          ..uuid = 'local-person'
          ..localAccountUuid = 'account-a'
          ..name = '本人',
      );

      await resolver.recordPersonMapping(
        localUuid: 'local-person',
        remoteUuid: 'remote-person',
      );

      final reloadedResolver = SyncIdentityResolver(
        DatabaseService(scope: accountScope),
      );
      expect(
        await reloadedResolver.resolvePersonUuid('local-person'),
        'remote-person',
      );
      expect(
        await reloadedResolver.resolvePersonUuids([
          'local-person',
          'unknown-person',
        ]),
        ['remote-person', 'unknown-person'],
      );
    });
    test(
      'unowned orphan cloud mappings are recoverable outside guest visibility',
      () async {
        await database.savePerson(
          Person()
            ..uuid = 'orphan'
            ..name = 'Private person',
        );
        await resolver.recordPersonMapping(
          localUuid: 'orphan',
          remoteUuid: 'remote-person',
        );

        final reloaded = DatabaseService();
        expect(await reloaded.getAllPeople(), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        final quarantine = prefs.getString(
          'local_store.guest.cloud_quarantine.v1',
        );
        expect(quarantine, contains('orphan'));
        expect(quarantine, contains('remote-person'));
      },
    );
  });
}
