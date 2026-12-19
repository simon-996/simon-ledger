import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/person.dart';
import '../../../../core/preferences/transaction_category_preference.dart';
import '../../../../core/repositories/ai_bookkeeping_repository.dart';
import '../../../../core/services/ai_audio_recorder.dart';
import '../../../../core/services/ai_draft_identity_mapper.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/services/ai_receipt_image.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_sheets.dart';
import 'ai_assistant_camera_sheet.dart';
import 'ai_assistant_voice_sheet.dart';
import 'ai_bookkeeping_flow.dart';

/// Draggable, edge-snapping dual-circle AI entry capsule shown only on the
/// bookkeeping page. The camera circle opens receipt recognition; the mic
/// circle opens the press-and-hold voice sheet.
class AiAssistantCapsule extends StatefulWidget {
  const AiAssistantCapsule({
    super.key,
    required this.ledger,
    required this.people,
    required this.queue,
    required this.repository,
    required this.canParse,
    required this.canTranscribe,
    required this.canParseImage,
    required this.draftSchemaVersion,
    required this.pendingCount,
    required this.onOpenFlow,
    required this.bottomReserve,
    this.recorder,
    this.imagePicker,
  });

  final Ledger ledger;
  final List<Person> people;
  final AiDraftQueue queue;
  final AiBookkeepingRepository repository;
  final bool canParse;
  final bool canTranscribe;
  final bool canParseImage;
  final int draftSchemaVersion;
  final int pendingCount;
  final VoidCallback onOpenFlow;
  final double bottomReserve;
  final AiAudioRecorder? recorder;
  final AiReceiptImagePicker? imagePicker;

  @override
  State<AiAssistantCapsule> createState() => _AiAssistantCapsuleState();
}

class _AiAssistantCapsuleState extends State<AiAssistantCapsule> {
  static const _sideKey = 'ai_assistant_capsule.v1.side';
  static const _dyKey = 'ai_assistant_capsule.v1.dy';

  bool _pinnedRight = true;
  double? _top;
  Offset? _dragStart;

  @override
  void initState() {
    super.initState();
    unawaited(_restorePosition());
  }

  Future<void> _restorePosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final side = prefs.getString(_sideKey);
      final dy = prefs.getDouble(_dyKey);
      if (!mounted) return;
      setState(() {
        _pinnedRight = side != 'left';
        _top = dy;
      });
    } catch (_) {
      // Persistence is best-effort; fall back to the default placement.
    }
  }

  Future<void> _persistPosition() async {
    final top = _top;
    if (top == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sideKey, _pinnedRight ? 'right' : 'left');
      await prefs.setDouble(_dyKey, top);
    } catch (_) {
      // Ignore write failures; the capsule stays usable in the session.
    }
  }

  Future<bool> _confirmImageDisclosure() async {
    final prefs = await SharedPreferences.getInstance();
    final key =
        'ai_bookkeeping_disclosure.v2.${widget.queue.scope.storageKey}.image';
    if (prefs.getBool(key) == true) return true;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('识别小票图片'),
        content: const Text(
          '小票图片会发送给第三方 OCR 服务提取文字，再交给 AI 解析。默认识别中文和英文；小票含泰语等其他语言时，请先勾选「小众语言」。图片仅用于本次识别，不保存到服务器。识别结果只生成草稿，请核对金额、币种、人员和分类后确认。',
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

  Future<bool> _readMinorityLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('ai_bookkeeping_ocr_minority_language') ?? false;
  }

  Future<void> _openCameraSheet() async {
    final source = await showAppSheet<AiReceiptImageSource>(
      context: context,
      builder: (sheetContext) => AiAssistantCameraSheet(
        onSourceSelected: (picked) => Navigator.pop(sheetContext, picked),
      ),
    );
    if (source == null || !mounted) return;
    await _handleImageSource(source);
  }

  Future<void> _handleImageSource(AiReceiptImageSource source) async {
    if (!await _confirmImageDisclosure()) return;
    if (!mounted) return;
    Uint8List? prepared;
    try {
      final picker = widget.imagePicker ?? PlatformAiReceiptImagePicker();
      final raw = await picker.pick(source);
      if (raw == null) return;
      prepared = prepareAiReceiptImage(raw);
      raw.fillRange(0, raw.length, 0);
      final categories = await TransactionCategoryPreference.read();
      final minority = await _readMinorityLanguage();
      final drafts = await widget.repository.parseImage(
        widget.ledger.remoteSyncUuid,
        prepared,
        currentAiTimeZone(),
        expenseCategories: categories.expense,
        incomeCategories: categories.income,
        minorityLanguages: minority,
      );
      await widget.queue.add(
        widget.ledger.uuid,
        drafts
            .map(
              (draft) => normalizeAiDraftPeople(draft, widget.people),
            )
            .toList(growable: false),
      );
      if (!mounted) return;
      widget.onOpenFlow();
    } on AiReceiptImageException catch (error) {
      if (mounted) AppNotice.error(context, error.message);
    } catch (error) {
      if (mounted) {
        AppNotice.error(
          context,
          aiBookkeepingErrorMessage(error, fallback: '小票识别失败'),
        );
      }
    } finally {
      final preparedBytes = prepared;
      if (preparedBytes != null) {
        preparedBytes.fillRange(0, preparedBytes.length, 0);
      }
    }
  }

  Future<void> _openVoiceSheet() async {
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => AiAssistantVoiceSheet(
        ledger: widget.ledger,
        queue: widget.queue,
        repository: widget.repository,
        draftSchemaVersion: widget.draftSchemaVersion,
        recorder: widget.recorder,
        onSubmitted: () {
          Navigator.of(sheetContext).pop();
          widget.onOpenFlow();
        },
      ),
    );
  }

  void _onPanStart(DragStartDetails details, double currentTop) {
    _dragStart = Offset(0, currentTop);
  }

  void _onPanUpdate(DragUpdateDetails details, double minDy, double maxDy) {
    final start = _dragStart;
    if (start == null) return;
    final nextTop = (start.dy + details.delta.dy).clamp(minDy, maxDy).toDouble();
    setState(() {
      _top = nextTop;
      _dragStart = Offset(start.dx + details.delta.dx, nextTop);
    });
  }

  void _onPanEnd(BoxConstraints constraints) {
    final dx = _dragStart?.dx ?? 0;
    if (dx.abs() > 24) {
      setState(() => _pinnedRight = dx > 0);
    }
    unawaited(_persistPosition());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minDy =
            MediaQuery.paddingOf(context).top + AppSpace.md;
        final maxDy = math.max(
          minDy,
          constraints.maxHeight - widget.bottomReserve - AppLayout.minTapTarget,
        );
        var top = _top ?? (constraints.maxHeight * 0.55);
        top = top.clamp(minDy, maxDy).toDouble();
        return Stack(
          children: [
            Positioned(
              top: top,
              right: _pinnedRight ? AppSpace.md : null,
              left: _pinnedRight ? null : AppSpace.md,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) => _onPanStart(details, top),
                onPanUpdate: (details) => _onPanUpdate(details, minDy, maxDy),
                onPanEnd: (_) => _onPanEnd(constraints),
                child: _panel(context),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _panel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      key: const ValueKey('ai-capsule-panel'),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: AppBorderRadius.pill,
            border: Border.all(color: scheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: scheme.shadowSoft,
                blurRadius: 12,
                spreadRadius: -6,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _circle(
                context,
                key: const ValueKey('ai-capsule-camera-circle'),
                icon: Icons.photo_camera_outlined,
                enabled: widget.canParseImage,
                semanticLabel: '拍照识别小票',
                onTap: _openCameraSheet,
              ),
              Container(
                width: AppSpace.hairline,
                height: AppLayout.minTapTarget * 0.5,
                color: scheme.outlineVariant,
              ),
              _circle(
                context,
                key: const ValueKey('ai-capsule-mic-circle'),
                icon: Icons.mic_none_rounded,
                enabled: widget.canTranscribe && widget.canParse,
                semanticLabel: '语音记账',
                onTap: _openVoiceSheet,
              ),
            ],
          ),
        ),
        if (widget.pendingCount > 0)
          Positioned(
            right: AppSpace.xxs,
            top: AppSpace.xxs,
            child: Semantics(
              button: true,
              label: '待确认 ${widget.pendingCount} 笔 AI 草稿',
              onTapHint: '打开草稿复核',
              child: GestureDetector(
                key: const ValueKey('ai-capsule-pending-badge'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenFlow,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.error,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.xs,
                    ),
                    child: Text(
                      '${widget.pendingCount}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onError,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _circle(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required bool enabled,
    required String semanticLabel,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final background = enabled
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground = enabled
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: AppLayout.minTapTarget,
          height: AppLayout.minTapTarget,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: background,
            ),
            child: Icon(icon, size: AppIconSize.md, color: foreground),
          ),
        ),
      ),
    );
  }
}
