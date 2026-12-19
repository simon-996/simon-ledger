package com.simon.ledger.service.impl;

import com.simon.ledger.common.ErrorCode;
import com.simon.ledger.common.exception.BusinessException;
import com.simon.ledger.entity.UserAccount;
import com.simon.ledger.infrastructure.ai.AiProviderConfig;
import com.simon.ledger.infrastructure.ai.TencentSpeechClient;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class AiTranscriptionServiceTests {
    @Mock private AiBookkeepingAccess access;
    @Mock private AiUsageLimiter limiter;
    @Mock private TencentSpeechClient client;
    private final AiProviderConfig configured = new AiProviderConfig("text", "deepseek-flash", "id", "key");

    @Test
    void chunkedAudioReadsAtMostLimitPlusOneAndKnownOversizeReadsNothing() {
        UserAccount user = new UserAccount(); user.setId(7L);
        when(access.requireAllowed("ledger-1")).thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        var read = new java.util.concurrent.atomic.AtomicInteger();
        var unlimited = new java.io.InputStream() { @Override public int read() { read.incrementAndGet(); return 0; } };
        assertEquals(ErrorCode.BAD_REQUEST, assertThrows(BusinessException.class,
                () -> service.transcribeStream("ledger-1", unlimited, -1)).getErrorCode());
        assertEquals(AiTranscriptionService.MAX_AUDIO_BYTES + 1, read.get());
        var neverRead = mock(java.io.InputStream.class);
        assertThrows(BusinessException.class, () -> service.transcribeStream("ledger-1", neverRead, AiTranscriptionService.MAX_AUDIO_BYTES + 1));
        verifyNoInteractions(neverRead, client);
    }

    @Test
    void permitIsReleasedAfterTranscriptionCompletes() {
        UserAccount user = new UserAccount(); user.setId(7L);
        when(access.requireAllowed("ledger-1")).thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        var permit = mock(AiUsageLimiter.Permit.class);
        when(limiter.acquire(7L)).thenReturn(permit);
        when(client.transcribe(any(), eq("pcm"))).thenReturn("ok");
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        assertEquals("ok", service.transcribe("ledger-1", new byte[32000]).text());
        verify(permit).close();
    }

    @Test
    void httpAudioIsStreamedRatherThanBufferedByRequestBodyConverter() {
        java.lang.reflect.Method method = java.util.Arrays.stream(com.simon.ledger.controller.AiBookkeepingController.class.getDeclaredMethods())
                .filter(m -> m.getName().equals("transcribe")).findFirst().orElseThrow();
        org.junit.jupiter.api.Assertions.assertFalse(java.util.Arrays.asList(method.getParameterTypes()).contains(byte[].class),
                "authorization and size limit must run before buffering audio");
    }

    @Test
    void secondConcurrentRequestIsRejectedByLimiterAndFirstPermitReleased() {
        UserAccount user = new UserAccount(); user.setId(7L);
        when(access.requireAllowed("ledger-1")).thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        var firstPermit = mock(AiUsageLimiter.Permit.class);
        when(limiter.acquire(7L)).thenReturn(firstPermit)
                .thenThrow(new BusinessException(ErrorCode.FORBIDDEN, "AI 请求正在处理中，请稍后重试"));
        when(client.transcribe(any(), eq("pcm"))).thenReturn("ok");
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        assertEquals("ok", service.transcribe("ledger-1", new byte[32000]).text());
        assertEquals(ErrorCode.FORBIDDEN, assertThrows(BusinessException.class,
                () -> service.transcribe("ledger-1", new byte[32000])).getErrorCode());
        verify(firstPermit).close();
    }

    @Test
    void deniesBeforeCallingSpeechProvider() {
        when(access.requireAllowed("ledger-1"))
                .thenThrow(new BusinessException(ErrorCode.FORBIDDEN));
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        assertEquals(ErrorCode.FORBIDDEN, assertThrows(BusinessException.class,
                () -> service.transcribe("ledger-1", new byte[32000])).getErrorCode());
        verifyNoInteractions(client);
        verify(limiter, never()).consume(any(), any());
    }

    @Test
    void rejectsEmptyOddAndOversizedPcmBeforeProvider() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        for (byte[] audio : new byte[][] {new byte[0], new byte[3], new byte[32000 * 61]}) {
            assertEquals(ErrorCode.BAD_REQUEST, assertThrows(BusinessException.class,
                    () -> service.transcribe("ledger-1", audio)).getErrorCode());
        }
        verifyNoInteractions(client);
        verify(limiter, never()).consume(any(), any());
    }

    @Test
    void resamples22050PcmTo16kBeforeProvider() throws Exception {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        when(client.transcribe(any(), eq("pcm"))).thenReturn("ok");
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        byte[] pcm = new byte[22050 * 2];
        service.transcribeStream("ledger-1", new java.io.ByteArrayInputStream(pcm),
                pcm.length, "application/octet-stream", 22050);
        var captor = org.mockito.ArgumentCaptor.forClass(byte[].class);
        verify(client).transcribe(captor.capture(), eq("pcm"));
        assertEquals(16000 * 2, captor.getValue().length);
    }

    @Test
    void validPcmReturnsOnlyTranscript() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        when(client.transcribe(any(byte[].class), any())).thenReturn("早餐花了十八元");
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        assertEquals("早餐花了十八元", service.transcribe("ledger-1", new byte[32000]).text());
        verify(limiter).consume("transcribe", 7L);
    }

    @Test
    void compressedAudioUsesTheDeclaredProviderFormat() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        when(client.transcribe(any(byte[].class), eq("aac"))).thenReturn("打车四十二元");
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        byte[] aac = new byte[64000];
        aac[0] = 0x01;
        assertEquals("打车四十二元",
                service.transcribe("ledger-1", aac, AiTranscriptionService.AudioFormat.AAC).text());
        verify(limiter).consume("transcribe", 7L);
        verify(limiter, never()).refund(any(), any());
    }

    @Test
    void providerFailureRefundsTheChargedRequest() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        when(client.transcribe(any(byte[].class), eq("ogg-opus")))
                .thenThrow(new BusinessException(ErrorCode.SYSTEM_ERROR, "语音识别暂不可用"));
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client, configured);
        byte[] ogg = new byte[64000];
        ogg[0] = 'O'; ogg[1] = 'g'; ogg[2] = 'g'; ogg[3] = 'S';
        assertEquals(ErrorCode.SYSTEM_ERROR, assertThrows(BusinessException.class,
                () -> service.transcribe("ledger-1", ogg, AiTranscriptionService.AudioFormat.OGG_OPUS))
                .getErrorCode());
        verify(limiter).refund("transcribe", 7L);
    }

    @Test
    void voiceCannotRunWhenTextParserIsUnconfigured() {
        UserAccount user = new UserAccount();
        user.setId(7L);
        when(access.requireAllowed("ledger-1"))
                .thenReturn(new AiBookkeepingAccess.Context(user, null, null));
        AiTranscriptionService service = new AiTranscriptionService(access, limiter, client,
                new AiProviderConfig("", "deepseek-flash", "id", "key"));
        assertEquals(ErrorCode.SYSTEM_ERROR, assertThrows(BusinessException.class,
                () -> service.transcribe("ledger-1", new byte[32000])).getErrorCode());
        verifyNoInteractions(client);
        verify(limiter, never()).consume(any(), any());
    }
}
