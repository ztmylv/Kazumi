import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

/// Semantic category for [DawnToastController] notifications.
enum DawnToastKind {
  info,
  success,
  update,
  warning,
}

/// Immutable data payload for a single stacked Dawn toast card.
@immutable
class DawnToastItem {
  const DawnToastItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.onTap,
  });

  final String id;
  final String title;
  final String subtitle;
  final DawnToastKind kind;
  final VoidCallback? onTap;
}

/// Global controller managing up to 3 stacked Liquid Glass toast cards.
class DawnToastController extends ChangeNotifier {
  DawnToastController._();

  static final DawnToastController instance = DawnToastController._();

  static const int maxVisible = 3;

  final List<DawnToastItem> _items = <DawnToastItem>[];
  final Map<String, Timer> _timers = <String, Timer>{};
  int _sequence = 0;

  List<DawnToastItem> get items => List<DawnToastItem>.unmodifiable(_items);

  void show(
    String title,
    String subtitle, {
    DawnToastKind kind = DawnToastKind.info,
    Duration duration = const Duration(seconds: 4),
    VoidCallback? onTap,
  }) {
    final id = 'toast_${++_sequence}';
    final item = DawnToastItem(
      id: id,
      title: title,
      subtitle: subtitle,
      kind: kind,
      onTap: onTap,
    );

    if (_items.length >= maxVisible) {
      final evicted = _items.removeAt(0);
      _timers.remove(evicted.id)?.cancel();
    }

    _items.add(item);
    _timers[id] = Timer(duration, () => dismiss(id));
    notifyListeners();
  }

  void dismiss(String id) {
    _timers.remove(id)?.cancel();
    final before = _items.length;
    _items.removeWhere((item) => item.id == id);
    if (_items.length != before) {
      notifyListeners();
    }
  }

  void clear() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    if (_items.isNotEmpty) {
      _items.clear();
      notifyListeners();
    }
  }
}

/// Wraps an app or shell and renders stacked Liquid Glass toasts in bottom-right.
class DawnToastHost extends StatelessWidget {
  const DawnToastHost({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        Positioned(
          right: 22,
          bottom: 22,
          child: IgnorePointer(
            ignoring: false,
            child: ListenableBuilder(
              listenable: DawnToastController.instance,
              builder: (context, _) {
                final toasts = DawnToastController.instance.items;
                if (toasts.isEmpty) {
                  return const SizedBox.shrink();
                }
                final tokens = LiquidGlassTokens.current();
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      for (int i = 0; i < toasts.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: 10),
                        _DawnToastCard(
                          key: ValueKey<String>(toasts[i].id),
                          item: toasts[i],
                          tokens: tokens,
                          onDismiss: () =>
                              DawnToastController.instance.dismiss(toasts[i].id),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _DawnToastCard extends StatefulWidget {
  const _DawnToastCard({
    super.key,
    required this.item,
    required this.tokens,
    required this.onDismiss,
  });

  final DawnToastItem item;
  final LiquidGlassTokens tokens;
  final VoidCallback onDismiss;

  @override
  State<_DawnToastCard> createState() => _DawnToastCardState();
}

class _DawnToastCardState extends State<_DawnToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    );
    _scale = Tween<double>(begin: 0.92, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: const Offset(0.14, 0.12),
      end: Offset.zero,
    ).animate(curved);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _accentFor(DawnToastKind kind, LiquidGlassTokens tokens) {
    return switch (kind) {
      DawnToastKind.info => tokens.accentSecondary,
      DawnToastKind.success => tokens.success,
      DawnToastKind.update => tokens.accentPrimary,
      DawnToastKind.warning => tokens.warning,
    };
  }

  IconData _iconFor(DawnToastKind kind) {
    return switch (kind) {
      DawnToastKind.info => Icons.info_rounded,
      DawnToastKind.success => Icons.check_circle_rounded,
      DawnToastKind.update => Icons.auto_awesome_rounded,
      DawnToastKind.warning => Icons.warning_amber_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentFor(widget.item.kind, widget.tokens);
    final tokens = widget.tokens;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          child: LiquidGlassSurface(
            strong: true,
            blur: 26,
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            tokens: tokens,
            onTap: widget.item.onTap == null
                ? null
                : () {
                    widget.item.onTap?.call();
                    widget.onDismiss();
                  },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.16),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    _iconFor(widget.item.kind),
                    size: 18,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.item.subtitle.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          widget.item.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: widget.onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated collect/favorite pill button with spring heart pop and 10-particle burst.
class DawnHeartBurstButton extends StatefulWidget {
  const DawnHeartBurstButton({
    super.key,
    required this.isCollected,
    required this.label,
    required this.onPressed,
    this.compact = false,
  });

  final bool isCollected;
  final String label;
  final VoidCallback onPressed;
  final bool compact;

  @override
  State<DawnHeartBurstButton> createState() => _DawnHeartBurstButtonState();
}

class _DawnHeartBurstButtonState extends State<DawnHeartBurstButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burstController;
  late final Animation<double> _heartScale;

  @override
  void initState() {
    super.initState();
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    _heartScale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.0, end: 1.38)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.38, end: 0.92)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.92, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 35,
      ),
    ]).animate(_burstController);
  }

  @override
  void didUpdateWidget(covariant DawnHeartBurstButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isCollected && widget.isCollected) {
      _burstController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _burstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final heartColor =
        widget.isCollected ? const Color(0xFFFB7185) : tokens.textPrimary;

    return LiquidSpringPress(
      onTap: widget.onPressed,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 12 : 16,
          vertical: widget.compact ? 8 : 10,
        ),
        tintColor: widget.isCollected
            ? const Color(0xFFFB7185)
                .withValues(alpha: tokens.isDark ? 0.22 : 0.14)
            : null,
        tokens: tokens,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 22,
              height: 22,
              child: AnimatedBuilder(
                animation: _burstController,
                builder: (context, child) {
                  return CustomPaint(
                    painter: _HeartBurstPainter(
                      progress: _burstController.value,
                      primaryColor: const Color(0xFFFB7185),
                      secondaryColor: tokens.accentPrimary,
                      tertiaryColor: tokens.accentSecondary,
                    ),
                    child: Transform.scale(
                      scale: _burstController.isAnimating
                          ? _heartScale.value
                          : 1.0,
                      child: child,
                    ),
                  );
                },
                child: Icon(
                  widget.isCollected
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                  color: heartColor,
                ),
              ),
            ),
            if (widget.label.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.isCollected ? heartColor : tokens.textPrimary,
                  fontSize: widget.compact ? 12.5 : 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeartBurstPainter extends CustomPainter {
  const _HeartBurstPainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
    required this.tertiaryColor,
  });

  final double progress;
  final Color primaryColor;
  final Color secondaryColor;
  final Color tertiaryColor;

  static const int _particleCount = 10;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final fade = (1.0 - progress).clamp(0.0, 1.0).toDouble();
    final colors = <Color>[
      primaryColor,
      secondaryColor,
      tertiaryColor,
      const Color(0xFFFBBF24),
    ];

    for (int i = 0; i < _particleCount; i++) {
      final angle = (2 * math.pi * i) / _particleCount - math.pi / 2;
      final isMajor = i.isEven;
      final maxRadius = isMajor ? 22.0 : 16.0;
      final distance = 6.0 + maxRadius * eased;
      final dotRadius = (isMajor ? 2.6 : 1.9) * (0.4 + 0.6 * fade);

      final offset = Offset(
        center.dx + math.cos(angle) * distance,
        center.dy + math.sin(angle) * distance,
      );

      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: fade * 0.95)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(offset, dotRadius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HeartBurstPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// 3-dot rotating and pulsing geometric orbit loader.
class DawnOrbitLoader extends StatefulWidget {
  const DawnOrbitLoader({
    super.key,
    this.size = 36.0,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  State<DawnOrbitLoader> createState() => _DawnOrbitLoaderState();
}

class _DawnOrbitLoaderState extends State<DawnOrbitLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final primary = widget.color ?? tokens.accentPrimary;
    final secondary = tokens.accentSecondary;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _OrbitLoaderPainter(
              progress: _controller.value,
              primaryColor: primary,
              secondaryColor: secondary,
            ),
          );
        },
      ),
    );
  }
}

class _OrbitLoaderPainter extends CustomPainter {
  const _OrbitLoaderPainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
  });

  final double progress;
  final Color primaryColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseOrbit = size.shortestSide * 0.30;
    final baseDot = size.shortestSide * 0.115;

    final ringPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, baseOrbit, ringPaint);

    for (int i = 0; i < 3; i++) {
      final phase = (progress * 2 * math.pi) + (i * 2 * math.pi / 3);
      final pulse = 0.78 + 0.34 * (0.5 + 0.5 * math.sin(phase * 2));
      final orbitRadius = baseOrbit * (0.90 + 0.14 * math.cos(phase));
      final dotCenter = Offset(
        center.dx + math.cos(phase) * orbitRadius,
        center.dy + math.sin(phase) * orbitRadius,
      );

      final color = Color.lerp(primaryColor, secondaryColor, i / 2.0) ?? primaryColor;
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawCircle(dotCenter, baseDot * pulse * 1.35, glowPaint);

      final dotPaint = Paint()
        ..color = color.withValues(alpha: 0.95)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(dotCenter, baseDot * pulse, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitLoaderPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor;
  }
}

/// Interactive horizontal slider with hover/drag track expansion and a
/// velocity-tilting floating Liquid Glass tooltip pill (DawnUI Vernier/Tilt).
class DawnTiltSlider extends StatefulWidget {
  const DawnTiltSlider({
    super.key,
    required this.value,
    this.bufferedValue,
    this.min = 0.0,
    this.max = 1.0,
    this.labelBuilder,
    this.onChanged,
    this.onChangeEnd,
    this.activeColor,
    this.height = 34.0,
  });

  final double value;
  final double? bufferedValue;
  final double min;
  final double max;
  final String Function(double)? labelBuilder;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final Color? activeColor;
  final double height;

  @override
  State<DawnTiltSlider> createState() => _DawnTiltSliderState();
}

class _DawnTiltSliderState extends State<DawnTiltSlider>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _tiltSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 18.0,
  );

  final LayerLink _layerLink = LayerLink();
  late final AnimationController _tiltController;

  OverlayEntry? _tooltipEntry;
  bool _isHovered = false;
  bool _isDragging = false;
  double? _dragValue;
  double _trackWidth = 1.0;

  @override
  void initState() {
    super.initState();
    _tiltController = AnimationController.unbounded(
      vsync: this,
      value: 0.0,
    );
  }

  @override
  void dispose() {
    _removeTooltip();
    _tiltController.dispose();
    super.dispose();
  }

  double get _safeRange => widget.max > widget.min ? widget.max - widget.min : 1.0;

  double get _currentValue =>
      (_dragValue ?? widget.value).clamp(widget.min, widget.max).toDouble();

  double get _normalizedValue =>
      ((_currentValue - widget.min) / _safeRange).clamp(0.0, 1.0).toDouble();

  double? get _normalizedBuffered {
    final buffered = widget.bufferedValue;
    if (buffered == null) return null;
    return ((buffered - widget.min) / _safeRange).clamp(0.0, 1.0).toDouble();
  }

  void _showOrUpdateTooltip() {
    if (widget.labelBuilder == null) {
      _removeTooltip();
      return;
    }
    if (_tooltipEntry == null) {
      final overlay = Overlay.maybeOf(context);
      if (overlay == null) return;
      _tooltipEntry = OverlayEntry(builder: _buildTooltipOverlay);
      overlay.insert(_tooltipEntry!);
    } else {
      _tooltipEntry?.markNeedsBuild();
    }
  }

  void _removeTooltip() {
    _tooltipEntry?.remove();
    _tooltipEntry = null;
  }

  void _springTiltTo(double target) {
    final simulation = SpringSimulation(
      _tiltSpring,
      _tiltController.value,
      target,
      _tiltController.velocity,
    );
    _tiltController.animateWith(simulation);
  }

  double _valueFromLocalDx(double dx) {
    final ratio = (dx / math.max(_trackWidth, 1.0)).clamp(0.0, 1.0).toDouble();
    return widget.min + ratio * _safeRange;
  }

  void _handleDragStart(double localDx) {
    final nextVal = _valueFromLocalDx(localDx);
    setState(() {
      _isDragging = true;
      _dragValue = nextVal;
    });
    widget.onChanged?.call(nextVal);
    _showOrUpdateTooltip();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final nextVal = _valueFromLocalDx(details.localPosition.dx);
    final deltaX = details.primaryDelta ?? details.delta.dx;
    final targetTilt = (deltaX * 0.018).clamp(-0.22, 0.22).toDouble();
    _tiltController.value = (_tiltController.value * 0.65 + targetTilt * 0.35)
        .clamp(-0.22, 0.22)
        .toDouble();

    setState(() {
      _dragValue = nextVal;
    });
    widget.onChanged?.call(nextVal);
    _showOrUpdateTooltip();
  }

  void _handleDragEnd() {
    final finalVal = _currentValue;
    setState(() {
      _isDragging = false;
      _dragValue = null;
    });
    _springTiltTo(0.0);
    widget.onChangeEnd?.call(finalVal);
    if (!_isHovered) {
      _removeTooltip();
    } else {
      _tooltipEntry?.markNeedsBuild();
    }
  }

  Widget _buildTooltipOverlay(BuildContext context) {
    final builder = widget.labelBuilder;
    if (builder == null) {
      return const SizedBox.shrink();
    }
    final tokens = LiquidGlassTokens.current();
    final label = builder(_currentValue);
    final thumbX = _normalizedValue * _trackWidth;

    return Positioned.fill(
      child: IgnorePointer(
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: Offset(thumbX, -42),
          child: Align(
            alignment: Alignment.topLeft,
            child: FractionalTranslation(
              translation: const Offset(-0.5, 0.0),
              child: AnimatedBuilder(
                animation: _tiltController,
                builder: (context, child) {
                  return Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.rotationZ(_tiltController.value),
                    child: child,
                  );
                },
                child: LiquidGlassSurface(
                  strong: true,
                  blur: 18,
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  tokens: tokens,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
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

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final active = widget.activeColor ?? tokens.accentPrimary;
    final secondary = tokens.accentSecondary;
    final expanded = _isHovered || _isDragging;
    final trackHeight = expanded ? 8.0 : 4.5;
    final thumbSize = _isDragging ? 17.0 : (expanded ? 14.0 : 10.0);
    final ratio = _normalizedValue;
    final buffered = _normalizedBuffered;

    return CompositedTransformTarget(
      link: _layerLink,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _trackWidth = constraints.maxWidth.isFinite && constraints.maxWidth > 0
              ? constraints.maxWidth
              : 1.0;

          return MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              setState(() => _isHovered = true);
              if (widget.labelBuilder != null) {
                _showOrUpdateTooltip();
              }
            },
            onHover: (_) {
              if (_isHovered && !_isDragging && _tooltipEntry != null) {
                _tooltipEntry?.markNeedsBuild();
              }
            },
            onExit: (_) {
              setState(() => _isHovered = false);
              if (!_isDragging) {
                _removeTooltip();
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _handleDragStart(details.localPosition.dx),
              onTapUp: (_) => _handleDragEnd(),
              onHorizontalDragStart: (details) =>
                  _handleDragStart(details.localPosition.dx),
              onHorizontalDragUpdate: _handleDragUpdate,
              onHorizontalDragEnd: (_) => _handleDragEnd(),
              onHorizontalDragCancel: _handleDragEnd,
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: <Widget>[
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      height: trackHeight,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: tokens.isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : const Color(0xFF0F172A).withValues(alpha: 0.12),
                      ),
                    ),
                    if (buffered != null && buffered > 0)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        height: trackHeight,
                        width: _trackWidth * buffered,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: tokens.isDark
                              ? Colors.white.withValues(alpha: 0.24)
                              : const Color(0xFF0F172A).withValues(alpha: 0.20),
                        ),
                      ),
                    AnimatedContainer(
                      duration: _isDragging
                          ? Duration.zero
                          : const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                      height: trackHeight,
                      width:
                          (_trackWidth * ratio).clamp(0.0, _trackWidth).toDouble(),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: <Color>[active, secondary],
                        ),
                        boxShadow: expanded
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: active.withValues(alpha: 0.45),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    Positioned(
                      left: (_trackWidth * ratio - thumbSize / 2)
                          .clamp(0.0, math.max(0.0, _trackWidth - thumbSize))
                          .toDouble(),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: active,
                            width: _isDragging ? 2.5 : 2.0,
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: active.withValues(alpha: 0.45),
                              blurRadius: expanded ? 12 : 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
