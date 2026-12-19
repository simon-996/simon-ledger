package com.simon.ledger.ai.evaluation;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

import java.util.List;

/**
 * Anonymous regression case loaded from the offline corpus. Contains no real user, phone,
 * account or name; people are synthetic candidates with fixed UUIDs and a fixed reference date.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record RegressionCase(String id, String text, String scenario,
                            RegressionContext context, Expected expected, String failure) {

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record RegressionContext(String referenceDate, String zone, String currencyCode,
                                    List<Person> people, List<String> expenseCategories,
                                    List<String> incomeCategories) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Person(String uuid, String name, boolean self) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Expected(Integer type, String amount, String currencyCode, String categorySuggestion,
                           String paymentMode, String payerPersonUuid, String participantScope,
                           List<String> personUuids, String happenedAt, String datePrecision,
                           List<String> issueCodes) {
    }
}
