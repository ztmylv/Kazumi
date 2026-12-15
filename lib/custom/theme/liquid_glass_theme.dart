import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';

/// Visual design tokens for the Kazumi Liquid Glass theme.
@immutable
class LiquidGlassTokens {
  const LiquidGlassTokens({
    required this.isDark,
    required this.bgMode,
    required this.surfaceBg,
    required this.cardSurface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.glassTint,
    required this.glassStrongTint,
    required this.borderSpecularTop,
    required this.borderBottom,
    required this.borderSubtle,
    required this.chromaticSheen,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.danger,
    required this.warning,
    required this.success,
    required this.glassShadow,
    required this.strongGlassShadow,
  });

  final bool isDark;
  final CustomBgMode bgMode;
  final Color surfaceBg;
  final Color cardSurface;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color glassTint;
  final Color glassStrongTint;
  final Color borderSpecularTop;
  final Color borderBottom;
  final Color borderSubtle;
  final LinearGradient chromaticSheen;
  final Color accentPrimary;
  final Color accentSecondary;
  final Color danger;
  final Color warning;
  final Color success;
  final List<BoxShadow> glassShadow;
  final List<BoxShadow> strongGlassShadow;

  factory LiquidGlassTokens.fromStorage(CustomStorage storage) {
    return LiquidGlassTokens.resolve(
      isDarkMode: storage.isDarkMode,
      solidColorValue: storage.solidColorValue,
      bgMode: storage.bgMode,
    );
  }

  factory LiquidGlassTokens.resolve({
    required bool isDarkMode,
    required int solidColorValue,
    required CustomBgMode bgMode,
  }) {
    final rawSolid = Color(solidColorValue);
    final rawLum = rawSolid.computeLuminance();
    final Color resolvedSurfaceBg;
    if (isDarkMode) {
      resolvedSurfaceBg = rawLum > 0.55
          ? const Color(CustomStorage.defaultDarkSolidColor)
          : rawSolid;
    } else {
      resolvedSurfaceBg = rawLum < 0.35
          ? const Color(CustomStorage.defaultLightSolidColor)
          : rawSolid;
    }

    if (isDarkMode) {
      final double baseAlpha = bgMode == CustomBgMode.wallpaper ? 0.60 : 0.50;
      final double strongAlpha = bgMode == CustomBgMode.wallpaper ? 0.84 : 0.78;
      return LiquidGlassTokens(
        isDark: true,
        bgMode: bgMode,
        surfaceBg: resolvedSurfaceBg,
        cardSurface: const Color(0xFF141925).withValues(alpha: 0.62),
        textPrimary: const Color(0xFFF4F7FC),
        textSecondary: const Color(0xFFA6B3C9),
        textMuted: const Color(0xFF707E96),
        glassTint: const Color(0xFF151B28).withValues(alpha: baseAlpha),
        glassStrongTint: const Color(0xFF121723).withValues(alpha: strongAlpha),
        borderSpecularTop: Colors.white.withValues(alpha: 0.24),
        borderBottom: Colors.white.withValues(alpha: 0.06),
        borderSubtle: Colors.white.withValues(alpha: 0.11),
        chromaticSheen: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            const Color(0xFF5EEAD4).withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.04),
            const Color(0xFF38BDF8).withValues(alpha: 0.08),
          ],
          stops: const <double>[0.0, 0.52, 1.0],
        ),
        accentPrimary: const Color(0xFF5EEAD4),
        accentSecondary: const Color(0xFF38BDF8),
        danger: const Color(0xFFFB7185),
        warning: const Color(0xFFFBBF24),
        success: const Color(0xFF34D399),
        glassShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.34),
            blurRadius: 28,
            offset: const Offset(0, 12),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 2),
          ),
        ],
        strongGlassShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 40,
            offset: const Offset(0, 18),
            spreadRadius: -8,
          ),
        ],
      );
    }

    final double baseAlpha = bgMode == CustomBgMode.wallpaper ? 0.70 : 0.64;
    final double strongAlpha = bgMode == CustomBgMode.wallpaper ? 0.90 : 0.86;
    return LiquidGlassTokens(
      isDark: false,
      bgMode: bgMode,
      surfaceBg: resolvedSurfaceBg,
      cardSurface: Colors.white.withValues(alpha: 0.72),
      textPrimary: const Color(0xFF0F172A),
      textSecondary: const Color(0xFF475569),
      textMuted: const Color(0xFF64748B),
      glassTint: Colors.white.withValues(alpha: baseAlpha),
      glassStrongTint: Colors.white.withValues(alpha: strongAlpha),
      borderSpecularTop: Colors.white.withValues(alpha: 0.92),
      borderBottom: const Color(0xFF0F172A).withValues(alpha: 0.08),
      borderSubtle: const Color(0xFF0F172A).withValues(alpha: 0.10),
      chromaticSheen: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          const Color(0xFF0EA5E9).withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.35),
          const Color(0xFF6366F1).withValues(alpha: 0.07),
        ],
        stops: const <double>[0.0, 0.5, 1.0],
      ),
      accentPrimary: const Color(0xFF0EA5E9),
      accentSecondary: const Color(0xFF6366F1),
      danger: const Color(0xFFE11D48),
      warning: const Color(0xFFD97706),
      success: const Color(0xFF059669),
      glassShadow: <BoxShadow>[
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.08),
          blurRadius: 24,
          offset: const Offset(0, 10),
          spreadRadius: -6,
        ),
        BoxShadow(
          color: const Color(0xFF0EA5E9).withValues(alpha: 0.05),
          blurRadius: 14,
          offset: const Offset(0, 2),
        ),
      ],
      strongGlassShadow: <BoxShadow>[
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.14),
          blurRadius: 36,
          offset: const Offset(0, 16),
          spreadRadius: -8,
        ),
      ],
    );
  }

  /// Convenience accessor using the active [CustomStorage] singleton.
  static LiquidGlassTokens current() =>
      LiquidGlassTokens.fromStorage(CustomStorage.instance);
}

/// Builds a clean Material 3 [ThemeData] aligned with [CustomStorage].
ThemeData buildCustomThemeData(CustomStorage storage) {
  final tokens = LiquidGlassTokens.fromStorage(storage);
  final brightness = tokens.isDark ? Brightness.dark : Brightness.light;
  final baseColorScheme = ColorScheme.fromSeed(
    seedColor: tokens.accentPrimary,
    brightness: brightness,
  );
  final colorScheme = baseColorScheme.copyWith(
    primary: tokens.accentPrimary,
    secondary: tokens.accentSecondary,
    surface: tokens.surfaceBg,
    onSurface: tokens.textPrimary,
    error: tokens.danger,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'MI_Sans_Regular',
    colorScheme: colorScheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: tokens.surfaceBg,
    dividerColor: tokens.borderSubtle,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: tokens.isDark
        ? Colors.white.withValues(alpha: 0.05)
        : const Color(0xFF0F172A).withValues(alpha: 0.04),
    iconTheme: IconThemeData(color: tokens.textPrimary, size: 20),
    textTheme: TextTheme(
      headlineMedium: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(color: tokens.textPrimary),
      bodyMedium: TextStyle(color: tokens.textSecondary),
      bodySmall: TextStyle(color: tokens.textMuted),
      labelLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.glassStrongTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSpecularTop, width: 0.8),
      ),
      textStyle: TextStyle(
        color: tokens.textPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(999),
      thickness: const WidgetStatePropertyAll<double>(6),
      thumbColor: WidgetStatePropertyAll<Color>(
        tokens.textMuted.withValues(alpha: 0.35),
      ),
    ),
  );
}

/// Frosted Liquid Glass container with layered specular top rim, chromatic
/// sheen, and soft ambient elevation shadow.
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.strong = false,
    this.blur = 22.0,
    this.tintColor,
    this.width,
    this.height,
    this.onTap,
    this.tokens,
  });

  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool strong;
  final double blur;
  final Color? tintColor;
  final double? width;
  final double? height;
  final VoidCallback? onTap;
  final LiquidGlassTokens? tokens;

  @override
  Widget build(BuildContext context) {
    final resolvedTokens = tokens ?? LiquidGlassTokens.current();
    final resolvedRadius = borderRadius.resolve(Directionality.of(context));
    final fillColor = tintColor ??
        (strong ? resolvedTokens.glassStrongTint : resolvedTokens.glassTint);

    Widget content = CustomPaint(
      foregroundPainter: _SpecularRimPainter(
        borderRadius: resolvedRadius,
        topColor: resolvedTokens.borderSpecularTop,
        midColor: resolvedTokens.borderSubtle,
        bottomColor: resolvedTokens.borderBottom,
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: resolvedRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              fillColor.withValues(
                alpha: (fillColor.a + (resolvedTokens.isDark ? 0.06 : 0.08))
                    .clamp(0.0, 1.0)
                    .toDouble(),
              ),
              fillColor,
            ],
          ),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: resolvedRadius,
          gradient: resolvedTokens.chromaticSheen,
        ),
        child: child,
      ),
    );

    if (onTap != null) {
      content = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: content,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
        boxShadow: strong
            ? resolvedTokens.strongGlassShadow
            : resolvedTokens.glassShadow,
      ),
      child: ClipRRect(
        borderRadius: resolvedRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: content,
        ),
      ),
    );
  }
}

class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.borderRadius,
    required this.topColor,
    required this.midColor,
    required this.bottomColor,
  });

  final BorderRadius borderRadius;
  final Color topColor;
  final Color midColor;
  final Color bottomColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(0.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[topColor, midColor, bottomColor],
        stops: const <double>[0.0, 0.42, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.topColor != topColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.bottomColor != bottomColor;
  }
}

/// Tactile spring scale-down wrapper inspired by Liquid Glass micro-press physics.
class LiquidSpringPress extends StatefulWidget {
  const LiquidSpringPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.95,
    this.enabled = true,
    this.cursor = SystemMouseCursors.click,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool enabled;
  final MouseCursor cursor;

  @override
  State<LiquidSpringPress> createState() => _LiquidSpringPressState();
}

class _LiquidSpringPressState extends State<LiquidSpringPress>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _pressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 560.0,
    damping: 26.0,
  );
  static const SpringDescription _releaseSpring = SpringDescription(
    mass: 1.0,
    stiffness: 420.0,
    damping: 18.0,
  );

  late final AnimationController _scaleController;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController.unbounded(
      vsync: this,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  void _animateScale(double target, SpringDescription spring) {
    final simulation = SpringSimulation(
      spring,
      _scaleController.value,
      target,
      _scaleController.velocity,
    );
    _scaleController.animateWith(simulation);
  }

  void _handleDown() {
    if (!widget.enabled) return;
    _animateScale(widget.pressedScale, _pressSpring);
  }

  void _handleUp() {
    if (!widget.enabled) return;
    _animateScale(1.0, _releaseSpring);
  }

  @override
  Widget build(BuildContext context) {
    final interactive =
        widget.enabled && (widget.onTap != null || widget.onLongPress != null);

    Widget result = AnimatedBuilder(
      animation: _scaleController,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleController.value.clamp(0.82, 1.08).toDouble(),
          child: child,
        );
      },
      child: widget.child,
    );

    if (!widget.enabled) {
      return result;
    }

    result = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _handleDown(),
      onPointerUp: (_) => _handleUp(),
      onPointerCancel: (_) => _handleUp(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: result,
      ),
    );

    if (interactive) {
      result = MouseRegion(
        cursor: widget.cursor,
        child: result,
      );
    }

    return result;
  }
}
