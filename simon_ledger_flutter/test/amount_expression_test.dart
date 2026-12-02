import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/utils/amount_expression.dart';

void main() {
  test('evaluates precedence and keeps cents', () {
    expect(evaluateBookkeepingAmount('120+45.5*2'), 211.0);
    expect(evaluateBookkeepingAmount('38 + 15 + 12'), 65.0);
    expect(evaluateBookkeepingAmount('10÷4'), 2.5);
    expect(evaluateBookkeepingAmount('10−3×2'), 4.0);
  });

  test('rejects invalid, zero and division by zero expressions', () {
    expect(tryEvaluateBookkeepingAmount(''), isNull);
    expect(tryEvaluateBookkeepingAmount('120+'), isNull);
    expect(tryEvaluateBookkeepingAmount('10÷0'), isNull);
    expect(tryEvaluateBookkeepingAmount('0'), isNull);
    expect(tryEvaluateBookkeepingAmount('-3'), isNull);
  });

  test('builds a live expression preview only when operators are present', () {
    expect(bookkeepingExpressionPreview('120'), isNull);
    expect(bookkeepingExpressionPreview('-5'), isNull);
    expect(bookkeepingAmountHasOperator('-5'), isFalse);
    expect(bookkeepingAmountHasOperator('-5+3'), isTrue);
    expect(
      bookkeepingExpressionPreview('120+45.5*2'),
      '120+45.5*2 = 211.00',
    );
    expect(
      bookkeepingExpressionPreview('10÷0'),
      '10÷0 = 算式有误',
    );
  });
}
