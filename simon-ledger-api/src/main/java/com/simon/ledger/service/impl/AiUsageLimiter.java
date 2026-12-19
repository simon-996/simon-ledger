package com.simon.ledger.service.impl;

import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.exception.BusinessException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.redis.core.Cursor;
import org.springframework.data.redis.core.ScanOptions;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.LocalDate;
import java.time.ZonedDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

@Component
public class AiUsageLimiter {
    private static final ZoneId ZONE = ZoneId.of("Asia/Shanghai");
    private static final String KILL_SWITCH_KEY = "ai:kill-switch";
    private static final String CONCURRENT_USER_PREFIX = "ai:concurrent:user:";
    private static final String CONCURRENT_GLOBAL_KEY = "ai:concurrent:global";
    private static final DefaultRedisScript<Long> INCREMENT = new DefaultRedisScript<>(
            "local n=tonumber(redis.call('GET',KEYS[1]) or '0'); "
                    + "if n>=tonumber(ARGV[2]) then return 0 end; "
                    + "n=redis.call('INCR',KEYS[1]); if n==1 then redis.call('EXPIRE',KEYS[1],ARGV[1]); end; "
                    + "return 1", Long.class);
    private static final DefaultRedisScript<Long> DECREMENT = new DefaultRedisScript<>(
            "local n=tonumber(redis.call('GET',KEYS[1]) or '0'); "
                    + "if n>0 then redis.call('DECR',KEYS[1]) end; return 1", Long.class);
    /**
     * Cluster-wide concurrent admission. Atomically checks the per-user and global counters,
     * then increments both with a TTL so a crashed instance cannot leak a permit forever.
     * ARGV: userLimit, globalLimit, ttlSeconds. Returns 1 admitted, 0 rejected.
     */
    private static final DefaultRedisScript<Long> ADMIT = new DefaultRedisScript<>(
            "local userCount=tonumber(redis.call('GET',KEYS[1]) or '0'); "
                    + "local globalCount=tonumber(redis.call('GET',KEYS[2]) or '0'); "
                    + "if userCount>=tonumber(ARGV[1]) or globalCount>=tonumber(ARGV[2]) then return 0 end; "
                    + "redis.call('INCR',KEYS[1]); redis.call('INCR',KEYS[2]); "
                    + "redis.call('EXPIRE',KEYS[1],ARGV[3]); redis.call('EXPIRE',KEYS[2],ARGV[3]); "
                    + "return 1", Long.class);
    /** Idempotent release: decrement both counters but never below zero. */
    private static final DefaultRedisScript<Long> RELEASE = new DefaultRedisScript<>(
            "local userCount=tonumber(redis.call('GET',KEYS[1]) or '0'); "
                    + "if userCount>0 then redis.call('DECR',KEYS[1]) end; "
                    + "local globalCount=tonumber(redis.call('GET',KEYS[2]) or '0'); "
                    + "if globalCount>0 then redis.call('DECR',KEYS[2]) end; return 1", Long.class);
    private final StringRedisTemplate redis;
    private final int perUserLimit;
    private final int globalLimit;
    @Value("${ledger.ai.daily-image-user-limit:10}") private int imageUserLimit = 10;
    @Value("${ledger.ai.daily-image-global-limit:200}") private int imageGlobalLimit = 200;
    @Value("${ledger.ai.concurrent-user-limit:1}") private int concurrentUserLimit = 1;
    @Value("${ledger.ai.concurrent-instance-limit:4}") private int concurrentInstanceLimit = 4;
    @Value("${ledger.ai.concurrent-ttl-seconds:300}") private long concurrentTtlSeconds = 300;

    /**
     * Cluster-wide admission is bounded and fail-fast; no queued request bodies accumulate.
     * The counters live in Redis so multiple instances share the same concurrent cap.
     */
    public Permit acquire(Long userId) {
        if (concurrentTtlSeconds <= 0) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 并发配置无效");
        }
        Long admitted;
        try {
            admitted = redis.execute(ADMIT,
                    List.of(CONCURRENT_USER_PREFIX + userId, CONCURRENT_GLOBAL_KEY),
                    Integer.toString(concurrentUserLimit), Integer.toString(concurrentInstanceLimit),
                    Long.toString(concurrentTtlSeconds));
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 服务暂不可用，请稍后重试");
        }
        if (admitted == null || admitted != 1L) {
            throw new BusinessException(ErrorCode.FORBIDDEN, "AI 请求正在处理中，请稍后重试");
        }
        return new Permit(userId);
    }

    public final class Permit implements AutoCloseable {
        private final Long userId;
        private boolean closed;

        private Permit(Long userId) { this.userId = userId; }

        @Override public void close() {
            if (closed) return;
            closed = true;
            try {
                redis.execute(RELEASE,
                        List.of(CONCURRENT_USER_PREFIX + userId, CONCURRENT_GLOBAL_KEY));
            } catch (RuntimeException ignored) {
                // The TTL reclaims a leaked permit; a failed release must not mask the original error.
            }
        }
    }

    public AiUsageLimiter(StringRedisTemplate redis,
                          @Value("${ledger.ai.daily-user-limit:30}") int perUserLimit,
                          @Value("${ledger.ai.daily-global-limit:1000}") int globalLimit) {
        this.redis = redis;
        this.perUserLimit = perUserLimit;
        this.globalLimit = globalLimit;
    }

    public void consume(String operation, Long userId) {
        validateOperation(operation);
        String day = LocalDate.now(ZONE).format(DateTimeFormatter.BASIC_ISO_DATE);
        long ttl = ttlSeconds();
        String userKey = userKey(operation, day, userId);
        if (!increment(userKey, ttl, perOperationUserLimit(operation))) {
            throw limitReached();
        }
        if (!increment(globalKey(operation, day), ttl, perOperationGlobalLimit(operation))) {
            decrement(userKey);
            throw limitReached();
        }
    }

    /**
     * Refunds one successful charge after the upstream provider or the draft
     * validator failed. Both counters are decremented atomically and never
     * below zero; a refund failure must not hide the original provider error.
     */
    public void refund(String operation, Long userId) {
        validateOperation(operation);
        String day = LocalDate.now(ZONE).format(DateTimeFormatter.BASIC_ISO_DATE);
        decrement(userKey(operation, day, userId));
        decrement(globalKey(operation, day));
    }

    public Limits remaining(Long userId) {
        String day = LocalDate.now(ZONE).format(DateTimeFormatter.BASIC_ISO_DATE);
        try {
            long parseUser = readLong(userKey("parse", day, userId));
            long parseGlobal = readLong(globalKey("parse", day));
            long transcribeUser = readLong(userKey("transcribe", day, userId));
            long transcribeGlobal = readLong(globalKey("transcribe", day));
            long imageUser = readLong(userKey("image", day, userId));
            long imageGlobal = readLong(globalKey("image", day));
            return new Limits(
                    remainingFor(parseUser, parseGlobal, perUserLimit, globalLimit),
                    remainingFor(transcribeUser, transcribeGlobal, perUserLimit, globalLimit),
                    remainingFor(imageUser, imageGlobal, imageUserLimit, imageGlobalLimit),
                    perUserLimit,
                    imageUserLimit);
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 配额读取失败，请稍后重试");
        }
    }

    private int remainingFor(long userUsed, long globalUsed, int userLimit, int globalLimit) {
        long userRemaining = Math.max(0, userLimit - userUsed);
        long globalRemaining = Math.max(0, globalLimit - globalUsed);
        return (int) Math.min(userRemaining, globalRemaining);
    }

    public boolean killSwitchEnabled() {
        try {
            return "1".equals(redis.opsForValue().get(KILL_SWITCH_KEY));
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 服务暂不可用，请稍后重试");
        }
    }

    public void setKillSwitch(boolean enabled) {
        try {
            if (enabled) {
                redis.opsForValue().set(KILL_SWITCH_KEY, "1");
            } else {
                redis.delete(KILL_SWITCH_KEY);
            }
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "熔断开关更新失败，请稍后重试");
        }
    }

    public Usage usageToday() {
        String day = LocalDate.now(ZONE).format(DateTimeFormatter.BASIC_ISO_DATE);
        try {
            long parseUsed = readLong("ai:parse:" + day + ":global");
            long transcribeUsed = readLong("ai:transcribe:" + day + ":global");
            Map<Long, long[]> counts = new HashMap<>();
            try (Cursor<String> cursor = redis.scan(ScanOptions.scanOptions()
                    .match("ai:*:" + day + ":user:*")
                    .count(1000)
                    .build())) {
                while (cursor.hasNext()) {
                    String key = cursor.next();
                    String[] parts = key.split(":");
                    if (parts.length != 5) continue;
                    Long userId;
                    long value;
                    try {
                        userId = Long.valueOf(parts[4]);
                        value = Long.parseLong(redis.opsForValue().get(key));
                    } catch (NumberFormatException | NullPointerException ignored) {
                        continue;
                    }
                    long[] entry = counts.computeIfAbsent(userId, ignored -> new long[2]);
                    if ("parse".equals(parts[1])) entry[0] = value;
                    if ("transcribe".equals(parts[1])) entry[1] = value;
                }
            }
            return new Usage(parseUsed, transcribeUsed, perUserLimit, globalLimit, counts);
        } catch (BusinessException exception) {
            throw exception;
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 用量统计暂时不可用，请稍后重试");
        }
    }

    private long readLong(String key) {
        String value = redis.opsForValue().get(key);
        return value == null ? 0 : Long.parseLong(value);
    }

    public record Usage(long parseUsed, long transcribeUsed, int perUserLimit, int globalLimit,
                        Map<Long, long[]> userCounts) {
    }

    public record Limits(int parseRemaining, int transcribeRemaining, int imageRemaining,
                         int dailyLimit, int imageDailyLimit) {
        public Limits(int parseRemaining, int transcribeRemaining, int dailyLimit) {
            this(parseRemaining, transcribeRemaining, dailyLimit, dailyLimit, dailyLimit);
        }
    }

    private void validateOperation(String operation) {
        if (!"parse".equals(operation) && !"transcribe".equals(operation)
                && !"image".equals(operation)) {
            throw new IllegalArgumentException("Unknown AI operation");
        }
    }

    private int perOperationUserLimit(String operation) {
        return "image".equals(operation) ? imageUserLimit : perUserLimit;
    }

    private int perOperationGlobalLimit(String operation) {
        return "image".equals(operation) ? imageGlobalLimit : globalLimit;
    }

    private String userKey(String operation, String day, Long userId) {
        return "ai:" + operation + ":" + day + ":user:" + userId;
    }

    private String globalKey(String operation, String day) {
        return "ai:" + operation + ":" + day + ":global";
    }

    private long ttlSeconds() {
        return Math.max(60, Duration.between(ZonedDateTime.now(ZONE),
                LocalDate.now(ZONE).plusDays(1).atStartOfDay(ZONE)).getSeconds() + 60);
    }

    private boolean increment(String key, long ttl, int max) {
        final Long result;
        try {
            result = redis.execute(INCREMENT, List.of(key), Long.toString(ttl), Integer.toString(max));
        } catch (RuntimeException exception) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 服务暂不可用，请稍后重试");
        }
        if (result == null) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 服务暂不可用，请稍后重试");
        }
        return result == 1L;
    }

    private void decrement(String key) {
        try {
            redis.execute(DECREMENT, List.of(key));
        } catch (RuntimeException ignored) {
            // A failed refund must not mask the original provider or validation error.
        }
    }

    private BusinessException limitReached() {
        return new BusinessException(ErrorCode.FORBIDDEN, "今日 AI 记账次数已用完");
    }
}
