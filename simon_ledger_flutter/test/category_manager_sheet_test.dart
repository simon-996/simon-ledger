import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/category_manager_sheet.dart';

void main() {
  testWidgets('add, rename and reorder save immediately, no done button', (
    tester,
  ) async {
    final saved = <List<String>>[];
    late Future<void> sheet;
    await tester.pumpWidget(
      _Launcher(
        onTap: (context) {
          sheet = showTransactionCategoryManagerSheet(
            context: context,
            customCategories: const ['门票', '伴手礼'],
            isIncome: false,
            ledgerName: '东京旅行',
            onChanged: (categories) async => saved.add(categories),
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('支出自定义分类'), findsOneWidget);
    expect(find.textContaining('东京旅行'), findsOneWidget);
    expect(find.byKey(const ValueKey('category-manager-done')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '温泉',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();

    expect(saved, [
      ['门票', '伴手礼', '温泉'],
    ]);
    expect(find.text('温泉'), findsOneWidget);
    // The sheet stays open: each edit is already written back.
    expect(find.text('支出自定义分类'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('category-manager-menu-门票')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '景区门票',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();

    expect(saved.last, ['景区门票', '伴手礼', '温泉']);
    expect(find.text('景区门票'), findsOneWidget);

    final list = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey('category-manager-list')),
    );
    list.onReorderItem!(2, 0);
    await tester.pumpAndSettle();

    expect(saved.last, ['温泉', '景区门票', '伴手礼']);
    expect(
      tester.getTopLeft(find.text('温泉')).dy,
      lessThan(tester.getTopLeft(find.text('景区门票')).dy),
    );

    Navigator.of(tester.element(find.text('支出自定义分类'))).pop();
    await tester.pumpAndSettle();
    await sheet;
    expect(find.text('支出自定义分类'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete keeps a single confirmation and saves immediately', (
    tester,
  ) async {
    final saved = <List<String>>[];
    await tester.pumpWidget(
      _Launcher(
        onTap: (context) {
          showTransactionCategoryManagerSheet(
            context: context,
            customCategories: const ['门票', '伴手礼'],
            isIncome: false,
            onChanged: (categories) async => saved.add(categories),
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-manager-menu-伴手礼')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('删除分类？'), findsOneWidget);
    expect(saved, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey('category-manager-delete-confirm')),
    );
    await tester.pumpAndSettle();

    expect(find.text('删除分类？'), findsNothing);
    expect(saved, [
      ['门票'],
    ]);
    expect(find.text('伴手礼'), findsNothing);
    expect(find.byKey(const ValueKey('category-manager-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save restores the previous list and says so', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _Launcher(
        onTap: (context) {
          showTransactionCategoryManagerSheet(
            context: context,
            customCategories: const ['门票'],
            isIncome: true,
            onChanged: (_) async {
              attempts += 1;
              throw Exception('SocketException: offline');
            },
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '奖金',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();

    expect(attempts, 1);
    expect(find.text('奖金'), findsNothing);
    expect(find.text('门票'), findsOneWidget);
    expect(find.text('分类没能保存，已恢复之前的设置。'), findsOneWidget);
    expect(find.text('收入自定义分类'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('a pending save blocks the next edit until it settles', (
    tester,
  ) async {
    final release = Completer<void>();
    final saved = <List<String>>[];
    await tester.pumpWidget(
      _Launcher(
        onTap: (context) {
          showTransactionCategoryManagerSheet(
            context: context,
            customCategories: const ['门票'],
            isIncome: false,
            onChanged: (categories) {
              saved.add(categories);
              return release.future;
            },
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '温泉',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pump();

    expect(saved, [
      ['门票', '温泉'],
    ]);
    expect(
      find.byKey(const ValueKey('category-manager-item-温泉')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<AppButton>(find.byKey(const ValueKey('category-manager-add')))
          .onPressed,
      isNull,
    );

    // The first dialog finishes closing while the write is still in flight; a
    // second add must not open a new one.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('category-manager-name-input')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('category-manager-name-input')), findsNothing);

    release.complete();
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<AppButton>(find.byKey(const ValueKey('category-manager-add')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '滑雪',
    );
    await tester.tap(find.byKey(const ValueKey('category-manager-name-confirm')));
    await tester.pumpAndSettle();

    expect(saved.last, ['门票', '温泉', '滑雪']);
    expect(tester.takeException(), isNull);
  });
}

class _Launcher extends StatelessWidget {
  const _Launcher({required this.onTap});

  final void Function(BuildContext context) onTap;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => onTap(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}
