USE simon_ledger;

-- AI 记账偏好沉淀：按账本 + 成员隔离，不跨账本、不跨用户泄漏。
-- KIND=PERSON_ALIAS 表示“原始称呼 -> 账本成员”的别名映射；
-- KIND=CATEGORY 表示“原始分类建议 -> 最终分类”的偏好映射。
-- 同一账本、同一成员、同一类型、同一原始称呼只保留一条记录，命中次数累加。
CREATE TABLE IF NOT EXISTS ai_learning_preference (
    id             BIGINT       NOT NULL AUTO_INCREMENT,
    ledger_id      BIGINT       NOT NULL,
    user_id        BIGINT       NOT NULL,
    kind           VARCHAR(20)  NOT NULL,
    source_value   VARCHAR(64)  NOT NULL,
    target_value   VARCHAR(64)  NOT NULL,
    hit_count      INT          NOT NULL DEFAULT 1,
    created_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_ai_pref_ledger_user_kind_source (ledger_id, user_id, kind, source_value),
    KEY idx_ai_pref_ledger_user (ledger_id, user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
