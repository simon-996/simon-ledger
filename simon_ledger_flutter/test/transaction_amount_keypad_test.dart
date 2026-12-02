import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_amount_keypad.dart';

void main() {
  testWidgets('calculator keys build and evaluate an expression', (tester) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookkeepingAmountKeypad(
            controller: controller,
            focusNode: focusNode,
          ),
        ),
      ),
    );

    for (final key in ['1', '2', '0', 'plus', '4', '5', 'dot', '5', 'multiply', '2']) {
      await tester.tap(find.byKey(ValueKey('bookkeeping-key-$key')));
      await tester.pump();
    }
    expect(controller.text, '120+45.5×2');
    expect(find.text('120+45.5×2 = 211.00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bookkeeping-key-equals')));
    await tester.pump();
    expect(controller.text, '211.00');

    await tester.tap(find.byKey(const ValueKey('bookkeeping-key-backspace')));
    await tester.pump();
    expect(controller.text, '211.0');

    await tester.tap(find.byKey(const ValueKey('bookkeeping-key-clear')));
    await tester.pump();
    expect(controller.text, isEmpty);
  });
}
