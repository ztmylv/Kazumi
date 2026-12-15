import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/custom/custom_app_identity.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/services/platform/desktop_window_config.dart';
import 'package:window_manager/window_manager.dart';

/// The native Windows move loop starts after Flutter recognizes a drag.
/// Preserve the initial movement, even when the mouse has already been released.
class WindowDragArea extends StatefulWidget {
  const WindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  State<WindowDragArea> createState() => _WindowDragAreaState();
}

class _WindowDragAreaState extends State<WindowDragArea> {
  Offset _delta = Offset.zero;
  bool _held = false;

  Future<void> _move() async {
    if (await windowManager.isFullScreen() || !mounted) return;
    if (!await windowManager.isMaximized()) {
      final origin = await windowManager.getPosition();
      if (!mounted) return;
      if (_delta != Offset.zero) {
        await windowManager.setPosition(origin + _delta);
      }
    }
    if (mounted && _held) await windowManager.startDragging();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (_) {
        _held = true;
        _delta = Offset.zero;
        _move();
      },
      onPanUpdate: (event) => _delta += event.delta,
      onPanCancel: () => _held = false,
      onPanEnd: (_) => _held = false,
      onDoubleTap: () async {
        if (await windowManager.isMaximized()) {
          await windowManager.unmaximize();
        } else {
          await windowManager.maximize();
        }
      },
      child: widget.child,
    );
  }
}

/// Only supply controls when the native Windows frame is hidden.
class CustomWindowCaption extends StatelessWidget {
  const CustomWindowCaption({super.key, required this.tokens});

  final LiquidGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows || DesktopWindowConfig.showWindowButton) {
      return const SizedBox.shrink();
    }
    final brightness = tokens.isDark ? Brightness.dark : Brightness.light;
    return Container(
      height: kWindowCaptionHeight,
      color: tokens.glassTint,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: WindowDragArea(
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        CustomAppIdentity.roundedLogoAsset,
                        width: 16,
                        height: 16,
                        filterQuality: FilterQuality.medium,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        CustomAppIdentity.appName,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: '最小化',
            child: WindowCaptionButton.minimize(
              brightness: brightness,
              onPressed: windowManager.minimize,
            ),
          ),
          _MaximizeButton(brightness: brightness),
          Tooltip(
            message: '关闭',
            // Preserve Kazumi's close confirmation and tray preference.
            child: WindowCaptionButton.close(
              brightness: brightness,
              onPressed: windowManager.close,
            ),
          ),
        ],
      ),
    );
  }
}

class _MaximizeButton extends StatefulWidget {
  const _MaximizeButton({required this.brightness});
  final Brightness brightness;

  @override
  State<_MaximizeButton> createState() => _MaximizeButtonState();
}

class _MaximizeButtonState extends State<_MaximizeButton> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((value) {
      if (mounted) setState(() => _maximized = value);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _maximized ? '还原' : '最大化',
      child: _maximized
          ? WindowCaptionButton.unmaximize(
              brightness: widget.brightness,
              onPressed: windowManager.unmaximize,
            )
          : WindowCaptionButton.maximize(
              brightness: widget.brightness,
              onPressed: windowManager.maximize,
            ),
    );
  }
}
