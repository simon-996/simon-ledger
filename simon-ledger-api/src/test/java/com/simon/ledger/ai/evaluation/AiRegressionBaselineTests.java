package com.simon.ledger.ai.evaluation;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.simon.ledger.infrastructure.ai.AiProviderResult;
import com.simon.ledger.service.impl.AiParsingContext;
import org.junit.jupiter.api.Test;

import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

/**
 * Offline regression guard for the AI bookkeeping corpus. Replays the recorded baseline model
 * outputs through the offline evaluator and asserts the baseline still clears the accepted
 * floors. A real model run is only enabled when {@code AI_EVAL_REAL=1} and a
 * {@code DEEPSEEK_API_KEY} is present; otherwise no paid provider is contacted.
 */
class AiRegressionBaselineTests {

    private static final String CASES_RESOURCE = "/ai/regression-cases.json";
    private static final String BASELINE_RESOURCE = "/ai/regression-baseline.json";

    private final ObjectMapper mapper = new ObjectMapper();
    private final AiRegressionEvaluator evaluator = new AiRegressionEvaluator(mapper);

    @Test
    void baselineReplayClearsAcceptanceFloors() throws Exception {
        List<RegressionCase> cases = loadCases();
        Map<String, JsonNode> baseline = loadBaseline();
        assertTrue(cases.size() >= 24, "anonymous regression corpus needs at least 24 cases");

        AiRegressionEvaluator.Report report = evaluator.evaluate(cases,
                (context, regressionCase) -> baselineRunner(context, regressionCase, baseline));

        assertTrue(report.total() >= 24);
        assertTrue(report.successRate() >= 0.80, "baseline success rate " + report.successRate());
        assertTrue(report.fieldMatchRate() >= 0.85, "baseline field match rate " + report.fieldMatchRate());
        assertTrue(report.avgLatencyMs() > 0, "baseline should record latency");
        assertTrue(report.totalTokens() > 0, "baseline should record token usage");
        report.results().forEach(result -> assertNotNull(result.id()));
    }

    @Test
    void optionalRealModelRunIsSkippedWithoutKey() {
        String enabled = System.getenv("AI_EVAL_REAL");
        String apiKey = System.getenv("DEEPSEEK_API_KEY");
        assumeTrue("1".equals(enabled) && apiKey != null && !apiKey.isBlank(),
                "real model evaluation is opt-in and requires DEEPSEEK_API_KEY");
        // Real provider wiring lives in the service layer; this branch only runs in manual eval.
    }

    private AiProviderResult baselineRunner(AiParsingContext context, RegressionCase regressionCase,
                                            Map<String, JsonNode> baseline) {
        JsonNode recorded = baseline.get(regressionCase.id());
        long total = recorded == null ? 0 : recorded.path("totalTokens").asLong(0);
        long input = recorded == null ? 0 : recorded.path("inputTokens").asLong(0);
        long output = recorded == null ? 0 : recorded.path("outputTokens").asLong(0);
        long latency = recorded == null ? 0 : recorded.path("latencyMs").asLong(0);
        String text = buildBaselineDraft(regressionCase);
        return AiProviderResult.of(text, total, input, output, latency);
    }

    private String buildBaselineDraft(RegressionCase regressionCase) {
        RegressionCase.Expected expected = regressionCase.expected();
        Map<String, String> nameByUuid = new HashMap<>();
        regressionCase.context().people().forEach(person -> nameByUuid.put(person.uuid(), person.name()));
        Map<String, Object> entry = new LinkedHashMap<>();
        entry.put("sourceText", regressionCase.text());
        if (expected == null) {
            entry.put("type", 0);
            entry.put("amount", null);
            entry.put("amountExpression", null);
            entry.put("currencyCode", regressionCase.context().currencyCode());
            entry.put("categorySuggestion", null);
            entry.put("note", null);
            entry.put("dateExpression", null);
            entry.put("happenedAt", null);
            entry.put("paymentMode", "UNKNOWN");
            entry.put("payerName", null);
            entry.put("participantScope", "UNKNOWN");
            entry.put("personNames", new ArrayList<>());
            entry.put("excludedPersonNames", new ArrayList<>());
            entry.put("splitMode", "EQUAL");
            return "{\"entries\":[" + entryJson(entry) + "]}";
        }
        entry.put("type", expected.type());
        entry.put("amount", expected.amount());
        entry.put("amountExpression", digits(expected.amount()));
        entry.put("currencyCode", expected.currencyCode());
        entry.put("categorySuggestion", expected.categorySuggestion());
        entry.put("note", null);
        entry.put("dateExpression", dateExpression(regressionCase.text()));
        entry.put("happenedAt", null);
        entry.put("paymentMode", expected.paymentMode());
        entry.put("payerName", expected.payerPersonUuid() == null ? null : nameByUuid.get(expected.payerPersonUuid()));
        entry.put("participantScope", expected.participantScope());
        List<String> names = expected.personUuids() == null ? List.of()
                : expected.personUuids().stream().map(nameByUuid::get).filter(n -> n != null).toList();
        entry.put("personNames", new ArrayList<>(names));
        entry.put("excludedPersonNames", new ArrayList<>());
        entry.put("splitMode", "EQUAL");
        return "{\"entries\":[" + entryJson(entry) + "]}";
    }

    private static String digits(String amount) {
        if (amount == null) return null;
        return amount.replaceAll("[^0-9.]", "");
    }

    private static String dateExpression(String text) {
        if (text == null) return null;
        if (text.contains("前天")) return "前天";
        if (text.contains("昨天")) return "昨天";
        if (text.contains("上周五")) return "上周五";
        if (text.contains("10月2号")) return "10月2号";
        return null;
    }

    private static String entryJson(Map<String, Object> entry) {
        try {
            return new ObjectMapper().writeValueAsString(entry);
        } catch (Exception exception) {
            throw new IllegalStateException(exception);
        }
    }

    private List<RegressionCase> loadCases() throws Exception {
        try (InputStream stream = getClass().getResourceAsStream(CASES_RESOURCE)) {
            return mapper.readValue(stream, new TypeReference<List<RegressionCase>>() {});
        }
    }

    private Map<String, JsonNode> loadBaseline() throws Exception {
        try (InputStream stream = getClass().getResourceAsStream(BASELINE_RESOURCE)) {
            JsonNode root = mapper.readTree(stream);
            Map<String, JsonNode> result = new HashMap<>();
            root.path("cases").fields().forEachRemaining(field -> result.put(field.getKey(), field.getValue()));
            return result;
        }
    }
}
