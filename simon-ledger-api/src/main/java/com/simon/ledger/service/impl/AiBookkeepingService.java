package com.simon.ledger.service.impl;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.exception.BusinessException;
import com.simon.ledger.dto.req.AiFeedbackReq;
import com.simon.ledger.dto.req.AiParseReq;
import com.simon.ledger.dto.resp.AiCapabilityResp;
import com.simon.ledger.dto.resp.AiDraftResp;
import com.simon.ledger.entity.LedgerPerson;
import com.simon.ledger.infrastructure.ai.AiCategoryContext;
import com.simon.ledger.infrastructure.ai.AiProviderConfig;
import com.simon.ledger.infrastructure.ai.AiProviderResult;
import com.simon.ledger.infrastructure.ai.DeepSeekDraftClient;
import com.simon.ledger.infrastructure.ai.TencentOcrClient;
import com.simon.ledger.mapper.LedgerPersonMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.io.InputStream;
import java.time.DateTimeException;
import java.time.ZoneId;
import java.util.Base64;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class AiBookkeepingService {
    public static final int MAX_IMAGE_BYTES = 3_000_000;
    private final AiBookkeepingAccess access;
    private final AiUsageLimiter limiter;
    private final DeepSeekDraftClient provider;
    private final TencentOcrClient ocr;
    private final LedgerPersonMapper people;
    private final AiDraftValidator validator;
    private final AiParsingContextFactory contextFactory;
    private final AiSemanticDraftValidator semanticValidator;
    private final AiProviderConfig config;
    private final AiMetricsRecorder metrics;
    private final AiLearningPreferenceService preferences;

    public AiCapabilityResp capability(String ledgerUuid) {
        if (limiter.killSwitchEnabled()) {
            return new AiCapabilityResp(false, false, false, "AI 记账临时维护中");
        }
        final AiBookkeepingAccess.Context context;
        try {
            context = access.requireAllowed(ledgerUuid);
        } catch (BusinessException exception) {
            return new AiCapabilityResp(false, false, false, "未授权或没有账本记账权限");
        }
        boolean text = config.textAvailable();
        boolean voice = text && config.voiceAvailable();
        boolean image = text && (config.imageAvailable() || config.visionReceiptAvailable());
        AiUsageLimiter.Limits limits = limiter.remaining(context.user().getId());
        return new AiCapabilityResp(text, voice, image, text ? null : "AI 服务尚未配置", 2,
                text ? limits.parseRemaining() : 0,
                voice ? limits.transcribeRemaining() : 0,
                image ? limits.imageRemaining() : 0,
                limits.dailyLimit(), limits.imageDailyLimit());
    }

    public AiDraftResp parse(String ledgerUuid, AiParseReq request) {
        AiBookkeepingAccess.Context context = access.requireAllowed(ledgerUuid);
        if (!config.textAvailable()) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "AI 文字记账未配置");
        }
        if (request.getText() == null || request.getText().isBlank()
                || request.getText().codePointCount(0, request.getText().length()) > 1000) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "描述须在 1 到 1000 字之间");
        }
        final ZoneId zone;
        try {
            zone = ZoneId.of(request.getZone());
        } catch (DateTimeException | NullPointerException exception) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "时区无效");
        }
        int schemaVersion = request.getSchemaVersion() == null ? 1 : request.getSchemaVersion();
        if (schemaVersion != 1 && schemaVersion != 2) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "不支持的 AI 草稿版本");
        }
        var activePeople = activePeople(context.ledger().getId());
        if (schemaVersion == 1) {
            AiCategoryContext categories = new AiCategoryContext(request.getExpenseCategories(), request.getIncomeCategories());
            try (var permit = limiter.acquire(context.user().getId())) {
                limiter.consume("parse", context.user().getId());
                long start = System.nanoTime();
                AiProviderResult result = null;
                try {
                    result = provider.parse(request.getText(), zone, context.ledger().getBaseCurrencyCode(), categories,
                            activePeople.stream().map(LedgerPerson::getName).toList());
                    var draft = validator.validate(result.text(), context.ledger(), context.user().getId(), zone,
                            activePeople, categories);
                    metrics.recordParse(true, elapsedMillis(start), result.totalTokens());
                    return draft;
                } catch (RuntimeException exception) {
                    limiter.refund("parse", context.user().getId());
                    metrics.recordParse(false, elapsedMillis(start), result == null ? 0 : result.totalTokens());
                    throw exception;
                }
            }
        }
        var parsingContext = contextFactory.create(context.ledger(), context.user().getId(), zone, request,
                activePeople,
                preferences.aliases(context.ledger().getId(), context.user().getId()),
                preferences.categoryPreferences(context.ledger().getId(), context.user().getId()));
        try (var permit = limiter.acquire(context.user().getId())) {
            limiter.consume("parse", context.user().getId());
            long start = System.nanoTime();
            AiProviderResult first = null;
            try {
                first = provider.parse(parsingContext);
                var draft = validateWithOneRepair(parsingContext, first, false, null, null);
                metrics.recordParse(true, elapsedMillis(start), first.totalTokens());
                return draft;
            } catch (RuntimeException exception) {
                limiter.refund("parse", context.user().getId());
                metrics.recordParse(false, elapsedMillis(start), first == null ? 0 : first.totalTokens());
                throw exception;
            }
        }
    }

    /**
     * Receipt OCR uses a separate daily quota. The image is only passed through
     * memory; OCR output, not the image, reaches the existing semantic pipeline.
     */
    public AiDraftResp parseImage(String ledgerUuid, InputStream stream, long contentLength,
                                  String contentType, String zone, List<String> expenseCategories,
                                  List<String> incomeCategories) {
        return parseImage(ledgerUuid, stream, contentLength, contentType, zone,
                expenseCategories, incomeCategories, false);
    }

    public AiDraftResp parseImage(String ledgerUuid, InputStream stream, long contentLength,
                                  String contentType, String zone, List<String> expenseCategories,
                                  List<String> incomeCategories, boolean minorityLanguages) {
        AiBookkeepingAccess.Context context = access.requireAllowed(ledgerUuid);
        if (!config.imageAvailable() && !config.visionReceiptAvailable()) {
            throw new BusinessException(ErrorCode.SYSTEM_ERROR, "小票识别尚未配置");
        }
        if (contentLength > MAX_IMAGE_BYTES) throw tooLarge();
        final ZoneId zoneId;
        try {
            zoneId = ZoneId.of(zone);
        } catch (DateTimeException | NullPointerException exception) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "时区无效");
        }
        if (!supportedImageType(contentType)) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "仅支持 JPG 或 PNG 图片");
        }
        byte[] image;
        try {
            image = stream.readNBytes(MAX_IMAGE_BYTES + 1);
        } catch (IOException exception) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "图片读取失败");
        }
        if (image.length > MAX_IMAGE_BYTES) throw tooLarge();
        validateImage(image);
        var activePeople = activePeople(context.ledger().getId());
        AiParseReq request = new AiParseReq();
        request.setZone(zoneId.toString());
        request.setSchemaVersion(2);
        request.setExpenseCategories(expenseCategories);
        request.setIncomeCategories(incomeCategories);
        boolean useVision = config.visionReceiptAvailable();
        if (!useVision) {
            request.setText(ocr.extract(image, minorityLanguages));
        }
        var parsingContext = contextFactory.create(context.ledger(), context.user().getId(), zoneId,
                request, activePeople,
                preferences.aliases(context.ledger().getId(), context.user().getId()),
                preferences.categoryPreferences(context.ledger().getId(), context.user().getId()));
        try (var permit = limiter.acquire(context.user().getId())) {
            limiter.consume("image", context.user().getId());
            long start = System.nanoTime();
            AiProviderResult result = null;
            try {
                result = useVision
                        ? provider.parseReceiptImage(parsingContext, receiptDataUrl(image, contentType))
                        : provider.parse(parsingContext);
                var draft = validateWithOneRepair(parsingContext, result, useVision, image, contentType);
                metrics.recordParse(true, elapsedMillis(start), result.totalTokens());
                return draft;
            } catch (RuntimeException exception) {
                limiter.refund("image", context.user().getId());
                metrics.recordParse(false, elapsedMillis(start), result == null ? 0 : result.totalTokens());
                throw exception;
            }
        }
    }

    /**
     * Records draft feedback. Confirmed drafts learn category preferences and person aliases;
     * skipped drafts only update the feedback counters. Feedback failures never block the
     * client's manual bookkeeping, which ignores any error response.
     */
    public void feedback(String ledgerUuid, AiFeedbackReq request) {
        AiBookkeepingAccess.Context context = access.requireAllowed(ledgerUuid);
        String outcome = request.getOutcome();
        boolean edited = Boolean.TRUE.equals(request.getEdited());
        metrics.recordFeedback(outcome, edited);
        if (!"CONFIRMED".equals(outcome)) {
            return;
        }
        Long ledgerId = context.ledger().getId();
        Long userId = context.user().getId();

        String original = trim(request.getCategoryOriginal());
        String finalCategory = trim(request.getCategoryFinal());
        if (original != null && finalCategory != null && !original.equals(finalCategory)) {
            preferences.recordCategory(ledgerId, userId, original, finalCategory);
        }

        if (request.getPersonAliases() == null || request.getPersonAliases().isEmpty()) {
            return;
        }
        Set<String> activeUuids = activePeople(ledgerId).stream()
                .map(LedgerPerson::getUuid).collect(Collectors.toSet());
        for (AiFeedbackReq.PersonAlias alias : request.getPersonAliases()) {
            if (!activeUuids.contains(alias.getPersonUuid())) {
                throw new BusinessException(ErrorCode.BAD_REQUEST, "成员标识无效");
            }
            preferences.recordAlias(ledgerId, userId, alias.getSourceName(), alias.getPersonUuid());
        }
    }

    /**
     * Validates the provider output. A semantic validation failure (format/amount mismatch,
     * BAD_REQUEST) triggers at most one repair retry carrying the previous output and reason;
     * upstream/network failures (SYSTEM_ERROR) are never repaired. Total model calls ≤ 2.
     */
    private AiDraftResp validateWithOneRepair(AiParsingContext context, AiProviderResult result,
                                              boolean useVision, byte[] image, String contentType) {
        try {
            return semanticValidator.validate(result.text(), context);
        } catch (BusinessException validationFailure) {
            if (validationFailure.getErrorCode() != ErrorCode.BAD_REQUEST) {
                throw validationFailure;
            }
            AiProviderResult repaired = useVision
                    ? provider.parseReceiptImage(context, receiptDataUrl(image, contentType))
                    : provider.parseRepair(context, result.text(), validationFailure.getMessage());
            return semanticValidator.validate(repaired.text(), context);
        }
    }

    private List<LedgerPerson> activePeople(Long ledgerId) {
        return AiPersonMatcher.activePeople(ledgerId,
                people.selectList(Wrappers.<LedgerPerson>lambdaQuery()
                        .eq(LedgerPerson::getLedgerId, ledgerId)
                        .isNull(LedgerPerson::getDeletedAt)));
    }

    private static String receiptDataUrl(byte[] image, String contentType) {
        String mime = "image/png".equals(normalize(contentType)) ? "image/png" : "image/jpeg";
        return "data:" + mime + ";base64," + Base64.getEncoder().encodeToString(image);
    }

    private static String normalize(String contentType) {
        if (contentType == null) return "";
        return contentType.split(";", 2)[0].trim().toLowerCase(Locale.ROOT);
    }

    private boolean supportedImageType(String contentType) {
        if (contentType == null || contentType.isBlank()) return true;
        String type = normalize(contentType);
        return "image/jpeg".equals(type) || "image/jpg".equals(type)
                || "image/png".equals(type) || "application/octet-stream".equals(type);
    }

    private void validateImage(byte[] image) {
        if (image == null || image.length < 8) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "图片为空或格式无效");
        }
        boolean jpeg = (image[0] & 0xFF) == 0xFF && (image[1] & 0xFF) == 0xD8
                && (image[2] & 0xFF) == 0xFF;
        boolean png = (image[0] & 0xFF) == 0x89 && image[1] == 'P' && image[2] == 'N'
                && image[3] == 'G' && image[4] == 0x0D && image[5] == 0x0A
                && image[6] == 0x1A && image[7] == 0x0A;
        if (!jpeg && !png) {
            throw new BusinessException(ErrorCode.BAD_REQUEST, "图片为空或格式无效");
        }
    }

    private static long elapsedMillis(long startNanos) {
        return Math.max(0, (System.nanoTime() - startNanos) / 1_000_000);
    }

    private static String trim(String value) {
        if (value == null) return null;
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private BusinessException tooLarge() {
        return new BusinessException(ErrorCode.PAYLOAD_TOO_LARGE, "图片不能超过 3 MB");
    }
}
