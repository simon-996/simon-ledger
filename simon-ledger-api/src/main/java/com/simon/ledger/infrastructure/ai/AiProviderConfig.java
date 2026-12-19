package com.simon.ledger.infrastructure.ai;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Component
public class AiProviderConfig {
    private static final Logger log = LoggerFactory.getLogger(AiProviderConfig.class);
    private final String deepSeekKey;
    private final String deepSeekModel;
    private final String tencentSecretId;
    private final String tencentSecretKey;
    private final String tencentOcrSecretId;
    private final String tencentOcrSecretKey;
    private final boolean visionReceiptEnabled;

    public AiProviderConfig(String deepSeekKey, String deepSeekModel,
                            String tencentSecretId, String tencentSecretKey) {
        this(deepSeekKey, deepSeekModel, tencentSecretId, tencentSecretKey, "", "", false);
    }

    public AiProviderConfig(String deepSeekKey, String deepSeekModel,
                            String tencentSecretId, String tencentSecretKey,
                            String tencentOcrSecretId, String tencentOcrSecretKey) {
        this(deepSeekKey, deepSeekModel, tencentSecretId, tencentSecretKey,
                tencentOcrSecretId, tencentOcrSecretKey, false);
    }

    @Autowired
    public AiProviderConfig(@Value("${DEEPSEEK_API_KEY:}") String deepSeekKey,
                            @Value("${DEEPSEEK_MODEL:deepseek-flash}") String deepSeekModel,
                            @Value("${TENCENT_ASR_SECRET_ID:}") String tencentSecretId,
                            @Value("${TENCENT_ASR_SECRET_KEY:}") String tencentSecretKey,
                            @Value("${TENCENT_OCR_SECRET_ID:}") String tencentOcrSecretId,
                            @Value("${TENCENT_OCR_SECRET_KEY:}") String tencentOcrSecretKey,
                            @Value("${ledger.ai.vision-receipt-enabled:false}") boolean visionReceiptEnabled) {
        this.deepSeekKey = deepSeekKey;
        this.deepSeekModel = deepSeekModel;
        this.tencentSecretId = tencentSecretId;
        this.tencentSecretKey = tencentSecretKey;
        this.tencentOcrSecretId = tencentOcrSecretId == null || tencentOcrSecretId.isBlank()
                ? tencentSecretId : tencentOcrSecretId;
        this.tencentOcrSecretKey = tencentOcrSecretKey == null || tencentOcrSecretKey.isBlank()
                ? tencentSecretKey : tencentOcrSecretKey;
        this.visionReceiptEnabled = visionReceiptEnabled;
        log.info("AI provider configuration deepSeekConfigured={} tencentAsrConfigured={} tencentOcrConfigured={} visionReceiptEnabled={}",
                textAvailable(), voiceAvailable(), imageAvailable(), visionReceiptEnabled);
    }

    public boolean textAvailable() {
        return deepSeekKey != null && !deepSeekKey.isBlank();
    }

    public boolean voiceAvailable() {
        return tencentSecretId != null && !tencentSecretId.isBlank()
                && tencentSecretKey != null && !tencentSecretKey.isBlank();
    }

    public boolean imageAvailable() {
        return textAvailable() && tencentOcrSecretId != null && !tencentOcrSecretId.isBlank()
                && tencentOcrSecretKey != null && !tencentOcrSecretKey.isBlank();
    }

    public String deepSeekKey() { return deepSeekKey; }
    public String deepSeekModel() { return deepSeekModel; }
    public String tencentSecretId() { return tencentSecretId; }
    public String tencentSecretKey() { return tencentSecretKey; }
    public String tencentOcrSecretId() { return tencentOcrSecretId; }
    public String tencentOcrSecretKey() { return tencentOcrSecretKey; }

    /** Opt-in direct vision receipt path; the Tencent OCR + semantic pipeline stays default. */
    public boolean visionReceiptEnabled() { return visionReceiptEnabled; }

    public boolean visionReceiptAvailable() {
        return textAvailable() && visionReceiptEnabled;
    }
}
