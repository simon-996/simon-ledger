import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/category_manager_sheet.dart';

void main() {
  testWidgets('category manager adds, renames, deletes and returns order', (
    tester,
  ) async {
    late Future<List<String>?> result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () {
                result = showTransactionCategoryManagerSheet(
                  context: context,
                  customCategories: const ['门票', '伴手礼'],
                  isIncome: false,
                  ledgerName: '东京旅行',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('支出自定义分类'), findsOneWidget);
    expect(find.textContaining('东京旅行'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '温泉',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('温泉'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('category-manager-menu-门票')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '景区门票',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('景区门票'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('category-manager-menu-伴手礼')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('category-manager-delete-confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.text('伴手礼'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('category-manager-done')));
    await tester.pumpAndSettle();
    expect(await result, ['景区门票', '温泉']);
  });
}
