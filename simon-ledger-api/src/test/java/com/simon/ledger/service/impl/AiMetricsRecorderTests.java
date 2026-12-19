package com.simon.ledger.service.impl;

import org.junit.jupiter.api.Test;
import org.springframework.data.redis.core.HashOperations;
import org.springframework.data.redis.core.StringRedisTemplate;

import java.util.HashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class AiMetricsRecorderTests {

    @Test
    void aggregatesSuccessFailureFeedbackLatencyAndTokens() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        HashOperations<String, Object, Object> hash = mock(HashOperations.class);
        when(redis.opsForHash()).thenReturn(hash);

        Map<Object, Object> stored = new HashMap<>();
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
        recorder.recordParse(true, 420, 200);
        recorder.recordParse(false, 300, 80);
        recorder.recordFeedback("CONFIRMED", true);
        recorder.recordFeedback("SKIPPED", false);

        AiMetricsRecorder.Snapshot snapshot = recorder.snapshot();
        assertEquals(1, snapshot.parseSuccessCount());
        assertEquals(1, snapshot.parseFailureCount());
        assertEquals(0.5, snapshot.parseSuccessRate());
        assertEquals(1, snapshot.confirmedDraftCount());
        assertEquals(1, snapshot.editedDraftCount());
        assertEquals(1.0, snapshot.editRate());
        assertEquals(420.0, snapshot.avgLatencyMs());
        assertEquals(280, snapshot.totalTokens());
    }

    @Test
    void emptyRedisReturnsZeroedMetrics() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        HashOperations<String, Object, Object> hash = mock(HashOperations.class);
        when(redis.opsForHash()).thenReturn(hash);
        when(hash.entries(anyString())).thenReturn(Map.of());

        AiMetricsRecorder.Snapshot snapshot = new AiMetricsRecorder(redis).snapshot();
        assertEquals(0, snapshot.parseSuccessCount());
        assertEquals(0, snapshot.parseFailureCount());
        assertEquals(0.0, snapshot.parseSuccessRate());
        assertEquals(0, snapshot.confirmedDraftCount());
        assertEquals(0, snapshot.editedDraftCount());
        assertEquals(0.0, snapshot.editRate());
        assertEquals(0.0, snapshot.avgLatencyMs());
        assertEquals(0, snapshot.totalTokens());
    }

    @Test
    void redisFailuresDoNotPropagate() {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        when(redis.opsForHash()).thenThrow(new RuntimeException("redis down"));
        AiMetricsRecorder recorder = new AiMetricsRecorder(redis);
        recorder.recordParse(true, 100, 10); // must not throw
        recorder.recordFeedback("CONFIRMED", false);
        AiMetricsRecorder.Snapshot snapshot = recorder.snapshot();
        assertEquals(0, snapshot.parseSuccessCount());
    }
}
