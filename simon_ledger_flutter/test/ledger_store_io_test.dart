import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/ledger_store.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';

void main() {
  test(
    'a cold start reads committed rows even if preferences carry old data',
    () async {
      SharedPreferences.setMockInitialValues({
        'local_store.scope_migration.v2': true,
        'local_store.guest.ledgers.v2':
            '[{"uuid":"local","name":"old","baseCurrencyCode":"CNY"}]',
      });
      final dir = await Directory.systemTemp.createTemp('ledger-store-');
      final path = '${dir.path}/test.db';
      addTearDown(() => dir.delete(recursive: true));
      final first = await databaseFactoryIo.openDatabase(path);
      try {
        final db = DatabaseService(store: LedgerStore(first));
        await db.init();
        expect((await db.getAllLedgers()).single.name, 'old');
        await db.saveLedger(
          Ledger()
            ..uuid = 'local'
            ..name = 'new'
            ..baseCurrencyCode = 'CNY',
        );
      } finally {
        await first.close();
      }
      final reopened = await databaseFactoryIo.openDatabase(path);
      addTearDown(reopened.close);
      final db = DatabaseService(store: LedgerStore(reopened));
      await db.init();
      expect((await db.getAllLedgers()).single.name, 'new');
    },
  );
}
