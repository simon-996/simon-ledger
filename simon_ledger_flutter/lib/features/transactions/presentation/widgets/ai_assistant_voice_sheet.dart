import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/preferences/transaction_category_preference.dart';
import '../../../../core/repositories/ai_bookkeeping_repository.dart';
import '../../../../core/services/ai_audio_recorder.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_sheets.dart';
import 'ai_bookkeeping_flow.dart';

/// Press-and-hold voice entry sheet for the AI assistant capsule.
///
/// Press the large circle to record, release to transcribe and parse; drag
/// above the release threshold to cancel. The recorder is released when the
/// sheet closes or is disposed.
class AiAssistantVoiceSheet extends StatefulWidget {
  const AiAssistantVoiceSheet({
    super.key,
    required this.ledger,
    required this.queue,
    required this.repository,
    required this.draftSchemaVersion,
    required this.onSubmitted,
    this.recorder,
  });

  final Ledger ledger;
  final AiDraftQueue queue;
  final AiBookkeepingRepository repository;
  final int draftSchemaVersion;
  final VoidCallback onSubmitted;
  final AiAudioRecorder? recorder;

  @override
  State<AiAssistantVoiceSheet> createState() => _AiAssistantVoiceSheetState();
}

class _AiAssistantVoiceSheetState extends State<AiAssistantVoiceSheet> {
  late final AiAudioRecorder _recorder;
  bool _recording = false;
  bool _busy = false;
  bool _cancelArmed = false;
  int _seconds = 0;
  String? _error;
  double _pressStartY = 0;
  Timer? _ticker;
  bool _pressing = false;
  Future<void>? _starting;

  @override
  void initState() {
    super.initState();
    _recorder = widget.recorder ?? AiAudioRecorder();
  }

  @override
  void dispose() {
    _stopTicker();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<bool> _confirmDisclosure() async {
    final prefs = await SharedPreferences.getInstance();
    final key =
        'ai_bookkeeping_disclosure.v2.${widget.queue.scope.storageKey}.text';
    if (prefs.getBool(key) == true) return true;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('使用 AI 记账'),
        content: const Text(
          '你的记账描述、当前账本人员姓名和现有分类名称会发送给第三方 AI 服务解析。系统只生成草稿；请核对金额、人员和分类后逐笔确认。',
        ),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.primary(
            label: '同意并继续',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await prefs.setBool(key, true);
    return true;
  }

  Future<void> _startRecording() async {
    if (_busy || _recording) return;
    setState(() => _error = null);
    try {
      final allowed = await _recorder.start(
        onAutoStop: (bytes) => _upload(bytes),
        onAutoStopError: () {
          if (!mounted) return;
          _stopTicker();
          setState(() {
            _recording = false;
            _cancelArmed = false;
            _error = '录音结束失败，可重试';
          });
        },
      );
      if (!mounted) return;
      if (!_pressing) {
        // The pointer was released while the recorder was still starting.
        final bytes = allowed ? await _recorder.stop() : Uint8List(0);
        bytes.fillRange(0, bytes.length, 0);
        return;
      }
      setState(() {
        _recording = allowed;
        _seconds = 0;
        _cancelArmed = false;
        _error = allowed ? null : '未获得麦克风权限，可继续使用文字或拍照识别';
      });
      if (allowed) {
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted || !_recording) return;
          setState(() => _seconds = _seconds + 1);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '无法开始录音，可重试');
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_busy || _recording) return;
    _pressing = true;
    _pressStartY = event.position.dy;
    final starting = _startRecording();
    _starting = starting;
    unawaited(starting);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_recording) return;
    final armed = event.position.dy - _pressStartY < -120;
    if (armed != _cancelArmed) {
      setState(() => _cancelArmed = armed);
    }
  }

  Future<void> _handlePointerUp({required bool cancelled}) async {
    _pressing = false;
    final starting = _starting;
    if (starting != null) {
      await starting;
      _starting = null;
    }
    if (!_recording) return;
    _stopTicker();
    if (cancelled || _cancelArmed) {
      await _discardRecording();
      return;
    }
    try {
      final bytes = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      await _upload(bytes);
    } catch (_) {
      if (mounted) setState(() => _error = '录音结束失败，可重试');
    }
  }

  Future<void> _discardRecording() async {
    try {
      final bytes = await _recorder.stop();
      bytes.fillRange(0, bytes.length, 0);
    } catch (_) {
      // The next start resets the buffer regardless of a stop failure.
    }
    if (mounted) {
      setState(() {
        _recording = false;
        _cancelArmed = false;
        _seconds = 0;
      });
    }
  }

  Future<void> _upload(Uint8List bytes) async {
    if (_busy) {
      bytes.fillRange(0, bytes.length, 0);
      return;
    }
    if (bytes.isEmpty) {
      if (mounted) setState(() => _error = '录音为空，请重试');
      return;
    }
    if (!await _confirmDisclosure()) {
      bytes.fillRange(0, bytes.length, 0);
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? transcript;
    try {
      transcript = await widget.repository.transcribe(
        widget.ledger.remoteSyncUuid,
        bytes,
      );
      final categories = await TransactionCategoryPreference.read();
      final drafts = await widget.repository.parse(
        widget.ledger.remoteSyncUuid,
        transcript,
        currentAiTimeZone(),
        schemaVersion: widget.draftSchemaVersion,
        expenseCategories: categories.expense,
        incomeCategories: categories.income,
      );
      await widget.queue.add(
        widget.ledger.uuid,
        drafts,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onSubmitted();
    } catch (error) {
      if (!mounted) return;
      // A parse failure keeps the transcript in the queue input so the user
      // can retry from the description field; a transcribe failure has none.
      if (transcript != null) {
        try {
          await widget.queue.writeInput(widget.ledger.uuid, transcript);
        } catch (_) {
          // Input retention is a convenience; parsing must still surface.
        }
      }
      setState(() => _busy = false);
      setState(() {
        _error =
            '${aiBookkeepingErrorMessage(error, fallback: '语音记账失败')}；'
            '${transcript != null ? '描述已保留' : '可重试'}';
      });
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  String get _timerLabel {
    final seconds = _seconds.clamp(0, 60);
    final minute = (seconds ~/ 60).toString().padLeft(2, '0');
    final second = (seconds % 60).toString().padLeft(2, '0');
    return '$minute:$second / 01:00';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = _recording ? _timerLabel : '按住说话，松开发送';
    return AppSheetScaffold(
      title: '语音记账',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Listener(
              key: const ValueKey('ai-capsule-voice-button'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: _handlePointerDown,
              onPointerMove: _handlePointerMove,
              onPointerUp: (_) =>
                  unawaited(_handlePointerUp(cancelled: false)),
              onPointerCancel: (_) =>
                  unawaited(_handlePointerUp(cancelled: true)),
              child: AnimatedContainer(
                duration: AppMotion.fast,
                width: AppAvatarSize.xl,
                height: AppAvatarSize.xl,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _cancelArmed
                      ? scheme.errorContainer
                      : scheme.primaryContainer,
                ),
                child: Icon(
                  _cancelArmed
                      ? Icons.delete_outline_rounded
                      : Icons.mic_none_rounded,
                  size: AppIconSize.lg,
                  color: _cancelArmed
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (_recording) ...[
            const SizedBox(height: AppSpace.sm),
            ValueListenableBuilder<double>(
              valueListenable: _recorder.level,
              builder: (context, level, _) => LinearProgressIndicator(
                key: const ValueKey('ai-capsule-voice-level'),
                value: level,
                minHeight: 6,
                borderRadius: AppBorderRadius.pill,
              ),
            ),
          ],
          if (_cancelArmed) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              '松开取消',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.error,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
