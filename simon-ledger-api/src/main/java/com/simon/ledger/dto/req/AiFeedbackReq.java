package com.simon.ledger.dto.req;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.util.List;

@Data
public class AiFeedbackReq {

    @NotBlank
    @Pattern(regexp = "CONFIRMED|SKIPPED")
    private String outcome;

    private Boolean edited;

    @Size(max = 64)
    private String categoryOriginal;

    @Size(max = 64)
    private String categoryFinal;

    @Valid
    @Size(max = 30)
    private List<PersonAlias> personAliases;

    @Data
    public static class PersonAlias {

        @NotBlank
        @Size(max = 64)
        private String sourceName;

        @NotBlank
        @Size(max = 64)
        private String personUuid;

        @Size(max = 64)
        private String personName;
    }
}
