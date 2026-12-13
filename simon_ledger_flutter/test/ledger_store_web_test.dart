@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast_web/sembast_web.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/ledger_store.dart';
import 'package:simon_ledger_flutter/core/services/ledger_backup.dart';

void main() {
  test('IndexedDB migrates old books and persists restored copies', () async {
    SharedPreferences.setMockInitialValues({
      'local_store.scope_migration.v2': true,
      'local_store.guest.ledgers.v2':
          '[{"uuid":"local","name":"旅行","baseCurrencyCode":"CNY"}]',
    });
    final name = 'ledger-test-${DateTime.now().microsecondsSinceEpoch}';
    addTearDown(() => databaseFactoryWeb.deleteDatabase(name));
    final first = await databaseFactoryWeb.openDatabase(name);
    try {
      await DatabaseService.enableStorage(LedgerStore(first));
      final db = DatabaseService();
      await db.init();
      final backup = LedgerBackup(db);
      await backup.restore(backup.preview(await backup.exportBytes()));
    } finally {
      await first.close();
    }
    final reopened = await databaseFactoryWeb.openDatabase(name);
    addTearDown(reopened.close);
    await DatabaseService.enableStorage(LedgerStore(reopened));
    final db = DatabaseService();
    await db.init();
    expect(
      (await db.getAllLedgers()).map((b) => b.name),
      unorderedEquals(['旅行', '旅行（恢复）']),
    );
  });
}
