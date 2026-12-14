package com.simon.ledger.service.impl;

import cn.dev33.satoken.stp.StpUtil;
import com.baomidou.mybatisplus.core.MybatisConfiguration;
import com.baomidou.mybatisplus.core.metadata.TableInfoHelper;
import com.simon.ledger.common.AccountingModes;
import com.simon.ledger.entity.Ledger;
import com.simon.ledger.entity.LedgerMember;
import com.simon.ledger.entity.LedgerPerson;
import com.simon.ledger.entity.LedgerTransaction;
import com.simon.ledger.entity.LedgerTransactionPerson;
import com.simon.ledger.mapper.LedgerMapper;
import com.simon.ledger.mapper.LedgerMemberMapper;
import com.simon.ledger.mapper.LedgerPersonMapper;
import com.simon.ledger.mapper.LedgerTransactionMapper;
import com.simon.ledger.mapper.LedgerTransactionPersonMapper;
import org.apache.ibatis.builder.MapperBuilderAssistant;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.MockedStatic;

import java.math.BigDecimal;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockStatic;
import static org.mockito.Mockito.when;

/** Record-only rows stay in ledger totals but leave every per-person balance. */
class AccountingModeStatsTests {

    private final LedgerMapper ledgers = mock(LedgerMapper.class);
    private final LedgerMemberMapper members = mock(LedgerMemberMapper.class);
    private final LedgerPersonMapper people = mock(LedgerPersonMapper.class);
    private final LedgerTransactionMapper transactions = mock(LedgerTransactionMapper.class);
    private final LedgerTransactionPersonMapper links = mock(LedgerTransactionPersonMapper.class);
    private final StatsServiceImpl service =
            new StatsServiceImpl(ledgers, members, people, transactions, links);
    private final Ledger ledger = new Ledger();

    @BeforeEach
    void setUp() {
        for (Class<?> type : List.of(
                Ledger.class, LedgerMember.class, LedgerPerson.class,
                LedgerTransaction.class, LedgerTransactionPerson.class)) {
            if (TableInfoHelper.getTableInfo(type) == null) {
                TableInfoHelper.initTableInfo(
                        new MapperBuilderAssistant(new MybatisConfiguration(), ""), type);
            }
        }
        ledger.setId(1L);
        ledger.setUuid("ledger");
        ledger.setBaseCurrencyCode("CNY");
        ledger.setExchangeRateToCny(BigDecimal.ONE);
        when(ledgers.selectOne(any())).thenReturn(ledger);
        when(members.selectOne(any())).thenReturn(new LedgerMember());
    }

    @Test
    void recordOnlyExpenseCountsInTotalsAndCategories() {
        when(transactions.selectList(any())).thenReturn(List.of(
                recordOnly(1L, 0, "100.00")));
        when(links.selectList(any())).thenReturn(List.of(link(1L, 2L)));
        when(people.selectList(any())).thenReturn(List.of(person(2L, "b")));

        withLogin(() -> {
            var summary = service.summary("ledger");
            assertEquals(new BigDecimal("100.00"), summary.getExpense());
            assertEquals(new BigDecimal("0.00"), summary.getIncome());
            assertEquals(new BigDecimal("-100.00"), summary.getBalance());
            assertEquals(1, summary.getTransactionCount());
            var categories = service.categories("ledger");
            assertEquals(1, categories.size());
            assertEquals(new BigDecimal("100.00"), categories.getFirst().getAmount());
            assertTrue(service.peopleBalances("ledger").isEmpty());
        });
    }

    @Test
    void recordOnlyIncomeCountsInTotalsAndCategories() {
        when(transactions.selectList(any())).thenReturn(List.of(
                recordOnly(1L, 1, "80.00")));
        when(links.selectList(any())).thenReturn(List.of(link(1L, 2L), link(1L, 3L)));
        when(people.selectList(any())).thenReturn(List.of(person(2L, "b"), person(3L, "c")));

        withLogin(() -> {
            var summary = service.summary("ledger");
            assertEquals(new BigDecimal("0.00"), summary.getExpense());
            assertEquals(new BigDecimal("80.00"), summary.getIncome());
            assertEquals(new BigDecimal("80.00"), summary.getBalance());
            var categories = service.categories("ledger");
            assertEquals(1, categories.size());
            assertEquals(1, categories.getFirst().getType());
            assertEquals(new BigDecimal("80.00"), categories.getFirst().getAmount());
            assertTrue(service.peopleBalances("ledger").isEmpty());
        });
    }

    @Test
    void settledRowsStillDriveBalancesNextToRecordOnlyRows() {
        LedgerTransaction settled = tx(1L, 0, "50.00");
        settled.setAccountingMode(AccountingModes.SETTLE);
        settled.setPayerPersonId(2L);
        when(transactions.selectList(any())).thenReturn(List.of(settled, recordOnly(2L, 0, "30.00")));
        when(links.selectList(any())).thenReturn(List.of(link(1L, 2L), link(2L, 3L)));
        when(people.selectList(any())).thenReturn(List.of(person(2L, "b"), person(3L, "c")));

        withLogin(() -> {
            var balances = service.peopleBalances("ledger");
            assertEquals(1, balances.size());
            var payer = balances.getFirst();
            assertEquals("b", payer.getPersonUuid());
            assertEquals(new BigDecimal("50.00"), payer.getIncome());
            assertEquals(new BigDecimal("50.00"), payer.getExpense());
            assertEquals(new BigDecimal("0.00"), payer.getBalance());
            assertEquals(new BigDecimal("80.00"), service.summary("ledger").getExpense());
        });
    }

    @Test
    void legacyRowsWithoutTheFieldBehaveAsSettled() {
        LedgerTransaction legacy = tx(1L, 0, "40.00");
        legacy.setAccountingMode(null);
        legacy.setPayerPersonId(2L);
        when(transactions.selectList(any())).thenReturn(List.of(legacy));
        when(links.selectList(any())).thenReturn(List.of(link(1L, 2L)));
        when(people.selectList(any())).thenReturn(List.of(person(2L, "b")));

        withLogin(() -> {
            var balances = service.peopleBalances("ledger");
            assertEquals(1, balances.size());
            assertEquals(new BigDecimal("40.00"), balances.getFirst().getIncome());
        });
    }

    private LedgerTransaction recordOnly(long id, int type, String amount) {
        LedgerTransaction transaction = tx(id, type, amount);
        transaction.setAccountingMode(AccountingModes.RECORD_ONLY);
        return transaction;
    }

    private LedgerTransaction tx(long id, int type, String amount) {
        LedgerTransaction transaction = new LedgerTransaction();
        transaction.setId(id);
        transaction.setType(type);
        transaction.setAmount(new BigDecimal(amount));
        transaction.setCurrencyCode("CNY");
        transaction.setCategory(type == 0 ? "餐饮" : "工资");
        return transaction;
    }

    private LedgerTransactionPerson link(long transactionId, long personId) {
        LedgerTransactionPerson link = new LedgerTransactionPerson();
        link.setTransactionId(transactionId);
        link.setPersonId(personId);
        return link;
    }

    private LedgerPerson person(long id, String uuid) {
        LedgerPerson person = new LedgerPerson();
        person.setId(id);
        person.setUuid(uuid);
        person.setName(uuid);
        return person;
    }

    private void withLogin(Runnable action) {
        try (MockedStatic<StpUtil> login = mockStatic(StpUtil.class)) {
            login.when(StpUtil::getLoginIdAsLong).thenReturn(7L);
            action.run();
        }
    }
}
