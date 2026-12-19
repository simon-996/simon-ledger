package com.simon.ledger.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("ai_learning_preference")
public class AiLearningPreference {

    public static final String KIND_PERSON_ALIAS = "PERSON_ALIAS";
    public static final String KIND_CATEGORY = "CATEGORY";

    @TableId(type = IdType.AUTO)
    private Long id;

    private Long ledgerId;

    private Long userId;

    private String kind;

    private String sourceValue;

    private String targetValue;

    private Integer hitCount = 1;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;
}
