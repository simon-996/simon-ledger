package com.simon.ledger.service.impl;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

public record AiParsingContext(
        String text,
        String ledgerName,
        String currencyCode,
        ZoneId zone,
        LocalDate referenceDate,
        List<PersonCandidate> people,
        List<String> expenseCategories,
        List<String> incomeCategories,
        List<String> supportedCurrencies,
        Map<String, String> personAliases,
        Map<String, String> categoryPreferences) {

    public AiParsingContext {
        people = List.copyOf(people);
        expenseCategories = List.copyOf(expenseCategories);
        incomeCategories = List.copyOf(incomeCategories);
        supportedCurrencies = List.copyOf(supportedCurrencies);
        personAliases = personAliases == null ? Map.of() : Map.copyOf(personAliases);
        categoryPreferences = categoryPreferences == null ? Map.of() : Map.copyOf(categoryPreferences);
    }

    /** Backward-compatible constructor: older call sites only know the ledger base currency. */
    public AiParsingContext(String text, String ledgerName, String currencyCode, ZoneId zone,
                            LocalDate referenceDate, List<PersonCandidate> people,
                            List<String> expenseCategories, List<String> incomeCategories) {
        this(text, ledgerName, currencyCode, zone, referenceDate, people, expenseCategories,
                incomeCategories, defaultCurrencies(currencyCode), Map.of(), Map.of());
    }

    /** Backward-compatible constructor with an explicit supported-currency list. */
    public AiParsingContext(String text, String ledgerName, String currencyCode, ZoneId zone,
                            LocalDate referenceDate, List<PersonCandidate> people,
                            List<String> expenseCategories, List<String> incomeCategories,
                            List<String> supportedCurrencies) {
        this(text, ledgerName, currencyCode, zone, referenceDate, people, expenseCategories,
                incomeCategories, supportedCurrencies, Map.of(), Map.of());
    }

    private static List<String> defaultCurrencies(String currencyCode) {
        var codes = new LinkedHashSet<String>();
        codes.add("CNY");
        if (currencyCode != null && !currencyCode.isBlank()) codes.add(currencyCode);
        return List.copyOf(codes);
    }

    public record PersonCandidate(String uuid, String name, boolean self) {}

    public Map<String, Object> providerInput() {
        Map<String, Object> input = new java.util.LinkedHashMap<>();
        input.put("text", text);
        input.put("ledgerName", ledgerName);
        input.put("defaultCurrency", currencyCode);
        input.put("supportedCurrencies", supportedCurrencies);
        input.put("zone", zone.getId());
        input.put("referenceDate", referenceDate.toString());
        input.put("people", people.stream()
                .map(person -> Map.of("name", person.name(), "isSelf", person.self()))
                .toList());
        input.put("expenseCategories", expenseCategories);
        input.put("incomeCategories", incomeCategories);
        input.put("defaultSplitMode", "EQUAL");

        Map<String, String> nameByUuid = new java.util.HashMap<>();
        people.forEach(person -> nameByUuid.put(person.uuid(), person.name()));
        input.put("personAliases", personAliases.entrySet().stream()
                .map(entry -> Map.of("sourceName", entry.getKey(),
                        "personName", nameByUuid.getOrDefault(entry.getValue(), entry.getValue())))
                .toList());
        input.put("categoryPreferences", categoryPreferences.entrySet().stream()
                .map(entry -> Map.of("original", entry.getKey(), "final", entry.getValue()))
                .toList());
        return input;
    }
}
