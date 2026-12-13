import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/widgets/ledger_backup_card.dart';

void main() {
  testWidgets(
    'backup entry opens a narrow, scrollable page with plaintext warning',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(320, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: LedgerBackupCard())),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('account-ledger-backup-entry')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('明文 JSON'), findsOneWidget);
      expect(find.text('导出 .json'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('选择 JSON 文件'), 180);
      expect(find.textContaining('不覆盖现有账本'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
