import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';

/// Porcelain & Ink design tokens for the Kazumi Liquid Glass x Editorial UI.
@immutable
class LiquidGlassTokens {
  const LiquidGlassTokens({
    required this.isDark,
    required this.bgMode,
    required this.surfaceBg,
    required this.elevatedSurface,
    required this.quietSurface,
    required this.cardSurface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.glassTint,
    required this.glassStrongTint,
    required this.borderSpecularTop,
    required this.borderBottom,
    required this.borderSubtle,
    required this.hairlineBorder,
    required this.accentPrimary,
    required this.accentEditorial,
    required this.accentSecondary,
    required this.ratingAmber,
    required this.danger,
    required this.warning,
    required this.success,
    required this.glassShadow,
    required this.strongGlassShadow,
  });

  final bool isDark;
  final CustomBgMode bgMode;
  final Color surfaceBg;
  final Color elevatedSurface;
  final Color quietSurface;
  final Color cardSurface;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color glassTint;
  final Color glassStrongTint;
  final Color borderSpecularTop;
  final Color borderBottom;
  final Color borderSubtle;
  final Color hairlineBorder;
  final Color accentPrimary;
  final Color accentEditorial;
  final Color accentSecondary;
  final Color ratingAmber;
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
      return LiquidGlassTokens(
        isDark: true,
        bgMode: bgMode,
        surfaceBg: resolvedSurfaceBg,
        elevatedSurface: const Color(0xFF18181B),
        quietSurface: const Color(0xFF202024),
        cardSurface: const Color(0xFF18181B),
        textPrimary: const Color(0xFFF5F5F7),
        textSecondary: const Color(0xFFA1A1A6),
        textMuted: const Color(0xFF6E6E73),
        glassTint: const Color(0xFF1A1A1E).withValues(alpha: 0.60),
        glassStrongTint: const Color(0xFF18181C).withValues(alpha: 0.86),
        borderSpecularTop: Colors.white.withValues(alpha: 0.34),
        borderBottom: Colors.black.withValues(alpha: 0.32),
        borderSubtle: Colors.white.withValues(alpha: 0.12),
        hairlineBorder: const Color(0x1AFFFFFF),
        accentPrimary: const Color(0xFFF5F5F7),
        accentEditorial: const Color(0xFFE5484D),
        accentSecondary: const Color(0xFFA1A1A6),
        ratingAmber: const Color(0xFFD97706),
        danger: const Color(0xFFE5484D),
        warning: const Color(0xFFD97706),
        success: const Color(0xFF16A34A),
        glassShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.36),
            blurRadius: 24,
            offset: const Offset(0, 10),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.20),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
        strongGlassShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.50),
            blurRadius: 42,
            offset: const Offset(0, 18),
            spreadRadius: -8,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      );
    }

    return LiquidGlassTokens(
      isDark: false,
      bgMode: bgMode,
      surfaceBg: resolvedSurfaceBg,
      elevatedSurface: const Color(0xFFFFFFFF),
      quietSurface: const Color(0xFFF5F5F7),
      cardSurface: const Color(0xFFFFFFFF),
      textPrimary: const Color(0xFF111113),
      textSecondary: const Color(0xFF6E6E73),
      textMuted: const Color(0xFFA1A1A6),
      glassTint: const Color(0xFFFFFFFF).withValues(alpha: 0.62),
      glassStrongTint: const Color(0xFFFFFFFF).withValues(alpha: 0.88),
      borderSpecularTop: const Color(0xFFFFFFFF).withValues(alpha: 0.98),
      borderBottom: const Color(0xFF000000).withValues(alpha: 0.08),
      borderSubtle: const Color(0xFF000000).withValues(alpha: 0.08),
      hairlineBorder: const Color(0x12000000),
      accentPrimary: const Color(0xFF111113),
      accentEditorial: const Color(0xFFE5484D),
      accentSecondary: const Color(0xFF6E6E73),
      ratingAmber: const Color(0xFFD97706),
      danger: const Color(0xFFE5484D),
      warning: const Color(0xFFD97706),
      success: const Color(0xFF16A34A),
      glassShadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 24,
          offset: const Offset(0, 8),
          spreadRadius: -4,
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
      strongGlassShadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.11),
          blurRadius: 38,
          offset: const Offset(0, 16),
          spreadRadius: -6,
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  /// Convenience accessor using the active [CustomStorage] singleton.
  static LiquidGlassTokens current() =>
      LiquidGlassTokens.fromStorage(CustomStorage.instance);
}

/// Builds a crisp Porcelain & Ink Material 3 [ThemeData] matching [CustomStorage].
///
/// Uses an opaque `scaffoldBackgroundColor: tokens.surfaceBg` so upstream Kazumi
/// Scaffolds (Search, Settings, History, Downloads, etc.) render cleanly on the
/// Pure White / Obsidian canvas with zero compositor bleed or Material 3 purple tint.
ThemeData buildCustomThemeData(CustomStorage storage) {
  final tokens = LiquidGlassTokens.fromStorage(storage);
  final brightness = tokens.isDark ? Brightness.dark : Brightness.light;
  final onAccent = tokens.isDark ? const Color(0xFF111113) : Colors.white;
  final surfaceLow =
      tokens.isDark ? const Color(0xFF141417) : const Color(0xFFFAFAFB);
  final surfaceHigh =
      tokens.isDark ? const Color(0xFF242429) : const Color(0xFFF0F0F3);
  final surfaceHighest =
      tokens.isDark ? const Color(0xFF2C2C32) : const Color(0xFFE8E8ED);

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: tokens.accentPrimary,
    onPrimary: onAccent,
    primaryContainer: tokens.quietSurface,
    onPrimaryContainer: tokens.textPrimary,
    secondary: tokens.accentEditorial,
    onSecondary: Colors.white,
    secondaryContainer: tokens.quietSurface,
    onSecondaryContainer: tokens.textPrimary,
    tertiary: tokens.accentSecondary,
    onTertiary: onAccent,
    tertiaryContainer: tokens.quietSurface,
    onTertiaryContainer: tokens.textPrimary,
    error: tokens.danger,
    onError: Colors.white,
    errorContainer: tokens.danger.withValues(alpha: tokens.isDark ? 0.22 : 0.12),
    onErrorContainer: tokens.danger,
    surface: tokens.surfaceBg,
    onSurface: tokens.textPrimary,
    onSurfaceVariant: tokens.textSecondary,
    surfaceContainerLowest: tokens.elevatedSurface,
    surfaceContainerLow: surfaceLow,
    surfaceContainer: tokens.quietSurface,
    surfaceContainerHigh: surfaceHigh,
    surfaceContainerHighest: surfaceHighest,
    outline: tokens.hairlineBorder,
    outlineVariant: tokens.hairlineBorder,
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: tokens.textPrimary,
    onInverseSurface: tokens.surfaceBg,
    inversePrimary: tokens.accentEditorial,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'MI_Sans_Regular',
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.surfaceBg,
    canvasColor: tokens.surfaceBg,
    cardColor: tokens.elevatedSurface,
    dividerColor: tokens.hairlineBorder,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: tokens.isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.035),
    iconTheme: IconThemeData(color: tokens.textPrimary, size: 20),
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.surfaceBg,
      foregroundColor: tokens.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: tokens.textPrimary),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: 'MI_Sans_Regular',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: tokens.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.hairlineBorder),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: tokens.textPrimary,
      textColor: tokens.textPrimary,
      subtitleTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: 'MI_Sans_Regular',
        fontSize: 12.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return onAccent;
        }
        return tokens.isDark ? const Color(0xFFA1A1A6) : Colors.white;
      }),
      trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.accentPrimary;
        }
        return tokens.isDark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.black.withValues(alpha: 0.12);
      }),
      trackOutlineColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.quietSurface,
      hintStyle: TextStyle(color: tokens.textMuted),
      labelStyle: TextStyle(color: tokens.textSecondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: tokens.hairlineBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: tokens.hairlineBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: tokens.accentPrimary, width: 1.4),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.hairlineBorder,
      thickness: 1,
      space: 1,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surfaceLow,
      indicatorColor: tokens.accentPrimary,
      selectedIconTheme: IconThemeData(color: onAccent),
      unselectedIconTheme: IconThemeData(color: tokens.textSecondary),
      selectedLabelTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontWeight: FontWeight.w500,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: tokens.hairlineBorder),
      ),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: 'MI_Sans_Regular',
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: 'MI_Sans_Regular',
        fontSize: 13.5,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: tokens.elevatedSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    textTheme: TextTheme(
      headlineMedium: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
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
        border: Border.all(color: tokens.borderSubtle, width: 1.0),
        boxShadow: tokens.glassShadow,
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
        tokens.textMuted.withValues(alpha: 0.38),
      ),
    ),
  );
}

/// Crystal-clear Apple iOS 26 / `bilalgursen/liquid-glass` floating glass chrome:
/// - Pure neutral translucent `BackdropFilter` (ZERO interior haze or diagonal smear!)
/// - Bevel-only `CustomPainter` rim: outer contact hairline, Fresnel top-left
///   white specular arc, ultra-subtle 0.75px prismatic grazing rim glint,
///   inner bottom meniscus shading, and live cursor-tracked specular gleam.
///
/// Reserved strictly for floating chrome (navbars, popovers, HUD, toasts, badges).
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.strong = false,
    this.blur = 18.0,
    this.tintColor,
    this.width,
    this.height,
    this.onTap,
    this.tokens,
    this.elevationFactor = 0.0,
    this.trackPointer = true,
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
  final double elevationFactor;
  final bool trackPointer;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  Offset? _pointerLocal;

  @override
  Widget build(BuildContext context) {
    final resolvedTokens = widget.tokens ?? LiquidGlassTokens.current();
    final resolvedRadius = widget.borderRadius.resolve(Directionality.of(context));
    final elev = widget.elevationFactor.clamp(0.0, 1.0).toDouble();

    final baseFill = widget.tintColor ??
        (widget.strong ? resolvedTokens.glassStrongTint : resolvedTokens.glassTint);
    final effectiveFill = elev > 0.0 && widget.tintColor == null
        ? baseFill.withValues(
            alpha: (baseFill.a + elev * 0.14).clamp(0.0, 0.94).toDouble(),
          )
        : baseFill;

    final shadows = widget.strong
        ? resolvedTokens.strongGlassShadow
        : <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(
                alpha: (resolvedTokens.isDark ? 0.34 : 0.065) + elev * 0.055,
              ),
              blurRadius: 22.0 + elev * 14.0,
              offset: Offset(0, 7.0 + elev * 5.0),
              spreadRadius: -4.0,
            ),
            BoxShadow(
              color: Colors.black.withValues(
                alpha: (resolvedTokens.isDark ? 0.18 : 0.04) + elev * 0.025,
              ),
              blurRadius: 5.0 + elev * 3.0,
              offset: const Offset(0, 1.5),
            ),
          ];

    Widget interior = CustomPaint(
      foregroundPainter: _CrystalBevelPainter(
        borderRadius: resolvedRadius,
        isDark: resolvedTokens.isDark,
        elevationFactor: elev,
        pointerLocal: _pointerLocal,
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        padding: widget.padding,
        color: effectiveFill,
        child: widget.child,
      ),
    );

    if (widget.onTap != null) {
      interior = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: interior,
      );
    }

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: resolvedRadius,
        child: widget.blur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: widget.blur,
                  sigmaY: widget.blur,
                ),
                child: interior,
              )
            : interior,
      ),
    );

    if (widget.trackPointer || widget.onTap != null) {
      surface = MouseRegion(
        cursor:
            widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        onHover: widget.trackPointer
            ? (event) {
                if (_pointerLocal != event.localPosition) {
                  setState(() => _pointerLocal = event.localPosition);
                }
              }
            : null,
        onExit: widget.trackPointer
            ? (_) {
                if (_pointerLocal != null) {
                  setState(() => _pointerLocal = null);
                }
              }
            : null,
        child: surface,
      );
    }

    return surface;
  }
}

class _CrystalBevelPainter extends CustomPainter {
  const _CrystalBevelPainter({
    required this.borderRadius,
    required this.isDark,
    required this.elevationFactor,
    required this.pointerLocal,
  });

  final BorderRadius borderRadius;
  final bool isDark;
  final double elevationFactor;
  final Offset? pointerLocal;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final outerRRect = borderRadius.toRRect(rect).deflate(0.5);
    final innerRRect = borderRadius.toRRect(rect).deflate(1.5);

    // 1. Subtle inner bottom meniscus shading (1.5px rim only).
    final meniscusPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.transparent,
          Colors.transparent,
          Colors.black.withValues(alpha: isDark ? 0.28 : 0.055),
        ],
        stops: const <double>[0.0, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(innerRRect, meniscusPaint);

    // 2. Ultra-subtle 0.75px prismatic grazing rim glint ONLY on the curved bevel edge.
    final prismAlpha = isDark ? 0.11 : 0.13;
    final prismPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          const Color(0xFFFFD6D6).withValues(alpha: prismAlpha),
          Colors.transparent,
          const Color(0xFFD6E8FF).withValues(alpha: prismAlpha),
        ],
        stops: const <double>[0.0, 0.5, 1.0],
      ).createShader(rect);
    canvas.drawRRect(innerRRect, prismPaint);

    // 3. Bright Fresnel top-left white specular arc.
    final fresnelPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: isDark ? 0.36 : 0.98),
          Colors.white.withValues(alpha: isDark ? 0.10 : 0.52),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.38, 0.78],
      ).createShader(rect);
    canvas.drawRRect(innerRRect, fresnelPaint);

    // 4. Outer crisp contact hairline so white glass pops sharply over #FFFFFF.
    final contactAlpha = isDark
        ? (0.12 + elevationFactor * 0.06)
        : (0.08 + elevationFactor * 0.045);
    final contactPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = (isDark ? Colors.white : Colors.black)
          .withValues(alpha: contactAlpha.clamp(0.0, 1.0).toDouble());
    canvas.drawRRect(outerRRect, contactPaint);

    // 5. Live cursor-tracked specular gleam along the bevel edge.
    final pointer = pointerLocal;
    if (pointer != null) {
      final nx = ((pointer.dx / size.width) * 2.0 - 1.0)
          .clamp(-1.0, 1.0)
          .toDouble();
      final ny = ((pointer.dy / size.height) * 2.0 - 1.0)
          .clamp(-1.0, 1.0)
          .toDouble();
      final gleamPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = RadialGradient(
          center: Alignment(nx, ny),
          radius: 0.65,
          colors: <Color>[
            Colors.white.withValues(alpha: isDark ? 0.42 : 0.95),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(rect);
      canvas.drawRRect(outerRRect, gleamPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CrystalBevelPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isDark != isDark ||
        oldDelegate.elevationFactor != elevationFactor ||
        oldDelegate.pointerLocal != pointerLocal;
  }
}

/// Crisp pure-white architectural gallery card (or `#18181B` in dark mode)
/// with hairline border, smooth `-3px` hover lift, soft gallery shadow bloom,
/// and tactile press response. Zero blur or haze.
class EditorialCard extends StatefulWidget {
  const EditorialCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding,
    this.onTap,
    this.hoverLift = true,
    this.backgroundColor,
  });

  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool hoverLift;
  final Color? backgroundColor;

  @override
  State<EditorialCard> createState() => _EditorialCardState();
}

class _EditorialCardState extends State<EditorialCard> {
  static const Cubic _curve = Cubic(0.22, 1.0, 0.36, 1.0);

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final resolvedRadius =
        widget.borderRadius.resolve(Directionality.of(context));
    final interactive = widget.onTap != null;
    final lifted = widget.hoverLift && _hovered && !_pressed;
    final bgColor = widget.backgroundColor ?? tokens.elevatedSurface;

    final shadow = <BoxShadow>[
      BoxShadow(
        color: Colors.black.withValues(
          alpha: tokens.isDark
              ? (lifted ? 0.42 : 0.24)
              : (lifted ? 0.085 : 0.04),
        ),
        blurRadius: lifted ? 26 : 14,
        offset: Offset(0, lifted ? 10 : 4),
        spreadRadius: lifted ? -4 : -2,
      ),
      BoxShadow(
        color: Colors.black.withValues(
          alpha: tokens.isDark ? 0.18 : 0.025,
        ),
        blurRadius: 4,
        offset: const Offset(0, 1),
      ),
    ];

    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: _curve,
      transform: Matrix4.translationValues(0.0, lifted ? -3.0 : 0.0, 0.0),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: resolvedRadius,
        border: Border.all(
          color: lifted
              ? (tokens.isDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.black.withValues(alpha: 0.12))
              : tokens.hairlineBorder,
          width: 1.0,
        ),
        boxShadow: shadow,
      ),
      child: ClipRRect(
        borderRadius: resolvedRadius,
        child: Padding(
          padding: widget.padding ?? EdgeInsets.zero,
          child: widget.child,
        ),
      ),
    );

    if (interactive) {
      card = AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: card,
      );
    }

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: interactive
          ? Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => setState(() => _pressed = true),
              onPointerUp: (_) => setState(() => _pressed = false),
              onPointerCancel: (_) => setState(() => _pressed = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: card,
              ),
            )
          : card,
    );
  }
}

/// Backward-compatible tactile spring press wrapper powered by [LiquidDroplet]'s
/// analytical spring physics.
class LiquidSpringPress extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return LiquidDroplet(
      onTap: onTap,
      onLongPress: onLongPress,
      hoverScaleX: 1.015,
      hoverScaleY: 1.020,
      pressScale: pressedScale,
      enabled: enabled,
      cursor: cursor,
      child: child,
    );
  }
}
