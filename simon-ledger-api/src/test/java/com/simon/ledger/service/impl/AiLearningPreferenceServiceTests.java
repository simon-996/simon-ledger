package com.simon.ledger.service.impl;

import com.simon.ledger.entity.AiLearningPreference;
import com.simon.ledger.mapper.AiLearningPreferenceMapper;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class AiLearningPreferenceServiceTests {

    private final AiLearningPreferenceMapper mapper = mock(AiLearningPreferenceMapper.class);
    private final AiLearningPreferenceService service = new AiLearningPreferenceService(mapper);

    @Test
    void newAliasIsInsertedAndRepeatHitUpsertsCount() {
        when(mapper.selectOne(any())).thenReturn(null);
        service.recordAlias(1L, 2L, "小张", "p-zhang");

        ArgumentCaptor<AiLearningPreference> captor = ArgumentCaptor.forClass(AiLearningPreference.class);
        verify(mapper).insert(captor.capture());
        AiLearningPreference inserted = captor.getValue();
        assertEquals("PERSON_ALIAS", inserted.getKind());
        assertEquals("小张", inserted.getSourceValue());
        assertEquals("p-zhang", inserted.getTargetValue());
        assertEquals(1, inserted.getHitCount());

        AiLearningPreference existing = new AiLearningPreference();
        existing.setHitCount(1);
        when(mapper.selectOne(any())).thenReturn(existing);
        service.recordAlias(1L, 2L, "小张", "p-zhang");
        verify(mapper).updateById(existing);
        assertEquals(2, existing.getHitCount());
    }

    @Test
    void categoryPreferenceIsScopedByLedgerAndMember() {
        when(mapper.selectOne(any())).thenReturn(null);
        service.recordCategory(5L, 9L, "住宿", "居住");
        ArgumentCaptor<AiLearningPreference> captor = ArgumentCaptor.forClass(AiLearningPreference.class);
        verify(mapper).insert(captor.capture());
        assertEquals("CATEGORY", captor.getValue().getKind());
        assertEquals(5L, captor.getValue().getLedgerId());
        assertEquals(9L, captor.getValue().getUserId());
    }

    @Test
    void loadReturnsNormalizedSourceToTarget() {
        AiLearningPreference row = new AiLearningPreference();
        row.setKind("PERSON_ALIAS");
        row.setSourceValue("小张");
        row.setTargetValue("p-zhang");
        when(mapper.selectList(any())).thenReturn(List.of(row));

        Map<String, String> aliases = service.aliases(1L, 2L);
        assertEquals("p-zhang", aliases.get(AiPersonMatcher.normalize("小张")));
    }

    @Test
    void overLongValueIsRejected() {
        String longSource = "a".repeat(65);
        service.recordAlias(1L, 2L, longSource, "p-zhang");
        verify(mapper, never()).insert(any(AiLearningPreference.class));
        verify(mapper, never()).selectOne(any());
    }

    @Test
    void capIsEnforcedPerLedgerMemberKind() {
        when(mapper.selectOne(any())).thenReturn(null);
        when(mapper.selectCount(any())).thenReturn(200L);
        service.recordCategory(1L, 2L, "餐饮", "聚餐");
        verify(mapper, never()).insert(any(AiLearningPreference.class));
    }

    @Test
    void nullScopeReturnsEmptyMap() {
        assertTrue(service.aliases(null, 2L).isEmpty());
        assertFalse(service.categoryPreferences(1L, null).containsKey("x"));
    }
}
