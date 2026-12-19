package com.simon.ledger.service.impl;

import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.Map;

/**
 * Day-dimension AI usage metrics stored in Redis. Counters are observational: a Redis
 * hiccup must not mask the original provider or validation error, so recording failures
 * are swallowed and logged elsewhere.
 */
@Component
public class AiMetricsRecorder {

    private static final ZoneId ZONE = ZoneId.of("Asia/Shanghai");
    private static final String KEY_PREFIX = "ai:metrics:";

    private static final String FIELD_SUCCESS = "parseSuccessCount";
    private static final String FIELD_FAILURE = "parseFailureCount";
    private static final String FIELD_CONFIRMED = "confirmedDraftCount";
    private static final String FIELD_EDITED = "editedDraftCount";
    private static final String FIELD_SKIPPED = "skippedDraftCount";
    private static final String FIELD_LATENCY_TOTAL = "latencyTotalMs";
    private static final String FIELD_LATENCY_COUNT = "latencyCount";
    private static final String FIELD_TOKENS = "totalTokens";

    private final StringRedisTemplate redis;

    public AiMetricsRecorder(StringRedisTemplate redis) {
        this.redis = redis;
    }

    public void recordParse(boolean success, long latencyMs, long tokens) {
        try {
            String key = dayKey();
            if (success) {
                redis.opsForHash().increment(key, FIELD_SUCCESS, 1);
                redis.opsForHash().increment(key, FIELD_LATENCY_TOTAL, Math.max(0, latencyMs));
                redis.opsForHash().increment(key, FIELD_LATENCY_COUNT, 1);
            } else {
                redis.opsForHash().increment(key, FIELD_FAILURE, 1);
            }
            if (tokens > 0) {
                redis.opsForHash().increment(key, FIELD_TOKENS, tokens);
            }
            redis.expire(key, Duration.ofSeconds(ttlSeconds()));
        } catch (RuntimeException ignored) {
            // Metrics are best-effort; never break the user's bookkeeping flow.
        }
    }

    public void recordFeedback(String outcome, boolean edited) {
        try {
            String key = dayKey();
            if ("CONFIRMED".equals(outcome)) {
                redis.opsForHash().increment(key, FIELD_CONFIRMED, 1);
                if (edited) {
                    redis.opsForHash().increment(key, FIELD_EDITED, 1);
                }
            } else if ("SKIPPED".equals(outcome)) {
                redis.opsForHash().increment(key, FIELD_SKIPPED, 1);
            }
            redis.expire(key, Duration.ofSeconds(ttlSeconds()));
        } catch (RuntimeException ignored) {
            // Best-effort feedback metrics.
        }
    }

    public Snapshot snapshot() {
        long success = 0;
        long failure = 0;
        long confirmed = 0;
        long edited = 0;
        long latencyTotal = 0;
        long latencyCount = 0;
        long tokens = 0;
        try {
            Map<java.lang.Object, java.lang.Object> hash = redis.opsForHash().entries(dayKey());
            success = readLong(hash, FIELD_SUCCESS);
            failure = readLong(hash, FIELD_FAILURE);
            confirmed = readLong(hash, FIELD_CONFIRMED);
            edited = readLong(hash, FIELD_EDITED);
            latencyTotal = readLong(hash, FIELD_LATENCY_TOTAL);
            latencyCount = readLong(hash, FIELD_LATENCY_COUNT);
            tokens = readLong(hash, FIELD_TOKENS);
        } catch (RuntimeException ignored) {
            // Fall back to zeroed metrics when Redis is unavailable.
        }
        long total = success + failure;
        double successRate = total == 0 ? 0d : round4((double) success / total);
        double editRate = confirmed == 0 ? 0d : round4((double) edited / confirmed);
        double avgLatency = latencyCount == 0 ? 0d : Math.round((double) latencyTotal / latencyCount * 10) / 10.0;
        return new Snapshot(success, failure, successRate, confirmed, edited, editRate, avgLatency, tokens);
    }

    private static long readLong(Map<java.lang.Object, java.lang.Object> hash, String field) {
        Object value = hash.get(field);
        if (value == null) return 0;
        try {
            return Long.parseLong(value.toString());
        } catch (NumberFormatException exception) {
            return 0;
        }
    }

    private static double round4(double value) {
        return Math.round(value * 10000.0) / 10000.0;
    }

    private String dayKey() {
        return KEY_PREFIX + LocalDate.now(ZONE).format(DateTimeFormatter.BASIC_ISO_DATE);
    }

    private long ttlSeconds() {
        var now = java.time.ZonedDateTime.now(ZONE);
        var endOfDay = LocalDate.now(ZONE).plusDays(1).atStartOfDay(ZONE);
        return Math.max(60, Duration.between(now, endOfDay).getSeconds() + 60);
    }

    public record Snapshot(long parseSuccessCount, long parseFailureCount, double parseSuccessRate,
                            long confirmedDraftCount, long editedDraftCount, double editRate,
                            double avgLatencyMs, long totalTokens) {
    }
}
