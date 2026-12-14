package com.simon.ledger.common;

import com.simon.ledger.common.exception.BusinessException;
import com.simon.ledger.dto.req.TransactionPersonShareReq;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SplitRulesTests {

    @Test
    void walletRepaymentCannotCarryMemberShares() {
        assertThrows(BusinessException.class, () -> SplitRules.resolve(
                2, "EQUAL", BigDecimal.ONE, List.of(), List.of(share("a", "1.00"))));
    }

    @Test
    void exactRejectsSumThatDoesNotEqualTotal() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, "EXACT", new BigDecimal("100.00"),
                        List.of("a", "b"), List.of(share("a", "40.00"), share("b", "59.99"))));
        assertEquals("分摊金额之和必须等于总金额", error.getMessage());
    }

    @Test
    void sharesCalculatesOneToTwoWithoutLosingCents() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("100.00"),
                List.of("a", "b"), List.of(ratio("a", "1"), ratio("b", "2")));
        assertEquals("33.33", plan.shares().get("a").amount().toPlainString());
        assertEquals("66.67", plan.shares().get("b").amount().toPlainString());
    }

    @Test
    void sharesCalculatesTwoToOneByRoundingTheFirstRowHalfUp() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("100.00"),
                List.of("a", "b"), List.of(ratio("a", "2"), ratio("b", "1")));
        assertEquals("66.67", plan.shares().get("a").amount().toPlainString());
        assertEquals("33.33", plan.shares().get("b").amount().toPlainString());
    }

    @Test
    void sharesKeepsPerPersonAmountsWhenTheInputOrderChanges() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("100.00"),
                List.of("b", "a"), List.of(ratio("b", "1"), ratio("a", "2")));
        assertEquals("33.33", plan.shares().get("b").amount().toPlainString());
        assertEquals("66.67", plan.shares().get("a").amount().toPlainString());
    }

    @Test
    void sharesCalculatesThreeWayPlanWithRemainderOnTheLastRow() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("100.00"),
                List.of("a", "b", "c"), List.of(ratio("a", "1"), ratio("b", "2"), ratio("c", "3")));
        assertEquals("16.67", plan.shares().get("a").amount().toPlainString());
        assertEquals("33.33", plan.shares().get("b").amount().toPlainString());
        assertEquals("50.00", plan.shares().get("c").amount().toPlainString());
    }

    @Test
    void sharesCalculatesDecimalRatiosExactly() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("10.00"),
                List.of("a", "b"), List.of(ratio("a", "1.5"), ratio("b", "2.5")));
        assertEquals("3.75", plan.shares().get("a").amount().toPlainString());
        assertEquals("6.25", plan.shares().get("b").amount().toPlainString());
    }

    @Test
    void sharesKeepsTheLastRowPositiveWhenTheRemainderIsOneCent() {
        SplitRules.SplitPlan plan = SplitRules.resolve(0, "SHARES", new BigDecimal("0.03"),
                List.of("a", "b"), List.of(ratio("a", "1"), ratio("b", "1")));
        assertEquals("0.02", plan.shares().get("a").amount().toPlainString());
        assertEquals("0.01", plan.shares().get("b").amount().toPlainString());
    }

    @Test
    void sharesRejectsATotalTooSmallForEveryParticipant() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, "SHARES", new BigDecimal("0.01"),
                        List.of("a", "b", "c"),
                        List.of(ratio("a", "1"), ratio("b", "1"), ratio("c", "1"))));
        assertEquals("分摊后每人金额必须大于 0", error.getMessage());
    }

    @Test
    void sharesRejectsZeroRatios() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, "SHARES", new BigDecimal("100.00"),
                        List.of("a", "b"), List.of(ratio("a", "0"), ratio("b", "1"))));
        assertEquals("按份数分摊时每人份数必须大于 0", error.getMessage());
    }

    @Test
    void exactRejectsMoreThanTwoDecimalPlaces() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, "EXACT", new BigDecimal("100.00"),
                        List.of("a", "b"), List.of(share("a", "33.333"), share("b", "66.667"))));
        assertEquals("分摊金额最多保留两位小数", error.getMessage());
    }

    @Test
    void settlementCannotUseCustomSplit() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(2, "EXACT", BigDecimal.TEN, List.of("a"), List.of()));
        assertEquals("结清流水不支持自定义分摊", error.getMessage());
    }

    @Test
    void recordOnlyKeepsEqualSplitOnly() {
        SplitRules.SplitPlan plan = SplitRules.resolve(
                0, AccountingModes.RECORD_ONLY, "EQUAL", new BigDecimal("100.00"),
                List.of("a", "b"), List.of());
        assertEquals("EQUAL", plan.mode());
        assertTrue(plan.shares().isEmpty());
    }

    @Test
    void recordOnlyRejectsExactAndShares() {
        BusinessException exact = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, AccountingModes.RECORD_ONLY, "EXACT",
                        new BigDecimal("100.00"), List.of("a"), List.of(share("a", "100.00"))));
        assertEquals("纯记账流水不支持自定义分摊", exact.getMessage());

        BusinessException shares = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(1, AccountingModes.RECORD_ONLY, "SHARES",
                        new BigDecimal("100.00"), List.of("a"), List.of(ratio("a", "1"))));
        assertEquals("纯记账流水不支持自定义分摊", shares.getMessage());
    }

    @Test
    void recordOnlyRejectsStaleSharesEvenWithEqualMode() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(0, AccountingModes.RECORD_ONLY, "EQUAL",
                        new BigDecimal("100.00"), List.of("a"), List.of(share("a", "100.00"))));
        assertEquals("纯记账流水不支持自定义分摊", error.getMessage());
    }

    @Test
    void recordOnlyCannotBeASettlement() {
        BusinessException error = assertThrows(BusinessException.class,
                () -> SplitRules.resolve(2, AccountingModes.RECORD_ONLY, "EQUAL",
                        BigDecimal.TEN, List.of("a"), List.of()));
        assertEquals("结清流水不支持纯记账", error.getMessage());
    }

    private TransactionPersonShareReq share(String uuid, String amount) {
        TransactionPersonShareReq req = new TransactionPersonShareReq();
        req.setPersonUuid(uuid);
        req.setShareAmount(new BigDecimal(amount));
        return req;
    }

    private TransactionPersonShareReq ratio(String uuid, String ratio) {
        TransactionPersonShareReq req = new TransactionPersonShareReq();
        req.setPersonUuid(uuid);
        req.setShareRatio(new BigDecimal(ratio));
        return req;
    }
}
