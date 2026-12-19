package com.simon.ledger.service.impl;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.simon.ledger.entity.AiLearningPreference;
import com.simon.ledger.mapper.AiLearningPreferenceMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Persists learned per-ledger/per-member preferences: nickname-to-person aliases and
 * original-suggestion-to-final-category mappings. Rows are always scoped by
 * ledger_id + user_id, so a preference never leaks across ledgers or members.
 */
@Service
@RequiredArgsConstructor
public class AiLearningPreferenceService {

    private static final int MAX_ROWS_PER_LEDGER_USER_KIND = 200;
    private static final int MAX_VALUE_LENGTH = 64;

    private final AiLearningPreferenceMapper mapper;

    public void recordAlias(Long ledgerId, Long userId, String sourceName, String personUuid) {
        record(ledgerId, userId, AiLearningPreference.KIND_PERSON_ALIAS, sourceName, personUuid);
    }

    public void recordCategory(Long ledgerId, Long userId, String sourceValue, String targetValue) {
        record(ledgerId, userId, AiLearningPreference.KIND_CATEGORY, sourceValue, targetValue);
    }

    /** Normalized source name -> member uuid, scoped to the ledger and member. */
    public Map<String, String> aliases(Long ledgerId, Long userId) {
        return load(ledgerId, userId, AiLearningPreference.KIND_PERSON_ALIAS);
    }

    /** Original category suggestion -> final category, scoped to the ledger and member. */
    public Map<String, String> categoryPreferences(Long ledgerId, Long userId) {
        return load(ledgerId, userId, AiLearningPreference.KIND_CATEGORY);
    }

    private void record(Long ledgerId, Long userId, String kind, String source, String target) {
        if (ledgerId == null || userId == null) return;
        String sourceValue = trim(source);
        String targetValue = trim(target);
        if (sourceValue == null || targetValue == null) return;
        if (sourceValue.codePointCount(0, sourceValue.length()) > MAX_VALUE_LENGTH
                || targetValue.codePointCount(0, targetValue.length()) > MAX_VALUE_LENGTH) {
            return;
        }
        AiLearningPreference existing = mapper.selectOne(Wrappers.<AiLearningPreference>lambdaQuery()
                .eq(AiLearningPreference::getLedgerId, ledgerId)
                .eq(AiLearningPreference::getUserId, userId)
                .eq(AiLearningPreference::getKind, kind)
                .eq(AiLearningPreference::getSourceValue, sourceValue));
        if (existing != null) {
            existing.setHitCount(existing.getHitCount() == null ? 1 : existing.getHitCount() + 1);
            mapper.updateById(existing);
            return;
        }
        Long count = mapper.selectCount(Wrappers.<AiLearningPreference>lambdaQuery()
                .eq(AiLearningPreference::getLedgerId, ledgerId)
                .eq(AiLearningPreference::getUserId, userId)
                .eq(AiLearningPreference::getKind, kind));
        if (count != null && count >= MAX_ROWS_PER_LEDGER_USER_KIND) return;

        AiLearningPreference preference = new AiLearningPreference();
        preference.setLedgerId(ledgerId);
        preference.setUserId(userId);
        preference.setKind(kind);
        preference.setSourceValue(sourceValue);
        preference.setTargetValue(targetValue);
        preference.setHitCount(1);
        mapper.insert(preference);
    }

    private Map<String, String> load(Long ledgerId, Long userId, String kind) {
        Map<String, String> result = new LinkedHashMap<>();
        if (ledgerId == null || userId == null) return result;
        List<AiLearningPreference> rows = mapper.selectList(Wrappers.<AiLearningPreference>lambdaQuery()
                .eq(AiLearningPreference::getLedgerId, ledgerId)
                .eq(AiLearningPreference::getUserId, userId)
                .eq(AiLearningPreference::getKind, kind));
        for (AiLearningPreference row : rows) {
            String key = AiPersonMatcher.normalize(row.getSourceValue());
            String target = trim(row.getTargetValue());
            if (!key.isBlank() && target != null) result.put(key, target);
        }
        return result;
    }

    private static String trim(String value) {
        if (value == null) return null;
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}
