package com.simon.ledger.dto.resp;

import lombok.Data;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

@Data
public class AdminAiUsageResp {

    private long parseUsed;
    private long parseLimit;
    private long transcribeUsed;
    private long transcribeLimit;
    private long userDailyLimit;
    private long aiEnabledUserCount;
    private boolean killSwitchEnabled;
    private LocalDateTime generatedAt;

    // Day-dimension AI quality metrics (see AiMetricsRecorder).
    private long parseSuccessCount;
    private long parseFailureCount;
    private double parseSuccessRate;
    private long confirmedDraftCount;
    private long editedDraftCount;
    private double editRate;
    private double avgLatencyMs;
    private long totalTokens;

    private List<ActiveUser> topUsers = new ArrayList<>();

    @Data
    public static class ActiveUser {
        private String userUuid;
        private String nickname;
        private String account;
        private long parseCount;
        private long transcribeCount;
        private long totalCount;
    }
}
