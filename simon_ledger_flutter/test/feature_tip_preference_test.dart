import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/preferences/feature_tip_preference.dart';

void main() {
  test('feature tips stay isolated per guest and account', () async {
    SharedPreferences.setMockInitialValues({});
    final tokenStore = TokenStore();

    expect(await FeatureTipPreference.hasSeen(null, 'create_ledger'), isFalse);
    await FeatureTipPreference.markSeen(null, 'create_ledger');
    expect(await FeatureTipPreference.hasSeen(null, 'create_ledger'), isTrue);

    await tokenStore.saveAccountUuid('account-a');
    expect(
      await FeatureTipPreference.hasSeen('account-a', 'add_transaction'),
      isFalse,
    );
    await FeatureTipPreference.markSeen('account-a', 'add_transaction');
    expect(
      await FeatureTipPreference.hasSeen('account-a', 'add_transaction'),
      isTrue,
    );

    await tokenStore.saveAccountUuid('account-b');
    expect(
      await FeatureTipPreference.hasSeen('account-b', 'add_transaction'),
      isFalse,
    );
    expect(await FeatureTipPreference.hasSeen(null, 'create_ledger'), isTrue);
  });
}
