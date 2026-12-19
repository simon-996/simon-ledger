package com.simon.ledger.service.impl;

import cn.dev33.satoken.stp.StpUtil;
import com.simon.ledger.common.ClientIpResolver;
import com.simon.ledger.entity.AdminUser;
import com.simon.ledger.entity.UserAccount;
import com.simon.ledger.infrastructure.ai.AiProviderConfig;
import com.simon.ledger.mapper.AdminUserMapper;
import com.simon.ledger.mapper.UserAccountMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.MockedStatic;
import org.springframework.data.redis.core.HashOperations;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.HashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockStatic;
import static org.mockito.Mockito.when;

class AdminAiUsageMetricsTests {

    private final AdminUserMapper adminUserMapper = mock(AdminUserMapper.class);
    private final UserAccountMapper userAccountMapper = mock(UserAccountMapper.class);
    private final AiUsageLimiter limiter = mock(AiUsageLimiter.class);
    private final AiProviderConfig providerConfig = mock(AiProviderConfig.class);
    private final StringRedisTemplate redis = mock(StringRedisTemplate.class);
    private final HashOperations<String, Object, Object> hash = mock(HashOperations.class);
    private AdminServiceImpl service;
    private final Map<Object, Object> stored = new HashMap<>();

    @BeforeEach
    void setup() {
        when(redis.opsForHash()).thenReturn(hash);
        when(hash.entries(anyString())).thenReturn(stored);
        when(hash.increment(anyString(), anyString(), org.mockito.ArgumentMatchers.anyLong()))
                .thenAnswer(invocation -> {
                    String field = invocation.getArgument(1);
                    long delta = invocation.getArgument(2);
                    stored.merge(field, delta,
                            (a, b) -> ((Number) a).longValue() + ((Number) b).longValue());
                    return stored.get(field);
                });

        AiMetricsRecorder recorder = new AiMetricsRecorder(redis);
        service = new AdminServiceImpl(null, userAccountMapper, null, null, null, null, null,
                null, redis, limiter, recorder, providerConfig,
                new ClientIpResolver("127.0.0.1/32"));
        ReflectionTestUtils.setField(service, "baseMapper", adminUserMapper);

        AdminUser admin = new AdminUser();
        admin.setId(2L);
        admin.setStatus(1);
        when(adminUserMapper.selectById(2L)).thenReturn(admin);
        when(limiter.usageToday()).thenReturn(new AiUsageLimiter.Usage(3, 1, 30, 1000, Map.of()));
        when(limiter.killSwitchEnabled()).thenReturn(false);
        when(userAccountMapper.selectCount(any())).thenReturn(4L);
        when(providerConfig.textAvailable()).thenReturn(true);
        when(providerConfig.voiceAvailable()).thenReturn(false);
        when(providerConfig.imageAvailable()).thenReturn(false);
    }

    @Test
    void exposesDayMetricsIncludingSuccessRateEditRateLatencyAndTokens() {
        AiMetricsRecorder recorder = new AiMetricsRecorder(redis);
        recorder.recordParse(true, 500, 220);
        recorder.recordParse(false, 300, 60);
        recorder.recordFeedback("CONFIRMED", true);
        recorder.recordFeedback("SKIPPED", false);
        ReflectionTestUtils.setField(service, "aiMetricsRecorder", recorder);

        try (MockedStatic<StpUtil> login = mockStatic(StpUtil.class)) {
            login.when(StpUtil::getLoginId).thenReturn("admin:2");
            var resp = service.aiUsage();

            assertEquals(1, resp.getParseSuccessCount());
            assertEquals(1, resp.getParseFailureCount());
            assertEquals(0.5, resp.getParseSuccessRate());
            assertEquals(1, resp.getConfirmedDraftCount());
            assertEquals(1, resp.getEditedDraftCount());
            assertEquals(1.0, resp.getEditRate());
            assertEquals(500.0, resp.getAvgLatencyMs());
            assertEquals(280, resp.getTotalTokens());
        }
    }

    @Test
    void emptyMetricsDefaultToZeroedValues() {
        try (MockedStatic<StpUtil> login = mockStatic(StpUtil.class)) {
            login.when(StpUtil::getLoginId).thenReturn("admin:2");
            var resp = service.aiUsage();

            assertEquals(0, resp.getParseSuccessCount());
            assertEquals(0, resp.getParseFailureCount());
            assertEquals(0.0, resp.getParseSuccessRate());
            assertEquals(0, resp.getConfirmedDraftCount());
            assertEquals(0, resp.getEditedDraftCount());
            assertEquals(0.0, resp.getEditRate());
            assertEquals(0.0, resp.getAvgLatencyMs());
            assertEquals(0, resp.getTotalTokens());
        }
    }
}
