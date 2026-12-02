import 'dart:async';

import 'package:flutter/material.dart';

import '../navigation/app_route_observer.dart';
import '../network/token_store.dart';
import '../preferences/feature_tip_preference.dart';
import '../preferences/onboarding_preference.dart';
import '../theme/app_theme.dart';

enum AppFeatureTipPlacement { below, above }

/// A single, low-noise coachmark anchored next to a real, still-tappable
/// control. It never paints a barrier or a live blur: the bubble is an opaque
/// hairline card rendered in the root overlay.
class AppFeatureTip extends StatefulWidget {
  const AppFeatureTip({
    super.key,
    required this.tipId,
    required this.message,
    required this.child,
    this.enabled = true,
    this.placement = AppFeatureTipPlacement.below,
    this.requireOnboardingCompleted = false,
  });

  final String tipId;
  final String message;
  final Widget child;
  final bool enabled;
  final AppFeatureTipPlacement placement;
  final bool requireOnboardingCompleted;

  @override
  State<AppFeatureTip> createState() => _AppFeatureTipState();
}

class _AppFeatureTipState extends State<AppFeatureTip>
    with WidgetsBindingObserver {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;
  String? _accountUuid;
  bool _checking = false;
  bool _pendingCheck = false;
  double _bubbleWidth = 300;
  double _bubbleLeft = AppSpace.page;
  double _targetCenterX = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppRouteObserver.instance.revision.addListener(_handleRouteChange);
    OnboardingPreference.version.addListener(_handleOnboardingChange);
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant AppFeatureTip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.requireOnboardingCompleted !=
            widget.requireOnboardingCompleted) {
      if (!widget.enabled) {
        _removeEntry();
      } else {
        _scheduleCheck();
      }
    }
  }

  @override
  void didChangeMetrics() {
    if (_entry == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateBubbleMetrics();
    });
  }

  @override
  void dispose() {
    AppRouteObserver.instance.revision.removeListener(_handleRouteChange);
    OnboardingPreference.version.removeListener(_handleOnboardingChange);
    WidgetsBinding.instance.removeObserver(this);
    _removeEntry();
    super.dispose();
  }

  void _handleOnboardingChange() {
    if (widget.requireOnboardingCompleted) _scheduleCheck();
  }

  void _handleRouteChange() {
    if (!mounted) return;
    if (_entry != null) {
      if (ModalRoute.of(context)?.isCurrent != true) {
        _removeEntry();
        setState(() {});
      }
    } else if (widget.enabled) {
      _scheduleCheck();
    }
  }

  void _scheduleCheck() {
    if (!widget.enabled) return;
    if (_checking) {
      _pendingCheck = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShow());
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _maybeShow() async {
    if (!mounted || !widget.enabled || _entry != null || _checking) return;
    _checking = true;
    try {
      if (widget.requireOnboardingCompleted) {
        final completed = await OnboardingPreference.isCompleted();
        if (!completed) return;
      }
      final accountUuid = await TokenStore().readAccountUuid();
      final seen = await FeatureTipPreference.hasSeen(
        accountUuid,
        widget.tipId,
      );
      if (!mounted || !widget.enabled || seen) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _accountUuid = accountUuid;
      _show();
    } finally {
      _checking = false;
      if (_pendingCheck) {
        _pendingCheck = false;
        _scheduleCheck();
      }
    }
  }

  void _show() {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _updateBubbleMetrics();
    final entry = OverlayEntry(builder: _buildBubble);
    _entry = entry;
    overlay.insert(entry);
    setState(() {});
  }

  void _updateBubbleMetrics() {
    if (!mounted) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    final targetCenter = renderObject
        .localToGlobal(Offset(renderObject.size.width / 2, 0))
        .dx;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = screenWidth - AppSpace.page * 2;
    final width = maxWidth < 300 ? maxWidth : 300.0;
    final maxLeft = screenWidth - AppSpace.page - width;
    final left = (targetCenter - width / 2).clamp(
      AppSpace.page,
      maxLeft < AppSpace.page ? AppSpace.page : maxLeft,
    );
    if (width == _bubbleWidth &&
        (left - _bubbleLeft).abs() < 0.5 &&
        (targetCenter - _targetCenterX).abs() < 0.5) {
      return;
    }
    _bubbleWidth = width;
    _bubbleLeft = left.toDouble();
    _targetCenterX = targetCenter;
    _entry?.markNeedsBuild();
  }

  Widget _buildBubble(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final above = widget.placement == AppFeatureTipPlacement.above;
    final offsetX = _bubbleLeft - _targetCenterX + _bubbleWidth / 2;

    // The Stack keeps this overlay entry shrink-wrapped to the bubble. Without
    // it the entry is laid out full-screen and would swallow taps meant for
    // the page underneath.
    return Stack(
      children: [
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: above ? Alignment.topCenter : Alignment.bottomCenter,
          followerAnchor: above ? Alignment.bottomCenter : Alignment.topCenter,
          offset: Offset(offsetX, above ? -AppSpace.sm : AppSpace.sm),
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: _bubbleWidth,
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.controlInset,
                  AppSpace.md,
                  AppSpace.md,
                  AppSpace.sm - AppSpace.xxs,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: AppBorderRadius.control,
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.9),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.shadow.withValues(alpha: 0.12),
                      blurRadius: 18,
                      spreadRadius: -6,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                        height: 1.4,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => _dismiss(markSeen: true),
                        child: const Text('知道了'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _dismiss({required bool markSeen}) {
    final accountUuid = _accountUuid;
    _removeEntry();
    if (markSeen) {
      unawaited(FeatureTipPreference.markSeen(accountUuid, widget.tipId));
    }
    if (mounted) setState(() {});
  }

  void _removeEntry() {
    final entry = _entry;
    _entry = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: Listener(
        behavior: HitTestBehavior.deferToChild,
        onPointerDown: (_) {
          if (_entry != null) {
            _dismiss(markSeen: true);
          }
        },
        child: widget.child,
      ),
    );
  }
}
