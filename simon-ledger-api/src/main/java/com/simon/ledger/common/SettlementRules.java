package com.simon.ledger.common;

import com.simon.ledger.common.exception.BusinessException;

import java.util.List;
import java.util.Objects;

/** Contract rules for type=2 settlement/repayment rows. */
public final class SettlementRules {

    public static final int TYPE_SETTLEMENT = 2;
    public static final String CATEGORY = "结清";
    /**
     * Explicit marker for repaying the ledger's shared wallet. The wallet is not
     * a person, so this is the only settlement form allowed to omit the recipient.
     */
    public static final String WALLET_REPAYMENT_CATEGORY = "归还共同钱包";

    private SettlementRules() {
    }

    public static boolean isWalletRepayment(Integer type, String category) {
        return Objects.equals(TYPE_SETTLEMENT, type)
                && category != null
                && WALLET_REPAYMENT_CATEGORY.equals(category.trim());
    }

    /** Keeps the legacy normal-settlement contract used by existing callers. */
    public static void validate(Integer type, String payerPersonUuid, List<String> personUuids) {
        validate(type, CATEGORY, payerPersonUuid, personUuids);
    }

    public static void validate(
            Integer type,
            String category,
            String payerPersonUuid,
            List<String> personUuids
    ) {
        if (!Objects.equals(TYPE_SETTLEMENT, type)) {
            return;
        }
        if (payerPersonUuid == null || payerPersonUuid.isBlank()) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "结清流水必须填写还款人");
        }
        if (isWalletRepayment(type, category)) {
            if (personUuids == null || !personUuids.isEmpty()) {
                throw new BusinessException(ErrorCode.BAD_REQUEST, "归还共同钱包的结清流水不能填写收款人");
            }
            return;
        }
        List<String> recipients = personUuids == null ? List.of() : personUuids.stream()
                .filter(value -> value != null && !value.isBlank())
                .map(String::trim)
                .distinct()
                .toList();
        if (recipients.size() != 1) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "结清流水必须且只能填写一个收款人");
        }
        if (payerPersonUuid.trim().equals(recipients.get(0))) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "还款人和收款人不能是同一人");
        }
    }

    /** Normalizes the category that is stored for a transaction type. */
    public static String storedCategory(Integer type, String category) {
        if (!Objects.equals(TYPE_SETTLEMENT, type)) {
            return category == null ? null : category.trim();
        }
        return isWalletRepayment(type, category) ? WALLET_REPAYMENT_CATEGORY : CATEGORY;
    }
}
