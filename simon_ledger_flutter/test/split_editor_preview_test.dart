import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_split_editor.dart';

const _people = [
  AppPersonChoiceItem(id: 'a', name: '甲', avatar: '🙂'),
  AppPersonChoiceItem(id: 'b', name: '乙', avatar: '😎'),
];

Future<void> _mountEditor(
  WidgetTester tester, {
  required String splitMode,
  required Map<String, String> ratios,
  required double? totalAmount,
  required String currencyCode,
  String? errorText,
  double width = 390,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TransactionSplitEditor(
              splitMode: splitMode,
              people: _people,
              amounts: const {},
              ratios: ratios,
              totalAmount: totalAmount,
              currencyCode: currencyCode,
              onModeChanged: (_) {},
              onAmountChanged: (_, _) {},
              onRatioChanged: (_, _) {},
              errorText: errorText,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('SHARES preview splits the total by ratio', (tester) async {
    await _mountEditor(
      tester,
      splitMode: 'SHARES',
      ratios: const {'a': '2', 'b': '1'},
      totalAmount: 100,
      currencyCode: 'CNY',
    );

    expect(find.textContaining('CNY 66.67'), findsOneWidget);
    expect(find.textContaining('CNY 33.33'), findsOneWidget);
  });

  testWidgets('SHARES preview fits a 320px wide screen', (tester) async {
    await _mountEditor(
      tester,
      splitMode: 'SHARES',
      ratios: const {'a': '2', 'b': '1'},
      totalAmount: 100,
      currencyCode: 'CNY',
      width: 320,
    );

    expect(find.textContaining('CNY 66.67'), findsOneWidget);
    expect(find.textContaining('CNY 33.33'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SHARES rejects a total that leaves a zero share', (
    tester,
  ) async {
    // 0.01 at 2:1 rounds the first share to 0.01 and leaves the second at 0.
    await _mountEditor(
      tester,
      splitMode: 'SHARES',
      ratios: const {'a': '2', 'b': '1'},
      totalAmount: 0.01,
      currencyCode: 'CNY',
      errorText: null,
    );

    expect(find.textContaining('分摊后每人金额必须大于 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
