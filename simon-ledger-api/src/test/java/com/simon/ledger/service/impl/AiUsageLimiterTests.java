package com.simon.ledger.service.impl;

import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.exception.BusinessException;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.data.redis.core.script.RedisScript;

import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class AiUsageLimiterTests {
    @Test
    void rejectsWhenUserDailyCounterExceedsLimit() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class), any(String.class)))
                .thenReturn(0L);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        assertEquals(ErrorCode.FORBIDDEN, assertThrows(BusinessException.class,
                () -> limiter.consume("parse", 7L)).getErrorCode());
        verify(redis, times(1)).execute(any(RedisScript.class), any(List.class),
                any(String.class), eq("30"));
    }

    @Test
    void remainingUsesTheTighterOfUserAndGlobalQuota() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        @SuppressWarnings("unchecked")
        ValueOperations<String, String> values = mock(ValueOperations.class);
        when(redis.opsForValue()).thenReturn(values);
        String day = LocalDate.now(ZoneId.of("Asia/Shanghai"))
                .format(DateTimeFormatter.BASIC_ISO_DATE);
        when(values.get("ai:parse:" + day + ":user:7")).thenReturn("28");
        when(values.get("ai:parse:" + day + ":global")).thenReturn("980");
        when(values.get("ai:transcribe:" + day + ":user:7")).thenReturn("26");
        when(values.get("ai:transcribe:" + day + ":global")).thenReturn("999");
        AiUsageLimiter.Limits limits = new AiUsageLimiter(redis, 30, 1000).remaining(7L);
        assertEquals(2, limits.parseRemaining());
        assertEquals(1, limits.transcribeRemaining());
        assertEquals(10, limits.imageRemaining());
        assertEquals(30, limits.dailyLimit());
        assertEquals(10, limits.imageDailyLimit());
    }

    @Test
    void imageQuotaIsConsumedIndependentlyFromTextQuota() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class), any(String.class)))
                .thenReturn(1L);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        limiter.consume("image", 7L);
        verify(redis, times(2)).execute(any(RedisScript.class), any(List.class),
                any(String.class), any(String.class));
        verify(redis, never()).execute(any(RedisScript.class), any(List.class),
                any(String.class), eq("30"));
    }

    @Test
    void refundDecrementsBothUserAndGlobalCounters() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        new AiUsageLimiter(redis, 30, 1000).refund("parse", 7L);
        verify(redis, times(2)).execute(any(RedisScript.class), any(List.class));
    }

    @Test
    void admissionRejectsWhenRedisScriptReportsSlotTaken() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class),
                any(String.class), any(String.class))).thenReturn(0L);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        assertEquals(ErrorCode.FORBIDDEN, assertThrows(BusinessException.class,
                () -> limiter.acquire(7L)).getErrorCode());
    }

    @Test
    void admissionPassesPerUserAndGlobalLimitsAndTtlToRedis() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class),
                any(String.class), any(String.class))).thenReturn(1L);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        try (var permit = limiter.acquire(7L)) {
            org.junit.jupiter.api.Assertions.assertNotNull(permit);
        }
        var captor = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(redis).execute(any(RedisScript.class), any(List.class), captor.capture(),
                captor.capture(), captor.capture());
        assertEquals("1", captor.getAllValues().get(0));
        assertEquals("4", captor.getAllValues().get(1));
        assertEquals("300", captor.getAllValues().get(2));
    }

    @Test
    void admissionThrowsSystemErrorWhenRedisFails() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class),
                any(String.class), any(String.class))).thenThrow(new RuntimeException("redis down"));
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        assertEquals(ErrorCode.SYSTEM_ERROR, assertThrows(BusinessException.class,
                () -> limiter.acquire(7L)).getErrorCode());
    }

    @Test
    void permitCloseReleasesSlotAndIsIdempotent() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.execute(any(RedisScript.class), any(List.class), any(String.class),
                any(String.class), any(String.class))).thenReturn(1L);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        var permit = limiter.acquire(7L);
        permit.close();
        permit.close(); // second close must not release again
        // One ADMIT (5-arg) + one RELEASE (3-arg) only.
        verify(redis, times(1)).execute(any(RedisScript.class), any(List.class),
                any(String.class), any(String.class), any(String.class));
        verify(redis, times(1)).execute(any(RedisScript.class), any(List.class));
    }

    @Test
    void invalidConcurrentTtlIsRejectedBeforeAdmission() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        AiUsageLimiter limiter = new AiUsageLimiter(redis, 30, 1000);
        org.springframework.test.util.ReflectionTestUtils.setField(limiter, "concurrentTtlSeconds", 0L);
        assertEquals(ErrorCode.SYSTEM_ERROR, assertThrows(BusinessException.class,
                () -> limiter.acquire(7L)).getErrorCode());
        verify(redis, never()).execute(any(RedisScript.class), any(List.class));
    }
}
