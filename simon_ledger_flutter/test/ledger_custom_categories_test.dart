import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';

void main() {
  test('custom categories decode defensively and keep order', () {
    final ledger = Ledger()
      ..uuid = 'ledger'
      ..name = '东京'
      ..customCategories = Ledger.decodeCustomCategories({
        'expense': [' 门票 ', '伴手礼', '门票', '', 12],
        'income': 'invalid',
      });

    expect(ledger.customCategoriesFor(0), ['门票', '伴手礼', '12']);
    expect(ledger.customCategoriesFor(1), isEmpty);
    expect(ledger.customCategoriesFor(2), isEmpty);
  });

  test('replaceCustomCategories copies instead of sharing the list', () {
    final ledger = Ledger();
    final source = ['滑雪', '温泉'];
    ledger.replaceCustomCategories(1, source);
    source.add('不应该出现');
    expect(ledger.customCategoriesFor(1), ['滑雪', '温泉']);

    ledger.replaceCustomCategories(1, [' 退款 ', '退款', '']);
    expect(ledger.customCategoriesFor(1), ['退款']);
  });
}
