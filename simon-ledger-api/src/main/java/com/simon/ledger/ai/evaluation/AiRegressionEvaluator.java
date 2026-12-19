package com.simon.ledger.ai.evaluation;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.simon.ledger.infrastructure.ai.AiProviderResult;
import com.simon.ledger.service.impl.AiParsingContext;
import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Offline evaluator for the AI bookkeeping regression corpus. It parses each model output's
 * draft JSON, compares the first entry against the anonymous expected fixture, and aggregates
 * success rate, field match rate (an edit-rate proxy), average latency and total token
 * consumption. The runtime semantic validator remains the production gate; this layer only
 * measures offline quality against recorded baselines. No paid provider is called unless a
 * runner explicitly wires one up.
 */
@Component
public class AiRegressionEvaluator {

    private final ObjectMapper mapper;

    public AiRegressionEvaluator(ObjectMapper mapper) {
        this.mapper = mapper;
    }

    /** Supplies model output for a built context. Implementations decide whether to call a provider. */
    public interface ModelRunner {
        AiProviderResult run(AiParsingContext context, RegressionCase regressionCase);
    }

    public record CaseResult(String id, String scenario, boolean expectedFailure, boolean passed,
                            boolean parseable, Map<String, Boolean> fieldMatches,
                            double fieldMatchRate, long latencyMs, long tokens, String error) {
    }

    public record Report(int total, int passed, double successRate, double fieldMatchRate,
                         double avgLatencyMs, long totalTokens, List<CaseResult> results) {
    }

    public Report evaluate(List<RegressionCase> cases, ModelRunner runner) {
        List<CaseResult> results = new ArrayList<>();
        int passed = 0;
        long latencyTotal = 0;
        long tokensTotal = 0;
        double fieldMatchTotal = 0;
        for (RegressionCase regressionCase : cases) {
            CaseResult result = evaluateOne(regressionCase, runner);
            results.add(result);
            if (result.passed()) passed++;
            latencyTotal += result.latencyMs();
            tokensTotal += result.tokens();
            fieldMatchTotal += result.fieldMatchRate();
        }
        int total = cases.size();
        double successRate = total == 0 ? 0d : round4((double) passed / total);
        double fieldMatchRate = total == 0 ? 0d : round4(fieldMatchTotal / total);
        double avgLatency = total == 0 ? 0d : Math.round((double) latencyTotal / total * 10) / 10.0;
        return new Report(total, passed, successRate, fieldMatchRate, avgLatency, tokensTotal, results);
    }

    private CaseResult evaluateOne(RegressionCase regressionCase, ModelRunner runner) {
        AiParsingContext context = toContext(regressionCase);
        AiProviderResult output;
        try {
            output = runner.run(context, regressionCase);
        } catch (RuntimeException exception) {
            boolean expectedFailure = regressionCase.failure() != null;
            return new CaseResult(regressionCase.id(), regressionCase.scenario(), expectedFailure,
                    expectedFailure, false, Map.of(), 0d, 0, 0, safeMessage(exception));
        }
        long tokens = output == null ? 0 : output.totalTokens();
        long latency = output == null ? 0 : output.latencyMs();
        JsonNode entry = firstEntry(output == null ? null : output.text());
        boolean parseable = entry != null;
        RegressionCase.Expected expected = regressionCase.expected();
        boolean expectedFailure = regressionCase.failure() != null;

        if (expectedFailure) {
            boolean passed = !parseable || entry.path("amount").asText("").isBlank();
            return new CaseResult(regressionCase.id(), regressionCase.scenario(), true,
                    passed, parseable, Map.of(), 0d, latency, tokens, null);
        }
        if (!parseable) {
            return new CaseResult(regressionCase.id(), regressionCase.scenario(), false,
                    false, false, Map.of(), 0d, latency, tokens, "draft entries missing");
        }
        Map<String, Boolean> matches = matchFields(expected, entry, regressionCase);
        long checked = matches.size();
        long matched = matches.values().stream().filter(Boolean::booleanValue).count();
        double fieldMatchRate = checked == 0 ? 1d : round4((double) matched / checked);
        boolean passed = expected == null || fieldMatchRate >= 0.7;
        return new CaseResult(regressionCase.id(), regressionCase.scenario(), false,
                passed, true, matches, fieldMatchRate, latency, tokens, null);
    }

    private JsonNode firstEntry(String text) {
        if (text == null || text.isBlank()) return null;
        try {
            JsonNode root = mapper.readTree(text);
            JsonNode entries = root.path("entries");
            if (!entries.isArray() || entries.isEmpty()) return null;
            return entries.get(0);
        } catch (Exception exception) {
            return null;
        }
    }

    private Map<String, Boolean> matchFields(RegressionCase.Expected expected, JsonNode entry,
                                            RegressionCase regressionCase) {
        Map<String, Boolean> matches = new LinkedHashMap<>();
        if (expected == null) return matches;
        Map<String, String> nameByUuid = new LinkedHashMap<>();
        regressionCase.context().people().forEach(person -> nameByUuid.put(person.uuid(), person.name()));

        matches.put("type", expected.type() == null || expected.type().equals(entry.path("type").asInt(-1)));
        matches.put("amount", expected.amount() == null
                || expected.amount().equals(normalizeAmount(entry.path("amount").asText(null))));
        matches.put("currencyCode", expected.currencyCode() == null
                || expected.currencyCode().equals(entry.path("currencyCode").asText(null)));
        matches.put("categorySuggestion", expected.categorySuggestion() == null
                || expected.categorySuggestion().equals(entry.path("categorySuggestion").asText(null)));
        matches.put("paymentMode", expected.paymentMode() == null
                || expected.paymentMode().equals(entry.path("paymentMode").asText(null)));
        String expectedPayerName = expected.payerPersonUuid() == null ? null
                : nameByUuid.get(expected.payerPersonUuid());
        matches.put("payerName", expectedPayerName == null
                || expectedPayerName.equals(entry.path("payerName").asText(null)));
        matches.put("participantScope", expected.participantScope() == null
                || expected.participantScope().equals(entry.path("participantScope").asText(null)));
        Set<String> expectedNames = expected.personUuids() == null ? Set.of()
                : expected.personUuids().stream().map(nameByUuid::get).filter(n -> n != null).collect(LinkedHashSet::new, Set::add, Set::addAll);
        Set<String> actualNames = new LinkedHashSet<>();
        entry.path("personNames").forEach(node -> actualNames.add(node.asText()));
        matches.put("personNames", expected.personUuids() == null || expectedNames.equals(actualNames));
        return matches;
    }

    private AiParsingContext toContext(RegressionCase regressionCase) {
        RegressionCase.RegressionContext context = regressionCase.context();
        List<AiParsingContext.PersonCandidate> candidates = context.people().stream()
                .map(person -> new AiParsingContext.PersonCandidate(person.uuid(), person.name(), person.self()))
                .toList();
        LocalDate referenceDate = LocalDate.parse(context.referenceDate());
        ZoneId zone = ZoneId.of(context.zone());
        List<String> supported = new ArrayList<>();
        supported.add("CNY");
        if (context.currencyCode() != null && !supported.contains(context.currencyCode())) {
            supported.add(context.currencyCode());
        }
        return new AiParsingContext(regressionCase.text(), "回归账本", context.currencyCode(), zone,
                referenceDate, candidates, context.expenseCategories(), context.incomeCategories(),
                supported, Map.of(), Map.of());
    }

    private static String normalizeAmount(String amount) {
        if (amount == null) return null;
        try {
            return new BigDecimal(amount).setScale(2).toPlainString();
        } catch (NumberFormatException exception) {
            return amount;
        }
    }

    private static String safeMessage(RuntimeException exception) {
        return exception.getMessage() == null ? exception.getClass().getSimpleName() : exception.getMessage();
    }

    private static double round4(double value) {
        return Math.round(value * 10000.0) / 10000.0;
    }
}
