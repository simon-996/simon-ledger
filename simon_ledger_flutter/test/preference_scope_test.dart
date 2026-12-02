import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/preferences/bookkeeping_preference.dart';
import 'package:simon_ledger_flutter/core/preferences/transaction_category_preference.dart';

void main() {
  test('account preferences never leak across accounts or guests', () async {
    SharedPreferences.setMockInitialValues({});
    final tokenStore = TokenStore();

    await tokenStore.saveAccountUuid('account-a');
    await TransactionCategoryPreference.addCategory(
      transactionType: 0,
      category: '咖啡',
    );
    await BookkeepingDraftPreference.write(
      const BookkeepingDraft(
        ledgerUuid: 'ledger-a',
        transactionType: 0,
        category: '咖啡',
        currencyCode: 'CNY',
        personUuids: ['self-a'],
      ),
    );

    expect(
      (await TransactionCategoryPreference.read()).expense,
      contains('咖啡'),
    );
    expect(await BookkeepingDraftPreference.read(), isNotNull);

    await tokenStore.saveAccountUuid('account-b');
    expect(
      (await TransactionCategoryPreference.read()).expense,
      isNot(contains('咖啡')),
    );
    expect(await BookkeepingDraftPreference.read(), isNull);

    await tokenStore.clear();
    expect(
      (await TransactionCategoryPreference.read()).expense,
      isNot(contains('咖啡')),
    );
    expect(await BookkeepingDraftPreference.read(), isNull);
  });
}
