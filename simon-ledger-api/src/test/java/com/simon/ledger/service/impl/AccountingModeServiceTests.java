package com.simon.ledger.service.impl;

import cn.dev33.satoken.stp.StpUtil;
import com.baomidou.mybatisplus.core.MybatisConfiguration;
import com.baomidou.mybatisplus.core.conditions.update.LambdaUpdateWrapper;
import com.baomidou.mybatisplus.core.metadata.TableInfoHelper;
import com.simon.ledger.common.AccountingModes;
import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.LedgerRoles;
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
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Create/update/restore rules for accountingMode=RECORD_ONLY. */
@ExtendWith(MockitoExtension.class)
class AccountingModeServiceTests {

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
    void createRecordOnlyExpenseKeepsPeopleButNoPayerOrShares() {
        stubCreate(person(41L, "person-a"), person(42L, "person-b"));

        TransactionResp response = loggedIn(() -> service.create("ledger-uuid",
                createReq(0, AccountingModes.RECORD_ONLY, null, List.of("person-a", "person-b"))));

        assertEquals(AccountingModes.RECORD_ONLY, response.getAccountingMode());
        assertEquals("EQUAL", response.getSplitMode());
        assertNull(response.getPayerPersonUuid());
        assertEquals(List.of("person-a", "person-b"), response.getPersonUuids());
        assertTrue(response.getPersonShares().stream()
                .allMatch(share -> share.getShareAmount() == null && share.getShareRatio() == null));

        ArgumentCaptor<LedgerTransaction> inserted = ArgumentCaptor.forClass(LedgerTransaction.class);
        verify(transactionMapper).insert(inserted.capture());
        assertEquals(AccountingModes.RECORD_ONLY, inserted.getValue().getAccountingMode());
        assertEquals("EQUAL", inserted.getValue().getSplitMode());
        assertNull(inserted.getValue().getPayerPersonId());
    }

    @Test
    void createRecordOnlyIncomeIsAccepted() {
        stubCreate(person(41L, "person-a"));

        TransactionResp response = loggedIn(() -> service.create("ledger-uuid",
                createReq(1, AccountingModes.RECORD_ONLY, null, List.of("person-a"))));

        assertEquals(1, response.getType());
        assertEquals(AccountingModes.RECORD_ONLY, response.getAccountingMode());
    }

    @Test
    void createWithoutModeDefaultsToSettleForLegacyClients() {
        stubCreate(person(41L, "person-a"));

        TransactionResp response = loggedIn(() -> service.create("ledger-uuid",
                createReq(0, null, null, List.of("person-a"))));

        assertEquals(AccountingModes.SETTLE, response.getAccountingMode());
        ArgumentCaptor<LedgerTransaction> inserted = ArgumentCaptor.forClass(LedgerTransaction.class);
        verify(transactionMapper).insert(inserted.capture());
        assertEquals(AccountingModes.SETTLE, inserted.getValue().getAccountingMode());
    }

    @Test
    void createRejectsUnknownMode() {
        stubLedgerAndOperator();

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid",
                        createReq(0, "SHARED", null, List.of("person-a")))));
        assertEquals(ErrorCode.BAD_REQUEST, error.getErrorCode());
        assertEquals("记账模式只能是 SETTLE 或 RECORD_ONLY", error.getMessage());
    }

    @Test
    void createRejectsRecordOnlySettlement() {
        stubLedgerAndOperator();

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid",
                        createReq(2, AccountingModes.RECORD_ONLY, "person-a", List.of("person-b")))));
        assertEquals("结清流水不支持纯记账", error.getMessage());
    }

    @Test
    void createRejectsRecordOnlyWithPayer() {
        stubLedgerAndOperator();

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid",
                        createReq(0, AccountingModes.RECORD_ONLY, "person-a", List.of("person-a")))));
        assertEquals("纯记账流水不能填写垫付人", error.getMessage());
    }

    @Test
    void createRejectsRecordOnlyWithoutPeople() {
        stubLedgerAndOperator();

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid",
                        createReq(1, AccountingModes.RECORD_ONLY, null, List.of()))));
        assertEquals("纯记账流水必须至少选择一个关联人员", error.getMessage());
    }

    @Test
    void createRejectsRecordOnlyCustomSplit() {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(personMapper.selectList(any())).thenReturn(List.of(
                person(41L, "person-a"), person(42L, "person-b")));
        TransactionCreateReq req = createReq(
                0, AccountingModes.RECORD_ONLY, null, List.of("person-a", "person-b"));
        req.setSplitMode("SHARES");
        req.setPersonShares(List.of());

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.create("ledger-uuid", req)));
        assertEquals("纯记账流水不支持自定义分摊", error.getMessage());
    }

    @Test
    void updateSwitchesSettleToRecordOnlyAndBack() {
        LedgerTransaction target = transaction(31L, AccountingModes.SETTLE);
        target.setPayerPersonId(42L);
        stubUpdate(target, person(41L, "person-a"));

        TransactionResp recordOnly = loggedIn(() -> service.update("ledger-uuid", "transaction-uuid",
                updateReq(4, AccountingModes.RECORD_ONLY, null, List.of("person-a"))));
        assertEquals(AccountingModes.RECORD_ONLY, recordOnly.getAccountingMode());
        assertNull(recordOnly.getPayerPersonUuid());

        TransactionResp settled = loggedIn(() -> service.update("ledger-uuid", "transaction-uuid",
                updateReq(5, AccountingModes.SETTLE, null, List.of("person-a"))));
        assertEquals(AccountingModes.SETTLE, settled.getAccountingMode());
    }

    @Test
    void updateWithoutModeKeepsStoredRecordOnly() {
        LedgerTransaction target = transaction(31L, AccountingModes.RECORD_ONLY);
        stubUpdate(target, person(41L, "person-a"));

        TransactionResp response = loggedIn(() -> service.update("ledger-uuid", "transaction-uuid",
                updateReq(4, null, null, List.of("person-a"))));

        assertEquals(AccountingModes.RECORD_ONLY, response.getAccountingMode());
        ArgumentCaptor<LambdaUpdateWrapper<LedgerTransaction>> update = updateCaptor();
        verify(transactionMapper).update(isNull(), update.capture());
        assertTrue(update.getValue().getParamNameValuePairs()
                .containsValue(AccountingModes.RECORD_ONLY));
    }

    @Test
    void restoreKeepsRecordOnlyMode() {
        LedgerTransaction target = transaction(31L, AccountingModes.RECORD_ONLY);
        target.setDeletedAt(LocalDateTime.of(2026, 8, 22, 9, 0));
        stubUpdate(target, person(41L, "person-a"));

        TransactionResp response = loggedIn(() -> service.restore("ledger-uuid", "transaction-uuid",
                updateReq(4, null, null, List.of("person-a"))));

        assertEquals(AccountingModes.RECORD_ONLY, response.getAccountingMode());
        assertSetColumn("accounting_mode");
    }

    private void stubCreate(LedgerPerson... people) {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(null);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(people));
        when(transactionMapper.insert(any(LedgerTransaction.class))).thenAnswer(invocation -> {
            LedgerTransaction inserted = invocation.getArgument(0);
            inserted.setId(31L);
            return 1;
        });
        lenient().when(relationMapper.selectList(any())).thenReturn(List.of());
    }

    private void stubUpdate(LedgerTransaction target, LedgerPerson... people) {
        stubLedgerAndOperator();
        when(transactionMapper.selectOne(any())).thenReturn(target);
        when(userMapper.selectList(any())).thenReturn(List.of(user()));
        when(personMapper.selectList(any())).thenReturn(List.of(people));
        when(transactionMapper.update(isNull(), any())).thenReturn(1);
        lenient().when(relationMapper.selectList(any())).thenReturn(List.of());
    }

    private void assertSetColumn(String column) {
        ArgumentCaptor<LambdaUpdateWrapper<LedgerTransaction>> update = updateCaptor();
        verify(transactionMapper).update(isNull(), update.capture());
        assertTrue(update.getValue().getSqlSet().matches("(?s).*\\b" + column + "\\b.*"),
                () -> "missing SET column " + column + " in " + update.getValue().getSqlSet());
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    private ArgumentCaptor<LambdaUpdateWrapper<LedgerTransaction>> updateCaptor() {
        return (ArgumentCaptor) ArgumentCaptor.forClass(LambdaUpdateWrapper.class);
    }

    private void stubLedgerAndOperator() {
        when(ledgerMapper.selectOne(any())).thenReturn(ledger());
        when(memberMapper.selectOne(any())).thenReturn(operator());
    }

    private TransactionCreateReq createReq(
            int type, String accountingMode, String payerUuid, List<String> personUuids) {
        TransactionCreateReq req = new TransactionCreateReq();
        req.setType(type);
        req.setAccountingMode(accountingMode);
        req.setPayerPersonUuid(payerUuid);
        req.setAmount(new BigDecimal("12.50"));
        req.setCurrencyCode("CNY");
        req.setCategory(type == 2 ? "结清" : "餐饮");
        req.setHappenedAt(LocalDateTime.of(2026, 8, 21, 12, 0));
        req.setClientOperationId("accounting-mode-operation");
        req.setPersonUuids(personUuids);
        return req;
    }

    private TransactionUpdateReq updateReq(
            int version, String accountingMode, String payerUuid, List<String> personUuids) {
        TransactionUpdateReq req = new TransactionUpdateReq();
        req.setVersion(version);
        req.setType(0);
        req.setAccountingMode(accountingMode);
        req.setPayerPersonUuid(payerUuid);
        req.setAmount(new BigDecimal("20.00"));
        req.setCurrencyCode("CNY");
        req.setCategory("餐饮");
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

    private LedgerTransaction transaction(Long id, String accountingMode) {
        LedgerTransaction transaction = new LedgerTransaction();
        transaction.setId(id);
        transaction.setUuid("transaction-uuid");
        transaction.setLedgerId(11L);
        transaction.setType(0);
        transaction.setAmount(new BigDecimal("42.00"));
        transaction.setCurrencyCode("CNY");
        transaction.setCategory("meal");
        transaction.setCreatedByUserId(7L);
        transaction.setClientOperationId("client-operation");
        transaction.setVersion(4);
        transaction.setSplitMode("EQUAL");
        transaction.setAccountingMode(accountingMode);
        transaction.setHappenedAt(LocalDateTime.of(2026, 8, 20, 12, 0));
        transaction.setCreatedAt(LocalDateTime.of(2026, 8, 20, 12, 1));
        transaction.setUpdatedAt(LocalDateTime.of(2026, 8, 20, 12, 2));
        return transaction;
    }

    private LedgerPerson person(Long id, String uuid) {
        LedgerPerson person = new LedgerPerson();
        person.setId(id);
        person.setUuid(uuid);
        person.setLedgerId(11L);
        person.setName(uuid);
        return person;
    }

    private UserAccount user() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        user.setUuid("creator-user");
        user.setNickname("Creator");
        user.setAvatar("creator.png");
        return user;
    }

    private <T> T loggedIn(java.util.function.Supplier<T> call) {
        try (MockedStatic<StpUtil> stpUtil = org.mockito.Mockito.mockStatic(StpUtil.class)) {
            stpUtil.when(StpUtil::getLoginIdAsLong).thenReturn(7L);
            return call.get();
        }
    }

    private void initializeMetadata(Class<?> entityType) {
        if (TableInfoHelper.getTableInfo(entityType) == null) {
            TableInfoHelper.initTableInfo(new MapperBuilderAssistant(new MybatisConfiguration(), ""), entityType);
        }
    }
}
