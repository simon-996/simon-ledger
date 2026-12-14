import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/preferences/bookkeeping_preference.dart';
import 'package:simon_ledger_flutter/core/preferences/preference_scope.dart';

void main() {
  test('draft keeps record-only mode and drops its payer', () async {
    SharedPreferences.setMockInitialValues({});

    await BookkeepingDraftPreference.write(
      const BookkeepingDraft(
        ledgerUuid: 'ledger-1',
        transactionType: 0,
        category: '餐饮',
        currencyCode: 'CNY',
        personUuids: ['person-1'],
        payerPersonUuid: 'person-1',
        accountingMode: TransactionRecord.accountingModeRecordOnly,
      ),
    );

    final draft = await BookkeepingDraftPreference.read();
    expect(draft?.accountingMode, TransactionRecord.accountingModeRecordOnly);
    expect(draft?.payerPersonUuid, isNull);
    expect(draft?.personUuids, ['person-1']);
  });

  test('legacy drafts without a mode keep settling with their payer', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await PreferenceScope.key('bookkeeping_draft.v1'),
      jsonEncode({
        'ledgerUuid': 'ledger-1',
        'transactionType': 0,
        'category': '餐饮',
        'currencyCode': 'CNY',
        'personUuids': ['person-1'],
        'payerPersonUuid': 'person-1',
      }),
    );

    final draft = await BookkeepingDraftPreference.read();
    expect(draft?.accountingMode, TransactionRecord.accountingModeSettle);
    expect(draft?.payerPersonUuid, 'person-1');
  });
}
