import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

/// A sliding glass lens shared by the shell navigation and horizontal filters.
class LiquidOptionBar extends StatefulWidget {
  const LiquidOptionBar({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.tokens,
    this.navigation = false,
    this.elevation = 0,
  }) : assert(labels.length > 0),
       assert(selected >= 0 && selected < labels.length);

  final List<Widget> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final LiquidGlassTokens tokens;
  final bool navigation;
  final double elevation;

  @override
  State<LiquidOptionBar> createState() => _LiquidOptionBarState();
}

class _LiquidOptionBarState extends State<LiquidOptionBar>
    with TickerProviderStateMixin {
  final _row = GlobalKey();
  final _snapshot = SnapshotController();
  final _scroll = ScrollController(keepScrollOffset: false);
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selected.toDouble(),
  );
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );
  late final _painter = _LensPainter(_row, _position, _press);
  final _dragSpring = _DragSpring();
  int? _dragSelection;
  bool _overflow = false;
  bool _reduceMotion = false;
  int? _hover;

  double get _inset => widget.navigation ? 5 : 4;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _revealSelection();
  }

  Future<void> _loadShader() async {
    try {
      // Flutter caches the compiled program. Each bar owns its shader uniforms.
      final program = await ui.FragmentProgram.fromAsset(
        'assets/custom/liquid_options.frag',
      );
      if (!mounted) return;
      _painter.shader = program.fragmentShader();
      _snapshot.allowSnapshotting = true;
    } catch (error) {
      // The normal paint path still draws a translucent selection.
      debugPrint('Liquid option shader unavailable: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _position.value = widget.selected.toDouble();
      _press.value = 0;
    }
    _snapshot.clear();
  }

  @override
  void didUpdateWidget(LiquidOptionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _snapshot.clear(); // Includes count, badge and theme changes.
    if (widget.selected != oldWidget.selected ||
        oldWidget.labels.length != widget.labels.length) {
      _settle();
      _revealSelection();
    }
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scroll.hasClients ||
          _scroll.position.maxScrollExtent == 0) {
        return;
      }
      final rect = _painter.slots[widget.selected];
      final viewport = _scroll.position.viewportDimension;
      final center = Directionality.of(context) == TextDirection.rtl
          ? _row.currentContext!.size!.width - rect.center.dx
          : rect.center.dx;
      final target = (center + _inset - viewport / 2).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (_reduceMotion) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 270),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _settle() {
    _dragSelection = null;
    final target = widget.selected.toDouble();
    if (_reduceMotion) {
      _position.value = target;
      return;
    }
    // GlassLens SPRINGS.slide, omega 14 and damping ratio 0.75.
    _position.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 196, damping: 21),
        _position.value,
        target,
        _position.velocity,
        snapToEnd: true,
      ),
    );
  }

  void _drag(DragUpdateDetails event) {
    final slots = _painter.slots;
    final x = event.localPosition.dx - _inset;
    for (int i = 1; i < slots.length; i++) {
      final a = slots[i - 1].center.dx;
      final b = slots[i].center.dx;
      final t = (x - a) / (b - a);
      if (t <= 1 || i == slots.length - 1) {
        final target = i - 1 + t.clamp(0.0, 1.0);
        if (_reduceMotion) {
          _position.value = target;
        } else {
          final tracking = _dragSelection != null && _position.isAnimating;
          _dragSpring.retarget(
            _position.value,
            target,
            _position.velocity,
            tracking ? _position.lastElapsedDuration! : Duration.zero,
          );
          if (!tracking) _position.animateWith(_dragSpring);
        }
        _dragSelection = target.round();
        return;
      }
    }
  }

  void _finishDrag(DragEndDetails details) {
    final selection = _dragSelection;
    _dragSelection = null;
    final previous = widget.selected;
    if (selection == null || selection == previous) {
      _settle();
      return;
    }
    widget.onSelect(selection);
    // didUpdateWidget settles an accepted switch. Only spring back if the
    // parent kept the same selection.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _dragSelection == null && previous == widget.selected) {
        _settle();
      }
    });
  }

  @override
  void dispose() {
    _painter.dispose();
    _position.dispose();
    _press.dispose();
    _snapshot.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    _painter.dark = tokens.isDark;
    final nav = widget.navigation;
    // In a narrow window the scroll view needs the horizontal gesture.
    final allowDrag = nav && !_overflow;
    return LiquidGlassSurface(
      tokens: tokens,
      elevationFactor: widget.elevation,
      borderRadius: BorderRadius.circular(999),
      trackPointer: false,
      tintColor: nav ? null : tokens.quietSurface.withValues(alpha: 0.76),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          scrollbars: false,
          dragDevices: {...ui.PointerDeviceKind.values},
        ),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            final overflow = notification.metrics.maxScrollExtent > 0;
            if (nav && _overflow != overflow) {
              setState(() => _overflow = overflow);
            }
            if (overflow) _revealSelection();
            return false;
          },
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: GestureDetector(
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragUpdate: allowDrag ? _drag : null,
              onHorizontalDragCancel: allowDrag
                  ? () {
                      if (_dragSelection != null) _settle();
                    }
                  : null,
              onHorizontalDragEnd: allowDrag ? _finishDrag : null,
              child: Listener(
                onPointerDown: (_) {
                  if (!_reduceMotion) _press.forward();
                },
                onPointerUp: (_) => _press.reverse(),
                onPointerCancel: (_) => _press.reverse(),
                child: SnapshotWidget(
                  controller: _snapshot,
                  painter: _painter,
                  autoresize: true,
                  child: Padding(
                    padding: EdgeInsets.all(_inset),
                    child: Row(
                      key: _row,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = 0; i < widget.labels.length; i++)
                          _option(i),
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

  Widget _option(int i) {
    final active = widget.selected == i;
    final nav = widget.navigation;
    final tokens = widget.tokens;
    final color = active || _hover == i
        ? tokens.textPrimary
        : tokens.textSecondary;
    return Semantics(
      selected: active,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _highlight(i),
        onExit: (_) {
          if (_hover == i) _highlight(null);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelect(i),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: nav ? 18 : 14,
              vertical: nav ? 9 : 8,
            ),
            child: IconTheme(
              data: IconThemeData(size: 15.5, color: color),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: nav ? 13.5 : 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
                child: widget.labels[i],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _highlight(int? index) {
    setState(() => _hover = index);
    _snapshot.clear();
  }
}

/// Keep the ticker running across pointer events. Restarting it for every
/// sample can leave every frame at time zero during a continuous mouse drag.
class _DragSpring extends Simulation {
  late SpringSimulation _spring;
  double _start = 0;

  void retarget(double from, double to, double velocity, Duration elapsed) {
    _start = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    _spring = SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 1600, damping: 80),
      from,
      to,
      velocity,
      snapToEnd: true,
    );
  }

  @override
  double x(double time) => _spring.x(time - _start);

  @override
  double dx(double time) => _spring.dx(time - _start);

  @override
  bool isDone(double time) => _spring.isDone(time - _start);
}

/// Only the small row of labels is rasterized. Scroll and lens animation reuse
/// that texture, leaving the live backdrop blur outside the snapshot.
class _LensPainter extends SnapshotPainter {
  _LensPainter(this.row, this.position, this.press) {
    position.addListener(notifyListeners);
    press.addListener(notifyListeners);
  }

  final GlobalKey row;
  final AnimationController position;
  final AnimationController press;
  ui.FragmentShader? shader;
  bool dark = false;

  List<Rect> get slots {
    final flex = row.currentContext!.findRenderObject()! as RenderFlex;
    return [
      for (
        RenderBox? box = flex.firstChild;
        box != null;
        box = flex.childAfter(box)
      )
        (box.parentData! as FlexParentData).offset & box.size,
    ];
  }

  Rect _lens(Size size) {
    final rects = slots;
    final index = position.value.clamp(0.0, rects.length - 1.0);
    final slot = Rect.lerp(
      rects[index.floor()],
      rects[index.ceil()],
      index % 1,
    )!;
    final padding = (size.width - row.currentContext!.size!.width) / 2;
    return Rect.fromCenter(
      center: Offset(slot.center.dx + padding, size.height / 2),
      width: slot.width,
      height: slot.height,
    );
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final lens = _lens(size);
    final speed = position.velocity;
    final travel = math.max(press.value, (speed.abs() / 6).clamp(0.0, 1.0));
    // GlassLens travel swell, constrained by the track at both ends.
    final halfWidth = math.min(
      lens.width * (1 + 0.12 * travel) / 2,
      math.min(lens.center.dx, size.width - lens.center.dx) - 1,
    );
    final radius = math.min(
      lens.height * (1 + 0.35 * travel) / 2,
      size.height / 2 - 1,
    );
    final tail = (speed.abs() / 7).clamp(0.0, 1.0);
    final effect = shader!
      ..setFloat(0, image.width / pixelRatio)
      ..setFloat(1, image.height / pixelRatio)
      ..setFloat(2, lens.center.dx)
      ..setFloat(3, lens.center.dy)
      ..setFloat(4, halfWidth)
      ..setFloat(5, radius)
      ..setFloat(6, -speed.sign * (halfWidth + radius * (1.35 * tail - 0.48)))
      ..setFloat(7, radius * 0.74 * tail)
      ..setFloat(8, travel)
      ..setFloat(9, dark ? 1 : 0)
      ..setFloat(10, 1 / pixelRatio)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..drawRect(Offset.zero & size, Paint()..shader = effect)
      ..restore();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    final lens = _lens(size).shift(offset);
    final rrect = RRect.fromRectAndRadius(
      lens,
      Radius.circular(lens.height / 2),
    );
    context.canvas.drawRRect(
      rrect.shift(const Offset(0, 1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.34 : 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    context.canvas.drawRRect(
      rrect,
      Paint()
        ..color = dark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.92),
    );
    context.canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = dark
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.black.withValues(alpha: 0.08),
    );
    painter(context, offset);
  }

  @override
  bool shouldRepaint(_LensPainter oldPainter) => true;

  @override
  void dispose() {
    position.removeListener(notifyListeners);
    press.removeListener(notifyListeners);
    shader?.dispose();
    super.dispose();
  }
}

class LiquidCountLabel extends StatelessWidget {
  const LiquidCountLabel(this.label, {super.key, this.count, this.marker});

  final String label;
  final int? count;
  final Color? marker;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (marker != null) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: marker, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Text(label),
        if (count != null) ...[
          const SizedBox(width: 6),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 11.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}
