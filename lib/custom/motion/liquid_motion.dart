import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Closed-form damped harmonic oscillator spring inspired by
/// `bilalgursen/liquid-glass` decoupled X/Y/press physics.
class AnalyticalSpring {
  AnalyticalSpring({
    this.x = 0.0,
    this.v = 0.0,
  });

  double x;
  double v;

  /// Advances the spring analytically by [dt] seconds toward [target]
  /// with natural angular frequency [omega] and damping ratio [zeta].
  void step(double target, double omega, double zeta, double dt) {
    final safeDt = dt.clamp(0.0, 0.05).toDouble();
    if (safeDt <= 0.0) return;

    final x0 = x - target;
    final v0 = v;

    if (zeta < 1.0 - 1e-4) {
      final omegaD = omega * math.sqrt(1.0 - zeta * zeta);
      final decay = math.exp(-zeta * omega * safeDt);
      final cosTerm = math.cos(omegaD * safeDt);
      final sinTerm = math.sin(omegaD * safeDt);
      final c1 = x0;
      final c2 = (v0 + zeta * omega * x0) / omegaD;

      x = target + decay * (c1 * cosTerm + c2 * sinTerm);
      v = decay *
          ((c2 * omegaD - c1 * zeta * omega) * cosTerm -
              (c1 * omegaD + c2 * zeta * omega) * sinTerm);
    } else if ((zeta - 1.0).abs() <= 1e-4) {
      final decay = math.exp(-omega * safeDt);
      final c1 = x0;
      final c2 = v0 + omega * x0;

      x = target + decay * (c1 + c2 * safeDt);
      v = decay * (c2 - omega * (c1 + c2 * safeDt));
    } else {
      final root = omega * math.sqrt(zeta * zeta - 1.0);
      final r1 = -zeta * omega + root;
      final r2 = -zeta * omega - root;
      final c1 = (v0 - r2 * x0) / (r1 - r2);
      final c2 = x0 - c1;
      final e1 = math.exp(r1 * safeDt);
      final e2 = math.exp(r2 * safeDt);

      x = target + c1 * e1 + c2 * e2;
      v = c1 * r1 * e1 + c2 * r2 * e2;
    }
  }

  /// Returns `true` when position and velocity are within [epsilon] of [target].
  bool isSettled(double target, {double epsilon = 0.0005}) {
    return (x - target).abs() < epsilon && v.abs() < epsilon;
  }
}

/// Interactive elastic wrapper driven by three decoupled [AnalyticalSpring]s:
/// - `HOVER_X`: `omega = 17.0, zeta = 0.42`
/// - `HOVER_Y`: `omega = 12.0, zeta = 0.34`
/// - `PRESS`: `omega = 16.0, zeta = 0.42`
///
/// The out-of-phase X/Y springs create genuine elastic water-droplet wobble on
/// hover and press while consuming 0% CPU once settled.
class LiquidDroplet extends StatefulWidget {
  const LiquidDroplet({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.hoverScaleX = 1.032,
    this.hoverScaleY = 1.044,
    this.pressScale = 0.945,
    this.enabled = true,
    this.cursor = SystemMouseCursors.click,
    this.onHoverChanged,
    this.onPointerMoved,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double hoverScaleX;
  final double hoverScaleY;
  final double pressScale;
  final bool enabled;
  final MouseCursor cursor;
  final ValueChanged<bool>? onHoverChanged;
  final ValueChanged<Offset>? onPointerMoved;

  @override
  State<LiquidDroplet> createState() => _LiquidDropletState();
}

class _LiquidDropletState extends State<LiquidDroplet>
    with SingleTickerProviderStateMixin {
  static const double _hoverXOmega = 17.0;
  static const double _hoverXZeta = 0.42;
  static const double _hoverYOmega = 12.0;
  static const double _hoverYZeta = 0.34;
  static const double _pressOmega = 16.0;
  static const double _pressZeta = 0.42;

  late final Ticker _ticker;
  final AnalyticalSpring _scaleX = AnalyticalSpring(x: 1.0);
  final AnalyticalSpring _scaleY = AnalyticalSpring(x: 1.0);
  final AnalyticalSpring _press = AnalyticalSpring(x: 1.0);

  Duration _lastElapsed = Duration.zero;
  bool _hovered = false;
  bool _pressed = false;

  double get _targetScaleX => _hovered ? widget.hoverScaleX : 1.0;
  double get _targetScaleY => _hovered ? widget.hoverScaleY : 1.0;
  double get _targetPress => _pressed ? widget.pressScale : 1.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureTicking() {
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? (1.0 / 60.0)
        : (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;

    final tx = _targetScaleX;
    final ty = _targetScaleY;
    final tp = _targetPress;

    _scaleX.step(tx, _hoverXOmega, _hoverXZeta, dt);
    _scaleY.step(ty, _hoverYOmega, _hoverYZeta, dt);
    _press.step(tp, _pressOmega, _pressZeta, dt);

    if (_scaleX.isSettled(tx) &&
        _scaleY.isSettled(ty) &&
        _press.isSettled(tp)) {
      _scaleX
        ..x = tx
        ..v = 0.0;
      _scaleY
        ..x = ty
        ..v = 0.0;
      _press
        ..x = tp
        ..v = 0.0;
      _ticker.stop();
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    _hovered = value;
    widget.onHoverChanged?.call(value);
    _ensureTicking();
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    _pressed = value;
    _ensureTicking();
  }

  @override
  Widget build(BuildContext context) {
    final interactive =
        widget.enabled && (widget.onTap != null || widget.onLongPress != null);

    final sx = (_scaleX.x * _press.x).clamp(0.84, 1.14).toDouble();
    final sy = (_scaleY.x * _press.x).clamp(0.84, 1.14).toDouble();

    Widget content = Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(sx, sy, 1.0),
      child: widget.child,
    );

    if (!widget.enabled) {
      return content;
    }

    return MouseRegion(
      cursor: interactive ? widget.cursor : MouseCursor.defer,
      onEnter: (_) => _setHovered(true),
      onHover: (event) => widget.onPointerMoved?.call(event.localPosition),
      onExit: (_) => _setHovered(false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: content,
        ),
      ),
    );
  }
}

/// Smooth editorial staggered entrance reveal for gallery grids and lists.
class StaggeredReveal extends StatefulWidget {
  const StaggeredReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.maxStaggerIndex = 12,
    this.stepDelay = const Duration(milliseconds: 26),
    this.duration = const Duration(milliseconds: 400),
    this.slideOffsetY = 16.0,
  });

  final Widget child;
  final int index;
  final int maxStaggerIndex;
  final Duration stepDelay;
  final Duration duration;
  final double slideOffsetY;

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  static const Cubic _editorialCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _slideY;
  late final Animation<double> _scale;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: _editorialCurve,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
    );
    _slideY = Tween<double>(begin: widget.slideOffsetY, end: 0.0)
        .animate(curved);
    _scale = Tween<double>(begin: 0.985, end: 1.0).animate(curved);

    final clampedIndex =
        widget.index.clamp(0, widget.maxStaggerIndex).toInt();
    final delay = widget.stepDelay * clampedIndex;
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(delay, () {
        if (mounted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(
            offset: Offset(0, _slideY.value),
            child: Transform.scale(
              scale: _scale.value,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Presents an anchored spring-scaled Liquid Glass popover (`0.90 -> 1.0` scale,
/// `-10 -> 0` vertical settle, and smooth opacity fade).
Future<T?> showLiquidPopover<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Alignment alignment = Alignment.topRight,
  EdgeInsets padding = const EdgeInsets.only(
    top: 74,
    right: 20,
    left: 20,
    bottom: 20,
  ),
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'popover',
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.34 : 0.14),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (dialogContext, _, _) {
      return SafeArea(
        child: Padding(
          padding: padding,
          child: Align(
            alignment: alignment,
            child: Material(
              type: MaterialType.transparency,
              child: builder(dialogContext),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final scaleCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      final slideCurve = CurvedAnimation(
        parent: animation,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
      );
      final fadeCurve = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      );

      return FadeTransition(
        opacity: fadeCurve,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, inner) {
            final dy = -10.0 * (1.0 - slideCurve.value);
            final scale = 0.90 + 0.10 * scaleCurve.value;
            return Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                alignment: alignment,
                scale: scale,
                child: inner,
              ),
            );
          },
          child: child,
        ),
      );
    },
  );
}
