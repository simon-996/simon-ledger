import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Transient full-sheet AI waiting state.
///
/// The blur is mounted only while [visible] is true, uses a fixed sigma and
/// never animates its filter or shadow. Motion is limited to transform and
/// opacity on a single breathing halo.
class AppAiProcessingOverlay extends StatefulWidget {
  const AppAiProcessingOverlay({
    super.key,
    required this.visible,
    required this.title,
    this.subtitle,
  });

  final bool visible;
  final String title;
  final String? subtitle;

  static const double blurSigma = 10;
  static const Duration breathDuration = Duration(milliseconds: 2600);

  @override
  State<AppAiProcessingOverlay> createState() => _AppAiProcessingOverlayState();
}

class _AppAiProcessingOverlayState extends State<AppAiProcessingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppAiProcessingOverlay.breathDuration,
  );
  late final Animation<double> _breath = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutSine,
  );
  late final Animation<double> _glowOpacity = Tween<double>(
    begin: 0.45,
    end: 0.90,
  ).animate(_breath);
  late final Animation<double> _glowScale = Tween<double>(
    begin: 0.94,
    end: 1.08,
  ).animate(_breath);
  late final Animation<double> _markScale = Tween<double>(
    begin: 0.98,
    end: 1.03,
  ).animate(_breath);
  bool _animate = true;

  @override
  void initState() {
    super.initState();
    _controller.value = 0.5;
  }

  @override
  void didUpdateWidget(covariant AppAiProcessingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) _syncMotion();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    final animate = widget.visible && !MediaQuery.disableAnimationsOf(context);
    if (animate == _animate && (_controller.isAnimating || !animate)) return;
    _animate = animate;
    if (animate) {
      _controller.repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..value = 0.5;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);

    return AbsorbPointer(
      absorbing: true,
      child: Semantics(
        liveRegion: true,
        container: true,
        label: widget.title,
        child: ClipRRect(
          borderRadius: AppBorderRadius.sheetTop,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: AppAiProcessingOverlay.blurSigma,
              sigmaY: AppAiProcessingOverlay.blurSigma,
            ),
            child: RepaintBoundary(
              child: ColoredBox(
                color: colorScheme.surface.withValues(
                  alpha: dark ? 0.74 : 0.68,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    RepaintBoundary(
                      key: const ValueKey('app-ai-processing-glow-layer'),
                      child: FadeTransition(
                        key: const ValueKey('app-ai-processing-glow-fade'),
                        opacity: _glowOpacity,
                        child: ScaleTransition(
                          key: const ValueKey('app-ai-processing-glow-scale'),
                          scale: _glowScale,
                          child: Container(
                            width: 168,
                            height: 168,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  colorScheme.primary.withValues(alpha: 0.24),
                                  colors.info.withValues(alpha: 0.12),
                                  colors.settlement.withValues(alpha: 0.02),
                                  Colors.transparent,
                                ],
                                stops: const [0, 0.38, 0.72, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: AppSpace.pageHorizontal,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _BreathingMark(
                            colorScheme: colorScheme,
                            scale: _animate
                                ? _markScale
                                : const AlwaysStoppedAnimation<double>(1),
                          ),
                          const SizedBox(height: AppSpace.xl),
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: context.text.cardTitle,
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: AppSpace.sm),
                            Text(
                              widget.subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: context.text.caption,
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
      ),
    );
  }
}

class _BreathingMark extends StatelessWidget {
  const _BreathingMark({required this.colorScheme, required this.scale});

  final ColorScheme colorScheme;
  final Animation<double> scale;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      key: const ValueKey('app-ai-processing-mark-scale'),
      scale: scale,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colorScheme.primaryContainer.withValues(alpha: 0.72),
          border: Border.all(
            color: colorScheme.primary.withValues(alpha: 0.28),
          ),
        ),
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.surface.withValues(alpha: 0.72),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              size: AppIconSize.lg,
              color: colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}
