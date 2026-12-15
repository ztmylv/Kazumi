import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

/// Reactive full-window background renderer supporting Solid, Ambient Glow,
/// and Local Wallpaper modes driven by [CustomStorage.instance].
class CustomBackgroundLayer extends StatelessWidget {
  const CustomBackgroundLayer({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CustomStorage.instance,
      builder: (context, _) {
        final storage = CustomStorage.instance;
        final tokens = LiquidGlassTokens.fromStorage(storage);

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned.fill(
              child: RepaintBoundary(
                child: _buildBackground(storage, tokens),
              ),
            ),
            child,
          ],
        );
      },
    );
  }

  Widget _buildBackground(CustomStorage storage, LiquidGlassTokens tokens) {
    return switch (storage.bgMode) {
      CustomBgMode.solid => AnimatedContainer(
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
          color: tokens.surfaceBg,
        ),
      CustomBgMode.ambient => _AmbientGlowBackground(
          isDark: tokens.isDark,
          seedColor: storage.effectiveAmbientSeedColor,
        ),
      CustomBgMode.wallpaper => _WallpaperBackground(
          isDark: tokens.isDark,
          wallpaperPath: storage.wallpaperPath,
          accentColor: tokens.accentPrimary,
          secondaryColor: tokens.accentSecondary,
        ),
    };
  }
}

class _AmbientGlowBackground extends StatelessWidget {
  const _AmbientGlowBackground({
    required this.isDark,
    required this.seedColor,
  });

  final bool isDark;
  final Color seedColor;

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(seedColor);
    final shiftedHue = (hsl.hue + 48.0) % 360.0;
    final secondaryGlow = hsl
        .withHue(shiftedHue)
        .withSaturation((hsl.saturation * 0.92).clamp(0.25, 0.95).toDouble())
        .toColor();
    final counterHue = (hsl.hue + 210.0) % 360.0;
    final tertiaryGlow = hsl
        .withHue(counterHue)
        .withSaturation((hsl.saturation * 0.72).clamp(0.2, 0.8).toDouble())
        .toColor();

    final baseColor =
        isDark ? const Color(0xFF080B11) : const Color(0xFFF2F6FC);
    final primaryAlpha = isDark ? 0.30 : 0.22;
    final secondaryAlpha = isDark ? 0.22 : 0.16;
    final tertiaryAlpha = isDark ? 0.16 : 0.12;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.78, -0.82),
                radius: 1.15,
                colors: <Color>[
                  seedColor.withValues(alpha: primaryAlpha),
                  seedColor.withValues(alpha: primaryAlpha * 0.28),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 0.45, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.84, -0.32),
                radius: 1.05,
                colors: <Color>[
                  secondaryGlow.withValues(alpha: secondaryAlpha),
                  secondaryGlow.withValues(alpha: secondaryAlpha * 0.24),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 0.5, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.05, 0.95),
                radius: 1.10,
                colors: <Color>[
                  tertiaryGlow.withValues(alpha: tertiaryAlpha),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  baseColor.withValues(alpha: isDark ? 0.14 : 0.10),
                  baseColor.withValues(alpha: isDark ? 0.36 : 0.18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperBackground extends StatelessWidget {
  const _WallpaperBackground({
    required this.isDark,
    required this.wallpaperPath,
    required this.accentColor,
    required this.secondaryColor,
  });

  final bool isDark;
  final String? wallpaperPath;
  final Color accentColor;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    final path = wallpaperPath;
    final hasValidFile =
        path != null && path.isNotEmpty && File(path).existsSync();

    if (!hasValidFile) {
      return _FallbackAuroraMesh(
        isDark: isDark,
        accentColor: accentColor,
        secondaryColor: secondaryColor,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.file(
          File(path),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _FallbackAuroraMesh(
            isDark: isDark,
            accentColor: accentColor,
            secondaryColor: secondaryColor,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? <Color>[
                      Colors.black.withValues(alpha: 0.34),
                      Colors.black.withValues(alpha: 0.50),
                    ]
                  : <Color>[
                      Colors.white.withValues(alpha: 0.28),
                      Colors.white.withValues(alpha: 0.44),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FallbackAuroraMesh extends StatelessWidget {
  const _FallbackAuroraMesh({
    required this.isDark,
    required this.accentColor,
    required this.secondaryColor,
  });

  final bool isDark;
  final Color accentColor;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    final baseColors = isDark
        ? const <Color>[
            Color(0xFF0A0E17),
            Color(0xFF10192B),
            Color(0xFF0B111C),
          ]
        : const <Color>[
            Color(0xFFEAF2FC),
            Color(0xFFF3F6FD),
            Color(0xFFE8EEF9),
          ];

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: baseColors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.7, -0.65),
                radius: 1.0,
                colors: <Color>[
                  accentColor.withValues(alpha: isDark ? 0.24 : 0.20),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.75, 0.55),
                radius: 1.05,
                colors: <Color>[
                  secondaryColor.withValues(alpha: isDark ? 0.22 : 0.18),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
