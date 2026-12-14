import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';

void main() {
  testWidgets(
    'deleting the last custom category persists before dismissal and survives a quick add',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'book'
        ..name = '出行'
        ..baseCurrencyCode = 'CNY';
      await db.saveLedger(ledger);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> add(String name) async {
        await tap(key('category-option-add'));
        await tester.enterText(key('category-create-input'), name);
        await tester.pumpAndSettle();
        await tap(key('category-create-submit'));
      }

      Future<List<String>> saved() async =>
          (await db.getAllLedgers()).single.customCategoriesFor(0);
      await add('门票');
      expect(await saved(), ['门票']);
      await tap(find.byTooltip('管理自定义分类'));
      await tap(key('category-manager-menu-门票'));
      await tap(key('category-manager-delete-门票'));
      await tap(key('category-manager-delete-confirm'));
      expect(key('category-manager-empty'), findsOneWidget);
      expect(await saved(), isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(key('category-option-门票'), findsNothing);
      await add('纪念品');
      expect(await saved(), ['纪念品']);
      expect(key('category-option-门票'), findsNothing);
    },
  );
}
