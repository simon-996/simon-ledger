package com.simon.ledger.infrastructure.ai;

/**
 * Provider output plus token usage reported by the Responses API. Token totals are
 * aggregated for day-dimension metrics; raw provider bodies are never persisted.
 */
public record AiProviderResult(String text, long totalTokens, long inputTokens, long outputTokens,
                                long latencyMs) {

    public AiProviderResult(String text, long totalTokens, long inputTokens, long outputTokens) {
        this(text, totalTokens, inputTokens, outputTokens, 0);
    }

    public static AiProviderResult of(String text, long totalTokens, long inputTokens, long outputTokens,
                                      long latencyMs) {
        return new AiProviderResult(text, totalTokens, inputTokens, outputTokens, latencyMs);
    }

    public static AiProviderResult textOnly(String text) {
        return new AiProviderResult(text, 0, 0, 0, 0);
    }
}
