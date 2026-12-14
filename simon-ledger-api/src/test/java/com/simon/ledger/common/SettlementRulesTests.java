package com.simon.ledger.common;

import com.simon.ledger.common.exception.BusinessException;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SettlementRulesTests {

    @Test
    void rejectsMissingPayerMultipleRecipientsAndSelfTransfer() {
        BusinessException missing = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, null, List.of("b")));
        assertEquals("结清流水必须填写还款人", missing.getMessage());

        BusinessException multiple = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, "a", List.of("b", "c")));
        assertEquals("结清流水必须且只能填写一个收款人", multiple.getMessage());

        BusinessException self = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, "a", List.of("a")));
        assertEquals("还款人和收款人不能是同一人", self.getMessage());
    }

    @Test
    void acceptsOneDifferentRecipientAndLeavesOtherTypesAlone() {
        assertDoesNotThrow(() -> SettlementRules.validate(2, " a ", List.of("b")));
        assertDoesNotThrow(() -> SettlementRules.validate(0, null, List.of("a", "b")));
        assertDoesNotThrow(() -> SettlementRules.validate(1, "a", List.of("a")));
    }

    @Test
    void walletRepaymentRequiresExplicitEmptyRecipientList() {
        assertDoesNotThrow(() -> SettlementRules.validate(
                2, SettlementRules.WALLET_REPAYMENT_CATEGORY, " a ", List.of()));

        BusinessException missingList = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "a", null));
        assertEquals("归还共同钱包的结清流水不能填写收款人", missingList.getMessage());

        BusinessException recipient = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(
                        2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "a", List.of("b")));
        assertEquals("归还共同钱包的结清流水不能填写收款人", recipient.getMessage());

        BusinessException missingPayer = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(
                        2, SettlementRules.WALLET_REPAYMENT_CATEGORY, " ", List.of()));
        assertEquals("结清流水必须填写还款人", missingPayer.getMessage());
    }

    @Test
    void normalSettlementStillNeedsExactlyOneDifferentRecipient() {
        BusinessException empty = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, "结清", "a", List.of()));
        assertEquals("结清流水必须且只能填写一个收款人", empty.getMessage());

        BusinessException otherCategory = assertThrows(BusinessException.class,
                () -> SettlementRules.validate(2, "餐饮", "a", List.of()));
        assertEquals("结清流水必须且只能填写一个收款人", otherCategory.getMessage());

        assertDoesNotThrow(() -> SettlementRules.validate(2, " 结清 ", "a", List.of("b")));
    }

    @Test
    void walletCategoryOnlyMarksSettlementsAndOtherwiseKeepsCanonicalCategory() {
        assertTrue(SettlementRules.isWalletRepayment(2, " 归还共同钱包 "));
        assertFalse(SettlementRules.isWalletRepayment(0, "归还共同钱包"));
        assertFalse(SettlementRules.isWalletRepayment(2, "结清"));

        assertEquals("归还共同钱包", SettlementRules.storedCategory(2, " 归还共同钱包 "));
        assertEquals("结清", SettlementRules.storedCategory(2, "餐饮"));
        assertEquals("餐饮", SettlementRules.storedCategory(0, " 餐饮 "));
    }
}
