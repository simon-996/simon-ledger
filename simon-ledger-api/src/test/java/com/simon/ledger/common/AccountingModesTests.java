package com.simon.ledger.common;

import com.simon.ledger.common.exception.BusinessException;
import org.junit.jupiter.api.Test;

import java.util.Arrays;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AccountingModesTests {

    @Test
    void blankAndNullDefaultToSettleForLegacyRowsAndClients() {
        assertEquals(AccountingModes.SETTLE, AccountingModes.normalize(null));
        assertEquals(AccountingModes.SETTLE, AccountingModes.normalize(""));
        assertEquals(AccountingModes.SETTLE, AccountingModes.normalize("   "));
        assertFalse(AccountingModes.isRecordOnly(null));
    }

    @Test
    void acceptsBothModesCaseInsensitively() {
        assertEquals(AccountingModes.SETTLE, AccountingModes.normalize(" settle "));
        assertEquals(AccountingModes.RECORD_ONLY, AccountingModes.normalize("record_only"));
        assertTrue(AccountingModes.isRecordOnly(" RECORD_ONLY "));
    }

    @Test
    void rejectsUnknownModes() {
        BusinessException error = assertThrows(
                BusinessException.class, () -> AccountingModes.normalize("SHARED"));
        assertEquals(ErrorCode.BAD_REQUEST, error.getErrorCode());
    }

    @Test
    void updateKeepsTheStoredModeWhenTheFieldIsOmitted() {
        assertEquals(AccountingModes.RECORD_ONLY,
                AccountingModes.normalizeForUpdate(null, AccountingModes.RECORD_ONLY));
        assertEquals(AccountingModes.SETTLE,
                AccountingModes.normalizeForUpdate("  ", AccountingModes.SETTLE));
        assertEquals(AccountingModes.SETTLE,
                AccountingModes.normalizeForUpdate(AccountingModes.SETTLE, AccountingModes.RECORD_ONLY));
    }

    @Test
    void settleRowsSkipTheRecordOnlyChecks() {
        AccountingModes.validate(2, AccountingModes.SETTLE, "payer", List.of());
        AccountingModes.validate(0, null, "payer", List.of());
    }

    @Test
    void recordOnlyRejectsSettlementsPayersAndEmptyPeople() {
        BusinessException settlement = assertThrows(BusinessException.class,
                () -> AccountingModes.validate(2, AccountingModes.RECORD_ONLY, null, List.of("a")));
        assertEquals("结清流水不支持纯记账", settlement.getMessage());

        BusinessException payer = assertThrows(BusinessException.class,
                () -> AccountingModes.validate(0, AccountingModes.RECORD_ONLY, "payer", List.of("a")));
        assertEquals("纯记账流水不能填写垫付人", payer.getMessage());

        BusinessException people = assertThrows(BusinessException.class,
                () -> AccountingModes.validate(1, AccountingModes.RECORD_ONLY, null,
                        Arrays.asList(" ", null)));
        assertEquals("纯记账流水必须至少选择一个关联人员", people.getMessage());
    }

    @Test
    void recordOnlyAcceptsExpenseAndIncomeWithOnePerson() {
        AccountingModes.validate(0, AccountingModes.RECORD_ONLY, null, List.of("a"));
        AccountingModes.validate(1, AccountingModes.RECORD_ONLY, null, List.of("a", "b"));
    }
}
