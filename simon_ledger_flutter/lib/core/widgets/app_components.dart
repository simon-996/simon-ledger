import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/ledger.dart';
import '../models/person.dart';
import '../network/friendly_error.dart';
import '../theme/app_theme.dart';

class AppMotion {
  static const Duration micro = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration normal = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 420);

  /// Apple-like ease-out, calm rather than bouncy.
  static const Curve standard = Cubic(0.32, 0.72, 0, 1);

  /// For entrances and state changes that should settle quickly.
  static const Curve emphasized = Cubic(0.22, 1, 0.36, 1);

  /// A small, controlled overshoot for the liquid tab selection.
  static const Curve spring = Cubic(0.34, 1.32, 0.64, 1);

  /// The softer blob feel used by the floating navigation.
  static const Curve liquid = Cubic(0.18, 1, 0.28, 1);
}

class AppContentFrame extends StatelessWidget {
  const AppContentFrame({
    super.key,
    required this.child,
    this.maxWidth = AppTheme.contentWidthWide,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: child,
        ),
      ),
    );
  }
}

/// 全局弹窗外壳：在 Material 3 `AlertDialog` 基础上统一 20dp 弹层水平基线。
/// 业务页不得直接使用 `AlertDialog`，统一通过本组件构建弹窗。
class AppAlertDialog extends StatelessWidget {
  const AppAlertDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
    this.insetPadding,
    this.titlePadding,
    this.contentPadding,
    this.actionsPadding,
  });

  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;
  final EdgeInsets? insetPadding;
  final EdgeInsets? titlePadding;
  final EdgeInsets? contentPadding;
  final EdgeInsets? actionsPadding;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: icon,
      title: title,
      content: content,
      actions: actions,
      scrollable: scrollable,
      insetPadding: insetPadding,
      titlePadding:
          titlePadding ??
          const EdgeInsets.fromLTRB(
            AppSpace.modal,
            AppSpace.xl,
            AppSpace.modal,
            0,
          ),
      contentPadding:
          contentPadding ??
          const EdgeInsets.fromLTRB(
            AppSpace.modal,
            AppSpace.lg,
            AppSpace.modal,
            AppSpace.modal,
          ),
      actionsPadding:
          actionsPadding ??
          const EdgeInsets.fromLTRB(
            AppSpace.modal,
            0,
            AppSpace.modal,
            AppSpace.lg,
          ),
    );
  }
}

class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.975,
    this.duration = AppMotion.micro,
    this.curve = AppMotion.standard,
  }) : assert(pressedScale > 0 && pressedScale <= 1);

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final Duration duration;
  final Curve curve;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _pressed = false;
  int? _pressedPointer;
  Offset? _pointerDownPosition;
  double _dragSlop = kTouchSlop;

  @override
  void didUpdateWidget(covariant AppPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pressed = false;
      _pressedPointer = null;
      _pointerDownPosition = null;
    }
  }

  void _setPressed(bool pressed) {
    if (!widget.enabled || _pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pressedPointer != null || event.buttons & kPrimaryButton == 0) return;
    _pressedPointer = event.pointer;
    _pointerDownPosition = event.position;
    _dragSlop = computeHitSlop(
      event.kind,
      MediaQuery.gestureSettingsOf(context),
    );
    _setPressed(true);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pressedPointer || !_pressed) return;
    if ((event.position - _pointerDownPosition!).distance > _dragSlop) {
      // A drag must not keep scaling the surface beneath the scrolling finger.
      _setPressed(false);
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (event.pointer != _pressedPointer) return;
    _pressedPointer = null;
    _pointerDownPosition = null;
    _setPressed(false);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: widget.enabled ? _onPointerDown : null,
      onPointerMove: widget.enabled ? _onPointerMove : null,
      onPointerUp: widget.enabled ? _onPointerEnd : null,
      onPointerCancel: widget.enabled ? _onPointerEnd : null,
      child: AnimatedScale(
        scale: !reducedMotion && widget.enabled && _pressed
            ? widget.pressedScale
            : 1,
        duration: reducedMotion ? Duration.zero : widget.duration,
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}

enum AppNoticeType { success, info, error }

class AppNotice {
  AppNotice._();

  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message,
      type: AppNoticeType.success,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void info(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message,
      type: AppNoticeType.info,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message,
      type: AppNoticeType.error,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void show(
    BuildContext context,
    String message, {
    AppNoticeType type = AppNoticeType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    dismiss();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        return _AppNoticeOverlay(
          message: message,
          type: type,
          actionLabel: actionLabel,
          onAction: onAction == null
              ? null
              : () {
                  dismiss();
                  onAction();
                },
          onClose: dismiss,
        );
      },
    );

    _currentEntry = entry;
    entry.addListener(() {
      if (!entry.mounted && identical(_currentEntry, entry)) {
        _dismissTimer?.cancel();
        _dismissTimer = null;
        _currentEntry = null;
      }
    });
    overlay.insert(entry);
    final hasAction = actionLabel != null && onAction != null;
    _dismissTimer = Timer(
      duration ?? _durationFor(type, hasAction: hasAction),
      dismiss,
    );
  }

  static void dismiss() {
    final timer = _dismissTimer;
    _dismissTimer = null;
    timer?.cancel();
    final entry = _currentEntry;
    _currentEntry = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }

  static Duration _durationFor(AppNoticeType type, {required bool hasAction}) {
    if (hasAction) return const Duration(seconds: 3);
    return switch (type) {
      AppNoticeType.success => const Duration(milliseconds: 1400),
      AppNoticeType.info => const Duration(milliseconds: 1800),
      AppNoticeType.error => const Duration(milliseconds: 3200),
    };
  }
}

class _AppNoticeOverlay extends StatefulWidget {
  const _AppNoticeOverlay({
    required this.message,
    required this.type,
    required this.onClose,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final AppNoticeType type;
  final VoidCallback onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_AppNoticeOverlay> createState() => _AppNoticeOverlayState();
}

class _AppNoticeOverlayState extends State<_AppNoticeOverlay> {
  double _dragOffset = 0;

  void _handleDragUpdate(DragUpdateDetails details) {
    final next = (_dragOffset + details.delta.dy).clamp(-120.0, 0.0);
    if (next == _dragOffset) return;
    setState(() => _dragOffset = next);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_dragOffset < -48 || (details.primaryVelocity ?? 0) < -300) {
      widget.onClose();
      return;
    }
    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final config = _config(colorScheme, AppColors.of(context));
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: wide ? Alignment.topRight : Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: reducedMotion ? Duration.zero : AppMotion.normal,
              curve: AppMotion.emphasized,
              builder: (context, value, child) {
                return Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, -10 + 10 * value),
                    child: Transform.scale(
                      scale: 0.98 + value * 0.02,
                      child: child,
                    ),
                  ),
                );
              },
              child: Material(
                color: Colors.transparent,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 420 : 560),
                  child: GestureDetector(
                    key: const ValueKey('app-notice'),
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: _handleDragUpdate,
                    onVerticalDragEnd: _handleDragEnd,
                    child: Transform.translate(
                      offset: Offset(0, _dragOffset),
                      child: Semantics(
                        liveRegion: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLowest,
                            borderRadius: AppBorderRadius.md,
                            border: Border.all(color: config.borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: colorScheme.shadow.withValues(
                                  alpha: 0.12,
                                ),
                                blurRadius: 22,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.md,
                              vertical: AppSpace.compactInset,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: config.color.withValues(alpha: 0.12),
                                    borderRadius: AppBorderRadius.pill,
                                  ),
                                  child: Icon(
                                    config.icon,
                                    size: AppIconSize.sm,
                                    color: config.color,
                                  ),
                                ),
                                const SizedBox(width: AppSpace.compactInset),
                                Flexible(
                                  child: Text(
                                    widget.message,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                if (widget.actionLabel != null &&
                                    widget.onAction != null) ...[
                                  const SizedBox(width: AppSpace.sm),
                                  AppPressable(
                                    child: TextButton(
                                      onPressed: widget.onAction,
                                      child: Text(widget.actionLabel!),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: AppSpace.xxs),
                                AppPressable(
                                  child: IconButton(
                                    tooltip: '关闭',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: AppIconSize.sm,
                                    ),
                                    onPressed: widget.onClose,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  _AppNoticeVisualConfig _config(ColorScheme colorScheme, AppColors colors) {
    return switch (widget.type) {
      AppNoticeType.success => _AppNoticeVisualConfig(
        icon: Icons.check_rounded,
        color: colors.success,
        borderColor: colors.success.withValues(alpha: 0.28),
      ),
      AppNoticeType.info => _AppNoticeVisualConfig(
        icon: Icons.info_outline_rounded,
        color: colors.info,
        borderColor: colors.info.withValues(alpha: 0.28),
      ),
      AppNoticeType.error => _AppNoticeVisualConfig(
        icon: Icons.error_outline_rounded,
        color: colorScheme.error,
        borderColor: colorScheme.error.withValues(alpha: 0.3),
      ),
    };
  }
}

class _AppNoticeVisualConfig {
  const _AppNoticeVisualConfig({
    required this.icon,
    required this.color,
    required this.borderColor,
  });

  final IconData icon;
  final Color color;
  final Color borderColor;
}

class AppAnimatedEntry extends StatefulWidget {
  const AppAnimatedEntry({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = AppMotion.slow,
    this.offset = const Offset(0, 0.025),
    this.curve = AppMotion.emphasized,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;
  final Curve curve;

  @override
  State<AppAnimatedEntry> createState() => _AppAnimatedEntryState();
}

class _AppAnimatedEntryState extends State<AppAnimatedEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;
  final Set<ValueNotifier<bool>> _scrollActivities = {};
  Timer? _delayTimer;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _controller.addStatusListener(_onAnimationStatus);
    final curved = CurvedAnimation(parent: _controller, curve: widget.curve);
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: widget.offset,
      end: Offset.zero,
    ).animate(curved);
    _scale = Tween<double>(begin: 0.985, end: 1).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isCompleted) return;

    // Horizontal person lists can also be moving with their vertical page.
    final scrollActivities = {
      for (final axis in Axis.values)
        if (Scrollable.maybeOf(context, axis: axis) case final scrollable?)
          scrollable.position.isScrollingNotifier,
    };
    if (_scrollActivities.length != scrollActivities.length ||
        !scrollActivities.every(_scrollActivities.contains)) {
      _removeScrollListeners();
      _scrollActivities.addAll(scrollActivities);
      for (final activity in _scrollActivities) {
        activity.addListener(_onScrollChanged);
      }
    }
    if (MediaQuery.disableAnimationsOf(context) || _isScrolling) {
      _finishEntry();
    } else if (!_started) {
      _started = true;
      if (widget.delay == Duration.zero) {
        _controller.forward();
      } else {
        _delayTimer = Timer(widget.delay, () => _controller.forward());
      }
    }
  }

  bool get _isScrolling => _scrollActivities.any((activity) => activity.value);

  void _onScrollChanged() {
    if (_isScrolling) _finishEntry();
  }

  void _finishEntry() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _controller.value = 1;
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _removeScrollListeners();
  }

  void _removeScrollListeners() {
    for (final activity in _scrollActivities) {
      activity.removeListener(_onScrollChanged);
    }
    _scrollActivities.clear();
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _removeScrollListeners();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    );
  }
}

class AppAnimatedIndexedStack extends StatefulWidget {
  const AppAnimatedIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = AppMotion.slow,
  });

  final int index;
  final List<Widget> children;
  final Duration duration;

  @override
  State<AppAnimatedIndexedStack> createState() =>
      _AppAnimatedIndexedStackState();
}

class _AppAnimatedIndexedStackState extends State<AppAnimatedIndexedStack> {
  final Set<int> _visitedIndexes = {};

  @override
  void initState() {
    super.initState();
    _visitedIndexes.add(widget.index);
  }

  @override
  void didUpdateWidget(covariant AppAnimatedIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visitedIndexes.removeWhere((index) => index >= widget.children.length);
    _visitedIndexes.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    final motionDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : widget.duration;
    return Stack(
      fit: StackFit.expand,
      children: [
        // A Stack containing only positioned children sizes itself to zero
        // when its parent gives loose height constraints (e.g. Scaffold body).
        const SizedBox.expand(),
        for (var i = 0; i < widget.children.length; i++)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: i != widget.index,
              child: ExcludeSemantics(
                excluding: i != widget.index,
                child: AnimatedOpacity(
                  opacity: i == widget.index ? 1 : 0,
                  duration: motionDuration,
                  curve: AppMotion.standard,
                  child: AnimatedSlide(
                    offset: i == widget.index
                        ? Offset.zero
                        : Offset(i < widget.index ? -0.035 : 0.035, 0),
                    duration: motionDuration,
                    curve: AppMotion.liquid,
                    child: AnimatedScale(
                      scale: i == widget.index ? 1 : 0.986,
                      duration: motionDuration,
                      curve: AppMotion.emphasized,
                      child: TickerMode(
                        enabled: i == widget.index,
                        child: RepaintBoundary(
                          child: _visitedIndexes.contains(i)
                              ? widget.children[i]
                              : const SizedBox.shrink(),
                        ),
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
}

class AppAnimatedSwitcher extends StatelessWidget {
  const AppAnimatedSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.normal,
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : duration,
      switchInCurve: AppMotion.emphasized,
      switchOutCurve: AppMotion.standard,
      transitionBuilder: (child, animation) {
        final scale = Tween<double>(begin: 0.98, end: 1).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(scale: scale, child: child),
        );
      },
      child: child,
    );
  }
}

class AppLoadingState extends StatelessWidget {
  const AppLoadingState({
    super.key,
    this.title = '加载中',
    this.message,
    this.icon = Icons.hourglass_empty_rounded,
  });

  final String title;
  final String? message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: AppAnimatedEntry(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AppSectionCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
              child: Row(
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: AppMotion.slow,
                    curve: AppMotion.emphasized,
                    builder: (context, value, child) {
                      return Transform.scale(
                        scale: 0.96 + value * 0.04,
                        child: child,
                      );
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer.withValues(
                          alpha: 0.42,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: colorScheme.primary,
                              backgroundColor: colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                            ),
                          ),
                          Icon(icon, size: 18, color: colorScheme.primary),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: AppTheme.headingWeight),
                        ),
                        if (message != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            message!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppInlineLoadingCard extends StatelessWidget {
  const AppInlineLoadingCard({super.key, this.message = '加载中'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AppSectionCard(
      child: Row(
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: AppAnimatedEntry(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Icon(icon, size: 44, color: colorScheme.primary),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (action != null) ...[const SizedBox(height: 24), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AppSectionCard extends StatelessWidget {
  const AppSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTheme.cardPadding),
    this.margin = EdgeInsets.zero,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final radius = AppTheme.radiusLarge;

    return RepaintBoundary(
      child: Container(
        margin: margin,
        decoration: BoxDecoration(
          color: color,
          gradient: color == null
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colorScheme.surface,
                    Color.alphaBlend(
                      colorScheme.surfaceContainerLow.withValues(
                        alpha: highContrast ? 0.15 : 0.72,
                      ),
                      colorScheme.surface,
                    ),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: borderColor ?? AppColors.of(context).cardBorder,
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.06),
              blurRadius: 12,
              spreadRadius: -6,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: AppPalette.transparent,
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          // Keep padding inside the clipped Material: clipping the inner
          // content box with the outer card radius cuts children near corners.
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
        if (leading != null) ...[leading!, const SizedBox(width: AppSpace.sm)],
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// A quiet iOS-style large title that anchors each main tab.
class AppPageTitle extends StatelessWidget {
  const AppPageTitle({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.pagePadding,
        4,
        AppTheme.pagePadding,
        2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              title,
              style: AppTheme.pageTitleStyle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class AppMetricTile extends StatelessWidget {
  const AppMetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AppSectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: AppTheme.headingWeight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppPersonBalanceCard extends StatelessWidget {
  const AppPersonBalanceCard({
    super.key,
    required this.avatar,
    required this.name,
    required this.balance,
    required this.isPositive,
    this.isSelected = false,
    this.onTap,
  });

  final String avatar;
  final String name;
  final String balance;
  final bool isPositive;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final amountColor = isPositive
        ? AppColors.of(context).income
        : AppColors.of(context).expense;

    return _AnimatedTapSurface(
      color: isSelected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : colorScheme.surface.withValues(alpha: 0.62),
      borderRadius: AppRadius.md,
      borderSide: BorderSide(
        width: isSelected ? 1.2 : 0.8,
        color: isSelected
            ? colorScheme.primary.withValues(alpha: 0.55)
            : colorScheme.outlineVariant.withValues(alpha: 0.7),
      ),
      onTap: onTap,
      child: SizedBox(
        width: 92,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(avatar, style: const TextStyle(fontSize: 24)),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  balance,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: amountColor,
                    fontWeight: AppTheme.headingWeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppPersonChoiceItem {
  const AppPersonChoiceItem({
    required this.id,
    required this.name,
    required this.avatar,
    this.fullWidth = false,
  });

  final bool fullWidth;
  final String id;
  final String name;
  final String avatar;
}

class AppPersonChoiceGrid extends StatelessWidget {
  const AppPersonChoiceGrid({
    super.key,
    required this.items,
    this.selectedIds = const {},
    this.selectedId,
    this.onToggle,
    this.onSelect,
    this.minTileWidth = 148,
  });

  final List<AppPersonChoiceItem> items;
  final Set<String> selectedIds;
  final String? selectedId;
  final void Function(String id, bool selected)? onToggle;
  final ValueChanged<String>? onSelect;
  final double minTileWidth;

  bool get _singleSelection => onSelect != null;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final columns = constraints.maxWidth >= minTileWidth * 2 + spacing
            ? 2
            : 1;
        final tileWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items.map((item) {
            final selected = _singleSelection
                ? selectedId == item.id
                : selectedIds.contains(item.id);
            return SizedBox(
              width: item.fullWidth ? constraints.maxWidth : tileWidth,
              child: _PersonChoiceTile(
                item: item,
                selected: selected,
                singleSelection: _singleSelection,
                onTap: () {
                  if (_singleSelection) {
                    onSelect?.call(item.id);
                    return;
                  }
                  onToggle?.call(item.id, !selected);
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class AppLedgerPeopleChips extends StatelessWidget {
  const AppLedgerPeopleChips({
    super.key,
    required this.sharedMembers,
    required this.localManualPeople,
    this.peopleById = const {},
    this.singleLine = false,
  });

  final List<LedgerMemberSummary> sharedMembers;
  final List<Person> localManualPeople;
  final Map<String, Person> peopleById;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final chips = [
      ...sharedMembers.map((member) {
        final localPerson = _localPersonForMember(member);
        final name = _displayNameForMember(member, localPerson);
        final avatar = _displayAvatarForMember(member, localPerson);
        return _LedgerPersonChip(
          avatar: avatar,
          name: name,
          tooltip: '$name${_roleLabel(member.role)} · 共享成员',
          isShared: true,
        );
      }),
      ...localManualPeople.map((person) {
        return _LedgerPersonChip(
          avatar: person.avatar,
          name: person.name,
          tooltip: person.name,
        );
      }),
    ];

    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }

    if (singleLine) {
      return SizedBox(
        height: 38,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.hardEdge,
          child: Row(
            children: [
              for (var index = 0; index < chips.length; index++) ...[
                if (index > 0) const SizedBox(width: 8),
                chips[index],
              ],
            ],
          ),
        ),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }

  String _roleLabel(String? role) {
    return switch (role) {
      'owner' => ' · 所有者',
      'admin' => ' · 管理员',
      'editor' => ' · 可记账',
      'viewer' => ' · 查看',
      _ => '',
    };
  }

  Person? _localPersonForMember(LedgerMemberSummary member) {
    final userUuid = member.userUuid;
    if (userUuid != null && userUuid.isNotEmpty) {
      final person = peopleById[userUuid];
      if (person != null && !person.isDeleted) {
        return person;
      }
    }

    final person = peopleById[member.uuid];
    if (person == null || person.isDeleted) {
      return null;
    }
    return person;
  }

  String _displayNameForMember(LedgerMemberSummary member, Person? person) {
    final localName = person?.name.trim();
    if (localName != null && localName.isNotEmpty) {
      return localName;
    }
    return member.displayName;
  }

  String _displayAvatarForMember(LedgerMemberSummary member, Person? person) {
    final localAvatar = person?.avatar.trim();
    if (localAvatar != null && localAvatar.isNotEmpty) {
      return localAvatar;
    }
    return member.displayAvatar;
  }
}

class _LedgerPersonChip extends StatelessWidget {
  const _LedgerPersonChip({
    required this.avatar,
    required this.name,
    required this.tooltip,
    this.isShared = false,
  });

  final String avatar;
  final String name;
  final String tooltip;
  final bool isShared;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 156),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isShared
              ? AppColors.of(context).success.withValues(alpha: 0.08)
              : colorScheme.surfaceContainerHigh.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: isShared
                ? AppColors.of(context).success.withValues(alpha: 0.72)
                : colorScheme.outlineVariant.withValues(alpha: 0.72),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: colorScheme.surfaceContainerHighest,
              child: Text(avatar, style: const TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: AppTheme.headingWeight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppSettlementTile extends StatelessWidget {
  const AppSettlementTile({
    super.key,
    required this.fromAvatar,
    required this.fromName,
    required this.toAvatar,
    required this.toName,
    required this.amount,
    this.action,
  });

  final String fromAvatar;
  final String fromName;
  final String toAvatar;
  final String toName;
  final String amount;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SettlementPerson(
                    avatar: fromAvatar,
                    name: fromName,
                    alignment: CrossAxisAlignment.start,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                ),
                Expanded(
                  child: _SettlementPerson(
                    avatar: toAvatar,
                    name: toName,
                    alignment: CrossAxisAlignment.end,
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                children: [
                  Text(
                    '应付金额',
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: AppTheme.headingWeight,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        amount,
                        maxLines: 1,
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: AppTheme.emphasisWeight,
                        ),
                      ),
                    ),
                  ),
                  if (action != null) ...[const SizedBox(width: 8), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettlementPerson extends StatelessWidget {
  const _SettlementPerson({
    required this.avatar,
    required this.name,
    required this.alignment,
    this.textAlign = TextAlign.left,
  });

  final String avatar;
  final String name;
  final CrossAxisAlignment alignment;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: alignment,
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: colorScheme.surfaceContainerHigh,
          child: Text(avatar, style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 6),
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _PersonChoiceTile extends StatelessWidget {
  const _PersonChoiceTile({
    required this.item,
    required this.selected,
    required this.singleSelection,
    required this.onTap,
  });

  final AppPersonChoiceItem item;
  final bool selected;
  final bool singleSelection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;

    return _AnimatedTapSurface(
      key: ValueKey('person-choice-tile-${item.id}'),
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : colorScheme.surfaceContainerHigh.withValues(alpha: 0.52),
      borderRadius: AppRadius.md,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: selected
                  ? colorScheme.primary.withValues(alpha: 0.13)
                  : colorScheme.surfaceContainerHigh.withValues(alpha: 0.5),
              child: Text(
                item.avatar,
                style: TextStyle(
                  fontSize: 17,
                  color: selected ? null : mutedColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                item.name,
                maxLines: item.fullWidth ? null : 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? colorScheme.primary : mutedColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: AppMotion.fast,
              curve: AppMotion.standard,
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? colorScheme.primary : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.42),
                ),
              ),
              child: selected
                  ? Icon(
                      singleSelection
                          ? Icons.radio_button_checked_rounded
                          : Icons.check_rounded,
                      size: 15,
                      color: colorScheme.onPrimary,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class AppTransactionTile extends StatelessWidget {
  const AppTransactionTile({
    super.key,
    required this.category,
    required this.date,
    required this.people,
    required this.amount,
    required this.isExpense,
    this.transactionType,
    this.convertedAmount,
    this.note,
    this.createdByText,
    this.createdByAvatar,
    this.leading,
    this.selected = false,
    this.syncStatus,
    this.syncError,
    this.compactSyncStatus = false,
    this.tag,
    this.onTap,
    this.onLongPress,
  });

  final String category;
  final String date;
  final String people;
  final String amount;
  final bool isExpense;
  final int? transactionType;
  final String? convertedAmount;
  final String? note;
  final String? createdByText;
  final String? createdByAvatar;
  final Widget? leading;
  final bool selected;
  final TransactionSyncStatus? syncStatus;
  final String? syncError;
  final bool compactSyncStatus;

  /// Short neutral marker rendered next to the category, e.g. 「纯记账」.
  final String? tag;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final effectiveType = transactionType ?? (isExpense ? 0 : 1);
    final amountColor = AppColors.of(context).transaction(effectiveType);
    final hasNote = note != null && note!.isNotEmpty;

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (tag != null && tag!.isNotEmpty) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.xs,
                  vertical: AppSpace.xxs,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: AppBorderRadius.xs,
                ),
                child: Text(
                  tag!,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (people.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  people,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Flexible(
              child: Text(
                date,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (syncStatus != null) ...[
              const SizedBox(width: 8),
              _TransactionSyncChip(
                status: syncStatus!,
                errorText: syncError,
                compact: compactSyncStatus,
              ),
            ],
          ],
        ),
        if (hasNote) ...[
          const SizedBox(height: 4),
          Text(
            note!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        if (createdByText != null && createdByText!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(
            children: [
              if (createdByAvatar != null && createdByAvatar!.isNotEmpty) ...[
                Text(createdByAvatar!, style: const TextStyle(fontSize: 13)),
                const SizedBox(width: 4),
              ] else ...[
                Icon(
                  Icons.person_outline_rounded,
                  size: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  '由 $createdByText 添加',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
    final value = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              amount,
              style: AppTheme.transactionAmountStyle.copyWith(
                color: amountColor,
              ),
            ),
          ),
          if (convertedAmount != null && convertedAmount!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              convertedAmount!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: _AnimatedTapSurface(
        color: selected
            ? colorScheme.primaryContainer.withValues(alpha: 0.58)
            : colorScheme.surfaceContainerLowest,
        borderRadius: AppRadius.md,
        borderSide: BorderSide(
          color: selected
              ? colorScheme.primary.withValues(alpha: 0.45)
              : colorScheme.outlineVariant.withValues(alpha: 0.72),
        ),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 300;
              return Row(
                children: [
                  leading ??
                      _TypeBadge(
                        transactionType: effectiveType,
                        color: amountColor,
                      ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: compact
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              details,
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: value,
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: details),
                              const SizedBox(width: 12),
                              value,
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

enum TransactionSyncStatus { pending, failed }

class _TransactionSyncChip extends StatelessWidget {
  const _TransactionSyncChip({
    required this.status,
    this.errorText,
    this.compact = false,
  });

  final TransactionSyncStatus status;
  final String? errorText;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final failed = status == TransactionSyncStatus.failed;
    final color = failed ? colorScheme.error : colorScheme.tertiary;

    return Tooltip(
      message: failed
          ? '同步失败，${FriendlyError.syncMessage(errorText)}'
          : '待同步，联网后会自动上传',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? Icons.error_outline_rounded : Icons.cloud_sync_outlined,
              size: 12,
              color: color,
            ),
            if (!compact) ...[
              const SizedBox(width: 3),
              Text(
                failed ? '失败' : '待同步',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnimatedTapSurface extends StatefulWidget {
  const _AnimatedTapSurface({
    super.key,
    required this.child,
    required this.color,
    required this.borderRadius,
    this.borderSide,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final Color color;
  final double borderRadius;
  final BorderSide? borderSide;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_AnimatedTapSurface> createState() => _AnimatedTapSurfaceState();
}

class _AnimatedTapSurfaceState extends State<_AnimatedTapSurface> {
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);

    return AppPressable(
      enabled: widget.onTap != null || widget.onLongPress != null,
      pressedScale: 0.985,
      child: AnimatedContainer(
        duration: AppMotion.normal,
        curve: AppMotion.standard,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: radius,
          border: widget.borderSide == null
              ? null
              : Border.all(
                  color: widget.borderSide!.color,
                  width: widget.borderSide!.width,
                ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            borderRadius: radius,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.transactionType, required this.color});

  final int transactionType;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppMotion.normal,
      curve: AppMotion.standard,
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(
        switch (transactionType) {
          1 => Icons.arrow_downward_rounded,
          2 => Icons.handshake_outlined,
          _ => Icons.arrow_upward_rounded,
        },
        size: 20,
        color: color,
      ),
    );
  }
}
