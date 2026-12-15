import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/custom_window_caption.dart';

/// Reactive full-window background renderer supporting Pure White / Solid,
/// museum-grade subtle Ambient Glow, and Local Wallpaper modes.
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
            Column(
              children: [
                CustomWindowCaption(tokens: tokens),
                Expanded(child: child),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildBackground(CustomStorage storage, LiquidGlassTokens tokens) {
    return switch (storage.bgMode) {
      CustomBgMode.solid => AnimatedContainer(
          duration: const Duration(milliseconds: 300),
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
    final warmShift = hsl
        .withHue((hsl.hue + 28.0) % 360.0)
        .withSaturation((hsl.saturation * 0.65).clamp(0.15, 0.72).toDouble())
        .toColor();

    final baseColor =
        isDark ? const Color(0xFF0E0E10) : const Color(0xFFFFFFFF);
    final primaryAlpha = isDark ? 0.18 : 0.075;
    final secondaryAlpha = isDark ? 0.12 : 0.055;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.80, -0.88),
                radius: 1.15,
                colors: <Color>[
                  seedColor.withValues(alpha: primaryAlpha),
                  seedColor.withValues(alpha: primaryAlpha * 0.25),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 0.45, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.86, -0.40),
                radius: 1.05,
                colors: <Color>[
                  warmShift.withValues(alpha: secondaryAlpha),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 1.0],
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
  });

  final bool isDark;
  final String? wallpaperPath;

  @override
  Widget build(BuildContext context) {
    final path = wallpaperPath;
    final hasValidFile =
        path != null && path.isNotEmpty && File(path).existsSync();

    if (!hasValidFile) {
      return _EditorialPaperFallback(isDark: isDark);
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.file(
          File(path),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _EditorialPaperFallback(isDark: isDark),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? <Color>[
                      Colors.black.withValues(alpha: 0.40),
                      Colors.black.withValues(alpha: 0.54),
                    ]
                  : <Color>[
                      Colors.white.withValues(alpha: 0.42),
                      Colors.white.withValues(alpha: 0.56),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _EditorialPaperFallback extends StatelessWidget {
  const _EditorialPaperFallback({
    required this.isDark,
  });

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const <Color>[
                  Color(0xFF0E0E10),
                  Color(0xFF151518),
                ]
              : const <Color>[
                  Color(0xFFFFFFFF),
                  Color(0xFFF5F5F7),
                ],
        ),
      ),
    );
  }
}
