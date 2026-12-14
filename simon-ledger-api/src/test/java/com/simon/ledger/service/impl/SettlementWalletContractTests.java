package com.simon.ledger.service.impl;

import cn.dev33.satoken.stp.StpUtil;
import com.baomidou.mybatisplus.core.MybatisConfiguration;
import com.baomidou.mybatisplus.core.metadata.TableInfoHelper;
import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.LedgerRoles;
import com.simon.ledger.common.SettlementRules;
import com.simon.ledger.common.exception.BusinessException;
import com.simon.ledger.dto.req.TransactionCreateReq;
import com.simon.ledger.dto.req.TransactionUpdateReq;
import com.simon.ledger.dto.resp.TransactionResp;
import com.simon.ledger.entity.Ledger;
import com.simon.ledger.entity.LedgerMember;
import com.simon.ledger.entity.LedgerPerson;
import com.simon.ledger.entity.LedgerTransaction;
import com.simon.ledger.entity.LedgerTransactionPerson;
import com.simon.ledger.entity.UserAccount;
import com.simon.ledger.mapper.LedgerMapper;
import com.simon.ledger.mapper.LedgerMemberMapper;
import com.simon.ledger.mapper.LedgerPersonMapper;
import com.simon.ledger.mapper.LedgerTransactionMapper;
import com.simon.ledger.mapper.LedgerTransactionPersonMapper;
import com.simon.ledger.mapper.UserAccountMapper;
import com.simon.ledger.service.ChangeLogService;
import org.apache.ibatis.builder.MapperBuilderAssistant;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.MockedStatic;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionStatus;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.lenient;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Contract tests for repaying the shared wallet as a type=2 settlement. */
@ExtendWith(MockitoExtension.class)
class SettlementWalletContractTests {

    @Mock private LedgerMapper ledgerMapper;
    @Mock private LedgerMemberMapper memberMapper;
    @Mock private LedgerPersonMapper personMapper;
    @Mock private LedgerTransactionMapper transactionMapper;
    @Mock private LedgerTransactionPersonMapper relationMapper;
    @Mock private UserAccountMapper userMapper;
    @Mock private ChangeLogService changeLogService;
    @Mock private PlatformTransactionManager transactionManager;
    @Mock private TransactionStatus transactionStatus;

    private TransactionServiceImpl service;

    @BeforeEach
    void setUp() {
        initializeMetadata(Ledger.class);
        initializeMetadata(LedgerMember.class);
        initializeMetadata(LedgerPerson.class);
        initializeMetadata(LedgerTransaction.class);
        initializeMetadata(LedgerTransactionPerson.class);
        initializeMetadata(UserAccount.class);
        lenient().when(transactionManager.getTransaction(any())).thenReturn(transactionStatus);
        service = new TransactionServiceImpl(
                ledgerMapper, memberMapper, personMapper, relationMapper, userMapper,
                changeLogService, transactionManager);
        ReflectionTestUtils.setField(service, "baseMapper", transactionMapper);
    }

    @Test
    void createWalletRepaymentStoresMarkerWithoutRecipientRelations() {
        LedgerPerson payer = person(42L, "payer-person");
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(payer));
        when(transactionMapper.insert(any(LedgerTransaction.class))).thenAnswer(invocation -> {
            LedgerTransaction inserted = invocation.getArgument(0);
            inserted.setId(31L);
            return 1;
        });
        when(relationMapper.selectList(any())).thenReturn(List.of());

        TransactionResp response = loggedIn(() -> service.create(
                "ledger-uuid",
                createReq(2, " 归还共同钱包 ", "payer-person", List.of())));

        assertEquals(2, response.getType());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, response.getCategory());
        assertEquals("payer-person", response.getPayerPersonUuid());
        assertTrue(response.getPersonUuids().isEmpty());
        assertTrue(response.getPersonShares().isEmpty());
        assertEquals("EQUAL", response.getSplitMode());

        ArgumentCaptor<LedgerTransaction> inserted = ArgumentCaptor.forClass(LedgerTransaction.class);
        verify(transactionMapper).insert(inserted.capture());
        assertEquals(42L, inserted.getValue().getPayerPersonId());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, inserted.getValue().getCategory());
        assertEquals("EQUAL", inserted.getValue().getSplitMode());
        verify(relationMapper, never()).insert(any(LedgerTransactionPerson.class));
        verify(changeLogService).record(11L, "transaction", inserted.getValue().getUuid(), "create", 7L);
    }

    @Test
    void updateWalletRepaymentKeepsEmptyRecipientsAndReplacesNoRelations() {
        LedgerTransaction target = transaction(31L, "transaction-uuid", 4);
        target.setType(2);
        target.setCategory(SettlementRules.WALLET_REPAYMENT_CATEGORY);
        target.setPayerPersonId(42L);
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(target);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(person(42L, "payer-person")));
        when(transactionMapper.update(isNull(), any())).thenReturn(1);
        when(relationMapper.selectList(any())).thenReturn(List.of());

        TransactionResp response = loggedIn(() -> service.update(
                "ledger-uuid", "transaction-uuid",
                updateReq(4, 2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "payer-person", List.of())));

        assertEquals(5, response.getVersion());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, response.getCategory());
        assertEquals("payer-person", response.getPayerPersonUuid());
        assertTrue(response.getPersonUuids().isEmpty());
        assertTrue(response.getPersonShares().isEmpty());
        assertEquals("EQUAL", response.getSplitMode());
        assertEquals(42L, target.getPayerPersonId());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, target.getCategory());
        verify(relationMapper).delete(any());
        verify(relationMapper, never()).insert(any(LedgerTransactionPerson.class));
        verify(changeLogService).record(11L, "transaction", "transaction-uuid", "update", 7L);
    }

    @Test
    void restoreWalletRepaymentKeepsMarkerAndEmptyRecipients() {
        LedgerTransaction target = transaction(31L, "transaction-uuid", 4);
        target.setType(2);
        target.setCategory(SettlementRules.WALLET_REPAYMENT_CATEGORY);
        target.setPayerPersonId(42L);
        target.setDeletedAt(LocalDateTime.of(2026, 8, 22, 9, 0));
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(target);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(person(42L, "payer-person")));
        when(transactionMapper.update(isNull(), any())).thenReturn(1);
        when(relationMapper.selectList(any())).thenReturn(List.of());

        TransactionResp response = loggedIn(() -> service.restore(
                "ledger-uuid", "transaction-uuid",
                updateReq(4, 2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "payer-person", List.of())));

        assertEquals(5, response.getVersion());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, response.getCategory());
        assertEquals("payer-person", response.getPayerPersonUuid());
        assertTrue(response.getPersonUuids().isEmpty());
        assertTrue(response.getPersonShares().isEmpty());
        assertNull(target.getDeletedAt());
        verify(relationMapper).delete(any());
        verify(relationMapper, never()).insert(any(LedgerTransactionPerson.class));
        verify(changeLogService).record(11L, "transaction", "transaction-uuid", "update", 7L);
    }

    @Test
    void createReplayReturnsStoredWalletRowWithoutTouchingRelationsOrLog() {
        LedgerTransaction existing = transaction(31L, "existing-transaction", 3);
        existing.setType(2);
        existing.setCategory(SettlementRules.WALLET_REPAYMENT_CATEGORY);
        existing.setPayerPersonId(42L);
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(existing);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(relationMapper.selectList(any())).thenReturn(List.of());
        when(personMapper.selectList(any())).thenReturn(List.of(person(42L, "payer-person")));

        TransactionResp response = loggedIn(() -> service.create(
                "ledger-uuid",
                createReq(2, SettlementRules.WALLET_REPAYMENT_CATEGORY,
                        "ignored-payer", List.of("ignored-person"))));

        assertEquals("existing-transaction", response.getUuid());
        assertEquals(SettlementRules.WALLET_REPAYMENT_CATEGORY, response.getCategory());
        assertEquals("payer-person", response.getPayerPersonUuid());
        assertTrue(response.getPersonUuids().isEmpty());
        verify(transactionMapper, never()).insert(any(LedgerTransaction.class));
        verify(relationMapper, never()).delete(any());
        verify(relationMapper, never()).insert(any(LedgerTransactionPerson.class));
        verify(changeLogService, never()).record(any(), any(), any(), any(), any());
    }

    @Test
    void normalSettlementStillRequiresOneDifferentRecipient() {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));

        BusinessException missingRecipient = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create(
                        "ledger-uuid", createReq(2, "结清", "payer-person", List.of()))));
        assertEquals(ErrorCode.BAD_REQUEST, missingRecipient.getErrorCode());
        assertEquals("结清流水必须且只能填写一个收款人", missingRecipient.getMessage());

        BusinessException selfRecipient = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create(
                        "ledger-uuid", createReq(2, "结清", "payer-person", List.of("payer-person")))));
        assertEquals("还款人和收款人不能是同一人", selfRecipient.getMessage());

        verify(transactionMapper, never()).insert(any(LedgerTransaction.class));
    }

    @Test
    void markerFormRejectsRecipientsAndExpenseStillNeedsParticipants() {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));

        BusinessException recipient = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create(
                        "ledger-uuid",
                        createReq(2, SettlementRules.WALLET_REPAYMENT_CATEGORY,
                                "payer-person", List.of("b")))));
        assertEquals("归还共同钱包的结清流水不能填写收款人", recipient.getMessage());

        BusinessException expense = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create(
                        "ledger-uuid", createReq(0, "餐饮", null, List.of()))));
        assertEquals("参与人不能为空", expense.getMessage());

        verify(personMapper, never()).selectList(any());
        verify(transactionMapper, never()).insert(any(LedgerTransaction.class));
    }

    @Test
    void markerFormRejectsNonEqualSplitAndNullRecipientList() {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(person(42L, "payer-person")));

        TransactionCreateReq exact = createReq(
                2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "payer-person", List.of());
        exact.setSplitMode("EXACT");
        BusinessException split = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid", exact)));
        assertEquals("结清流水不支持自定义分摊", split.getMessage());

        BusinessException nullList = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create(
                        "ledger-uuid",
                        createReq(2, SettlementRules.WALLET_REPAYMENT_CATEGORY, "payer-person", null))));
        assertEquals("归还共同钱包的结清流水不能填写收款人", nullList.getMessage());
        verify(transactionMapper, never()).insert(any(LedgerTransaction.class));
    }

    @Test
    void normalSettlementStillStoresCanonicalCategoryAndRecipient() {
        LedgerPerson recipient = person(41L, "person-a");
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(recipient, person(42L, "payer-person")));
        when(transactionMapper.insert(any(LedgerTransaction.class))).thenAnswer(invocation -> {
            LedgerTransaction inserted = invocation.getArgument(0);
            inserted.setId(31L);
            return 1;
        });
        when(relationMapper.selectList(any())).thenReturn(List.of());

        TransactionResp response = loggedIn(() -> service.create(
                "ledger-uuid",
                createReq(2, "餐饮", "payer-person", List.of("person-a"))));

        assertEquals("结清", response.getCategory());
        assertEquals(List.of("person-a"), response.getPersonUuids());
        assertEquals("payer-person", response.getPayerPersonUuid());
        verify(relationMapper).insert(any(LedgerTransactionPerson.class));
    }

    private void stubLedgerAndOperator() {
        when(ledgerMapper.selectOne(any())).thenReturn(ledger());
        when(memberMapper.selectOne(any())).thenReturn(operator());
    }

    private TransactionCreateReq createReq(
            int type, String category, String payerUuid, List<String> personUuids) {
        TransactionCreateReq req = new TransactionCreateReq();
        req.setType(type);
        req.setPayerPersonUuid(payerUuid);
        req.setAmount(new BigDecimal("12.50"));
        req.setCurrencyCode("CNY");
        req.setCategory(category);
        req.setNote("  ");
        req.setHappenedAt(LocalDateTime.of(2026, 8, 21, 12, 0));
        req.setClientOperationId("wallet-operation");
        req.setPersonUuids(personUuids);
        return req;
    }

    private TransactionUpdateReq updateReq(
            int version, int type, String category, String payerUuid, List<String> personUuids) {
        TransactionUpdateReq req = new TransactionUpdateReq();
        req.setVersion(version);
        req.setType(type);
        req.setPayerPersonUuid(payerUuid);
        req.setAmount(new BigDecimal("20.00"));
        req.setCurrencyCode("CNY");
        req.setCategory(category);
        req.setNote("  ");
        req.setHappenedAt(LocalDateTime.of(2026, 8, 21, 12, 0));
        req.setPersonUuids(personUuids);
        return req;
    }

    private Ledger ledger() {
        Ledger ledger = new Ledger();
        ledger.setId(11L);
        ledger.setUuid("ledger-uuid");
        return ledger;
    }

    private LedgerMember operator() {
        LedgerMember member = new LedgerMember();
        member.setId(21L);
        member.setLedgerId(11L);
        member.setUserId(7L);
        member.setRole(LedgerRoles.OWNER);
        member.setStatus(1);
        return member;
    }

    private UserAccount user() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        user.setUuid("creator-user");
        user.setNickname("Creator");
        user.setAvatar("creator.png");
        return user;
    }

    private LedgerPerson person(Long id, String uuid) {
        LedgerPerson person = new LedgerPerson();
        person.setId(id);
        person.setUuid(uuid);
        person.setLedgerId(11L);
        person.setName(uuid);
        return person;
    }

    private LedgerTransaction transaction(Long id, String uuid, int version) {
        LedgerTransaction transaction = new LedgerTransaction();
        transaction.setId(id);
        transaction.setUuid(uuid);
        transaction.setLedgerId(11L);
        transaction.setType(0);
        transaction.setAmount(new BigDecimal("42.00"));
        transaction.setCurrencyCode("CNY");
        transaction.setCategory("meal");
        transaction.setCreatedByUserId(7L);
        transaction.setClientOperationId("client-operation");
        transaction.setVersion(version);
        transaction.setHappenedAt(LocalDateTime.of(2026, 8, 20, 12, 0));
        transaction.setCreatedAt(LocalDateTime.of(2026, 8, 20, 12, 1));
        transaction.setUpdatedAt(LocalDateTime.of(2026, 8, 20, 12, 2));
        return transaction;
    }

    private <T> T loggedIn(ServiceCall<T> call) {
        try (MockedStatic<StpUtil> stpUtil = org.mockito.Mockito.mockStatic(StpUtil.class)) {
            stpUtil.when(StpUtil::getLoginIdAsLong).thenReturn(7L);
            return call.call();
        }
    }

    private void initializeMetadata(Class<?> entityType) {
        if (TableInfoHelper.getTableInfo(entityType) == null) {
            TableInfoHelper.initTableInfo(new MapperBuilderAssistant(new MybatisConfiguration(), ""), entityType);
        }
    }

    @FunctionalInterface
    private interface ServiceCall<T> {
        T call();
    }
}
