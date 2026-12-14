package com.simon.ledger.common;

import com.simon.ledger.common.exception.BusinessException;
import org.springframework.util.StringUtils;

import java.util.List;
import java.util.Locale;
import java.util.Objects;

/**
 * Whether a transaction takes part in settlement. {@link #RECORD_ONLY} rows
 * still count towards the ledger's expense/income totals and category stats,
 * but never move member balances, shared-wallet debt or pairwise settlements.
 * Existing rows and legacy clients default to {@link #SETTLE}.
 */
public final class AccountingModes {

    public static final String SETTLE = "SETTLE";
    public static final String RECORD_ONLY = "RECORD_ONLY";

    private AccountingModes() {
    }

    public static String normalize(String value) {
        if (!StringUtils.hasText(value)) {
            return SETTLE;
        }
        String normalized = value.trim().toUpperCase(Locale.ROOT);
        if (SETTLE.equals(normalized) || RECORD_ONLY.equals(normalized)) {
            return normalized;
        }
        throw new BusinessException(ErrorCode.BAD_REQUEST, "记账模式只能是 SETTLE 或 RECORD_ONLY");
    }

    public static boolean isRecordOnly(String value) {
        return RECORD_ONLY.equals(normalize(value));
    }

    /**
     * An update that omits the field keeps the stored mode, so a legacy client
     * editing an unrelated field cannot silently turn a record-only row back
     * into a settled one. Creating without the field still means {@link #SETTLE}.
     */
    public static String normalizeForUpdate(String requested, String stored) {
        return StringUtils.hasText(requested) ? normalize(requested) : normalize(stored);
    }

    /**
     * Record-only rows stay out of every settlement calculation, so they cannot
     * be a settlement, name a payer, or omit the people they belong to.
     */
    public static void validate(
            Integer type,
            String accountingMode,
            String payerPersonUuid,
            List<String> personUuids
    ) {
        if (!isRecordOnly(accountingMode)) {
            return;
        }
        if (Objects.equals(SettlementRules.TYPE_SETTLEMENT, type)) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "结清流水不支持纯记账");
        }
        if (StringUtils.hasText(payerPersonUuid)) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "纯记账流水不能填写垫付人");
        }
        if (personUuids == null || personUuids.stream().noneMatch(StringUtils::hasText)) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "纯记账流水必须至少选择一个关联人员");
        }
    }
}
