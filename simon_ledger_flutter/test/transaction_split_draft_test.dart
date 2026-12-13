import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_split_draft.dart';

void main() {
  test(
    'exact split retains manual input, checks cents and reopens on undo',
    () {
      final ids = {'a', 'b'};
      final draft = TransactionSplitDraft()..select('EXACT', ids, 1.01);
      expect(draft.amounts, {'a': '0.51', 'b': '0.50'});
      draft.amounts.addAll({'a': '0.10', 'b': '0.20'});
      draft.select('SHARES', ids, 0.3);
      draft.select('EXACT', ids, 0.3);
      expect(draft.inferredTotal(ids), '0.30');
      expect(draft.error(ids, 0.30), isNull);
      expect(draft.error(ids, 0.31), isNotNull);
      final row = TransactionRecord()..personUuids = ids.toList();
      draft.apply(row);
      draft.reset();
      expect(draft.amounts, isEmpty);
      draft.restore(row);
      expect(draft.mode, 'EXACT');
      expect(draft.amounts, {'a': '0.10', 'b': '0.20'});
    },
  );

  test(
    'selection order controls a rounding tie, invalid ratios block saving',
    () {
      final ids = {'b', 'a'};
      final draft = TransactionSplitDraft()..select('SHARES', ids, 0.03);
      expect(TransactionSplitDraft.preview(ids, draft.ratios, 0.03).cents, {
        'b': 2,
        'a': 1,
      });
      expect(draft.error(ids, 0.01), isNotNull);
      for (final invalid in ['0', 'NaN', '1.1234567', '-1', 'Infinity', '']) {
        draft.ratios['a'] = invalid;
        expect(draft.error(ids, 100), isNotNull);
      }
      ids.remove('a');
      draft.sync(ids, 1);
      expect(draft.ratios, {'b': '1'});
      final row = TransactionRecord()..personUuids = ids.toList();
      draft.apply(row);
      expect(row.splitMode, 'EQUAL');
      expect(row.personShareRatios, isNull);
    },
  );
}
