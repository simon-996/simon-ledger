package com.simon.ledger.dto.req;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Min;
import lombok.Data;

@Data
public class MemberRoleUpdateReq {

    @NotNull(message = "版本号不能为空")
    @Min(value = 1, message = "版本号必须大于 0")
    private Integer version;

    @NotBlank(message = "角色不能为空")
    private String role;
}
