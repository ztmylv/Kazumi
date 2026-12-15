import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:kazumi/bean/appbar/drag_to_move_bar.dart' as dtb;
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/widget/embedded_native_control_area.dart';
import 'package:kazumi/bean/widget/kazumi_menu.dart';
import 'package:kazumi/bean/widget/play_pause_icon.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/custom_window_caption.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/pages/player/controller/player_aspect_ratio.dart';
import 'package:kazumi/pages/player/controller/player_super_resolution.dart';
import 'package:kazumi/pages/player/player_adjustment_hud.dart';
import 'package:kazumi/pages/player/player_controller.dart';
import 'package:kazumi/pages/player/player_panel_hold.dart';
import 'package:kazumi/pages/player/player_screenshot_controls.dart';
import 'package:kazumi/pages/settings/danmaku/danmaku_settings_sheet.dart';
import 'package:kazumi/pages/video/video_controller.dart';
import 'package:kazumi/services/player/pip_utils.dart';
import 'package:kazumi/services/player/remote.dart';
import 'package:kazumi/services/player/timed_shutdown_service.dart';
import 'package:kazumi/utils/constants.dart';
import 'package:kazumi/utils/device.dart';

/// Crystal-clear dark-over-video Liquid Glass player HUD accepting the exact
/// same 24-param contract as Kazumi's upstream `PlayerItemPanel`.
class CustomPlayerHud extends StatefulWidget {
  const CustomPlayerHud({
    super.key,
    required this.playerController,
    required this.videoPageController,
    required this.fillsWindow,
    required this.onBackPressed,
    required this.setPlaybackSpeed,
    required this.showDanmakuSwitch,
    required this.handleFullscreen,
    required this.enterAndroidPictureInPicture,
    required this.handleScreenShot,
    required this.showScreenshotCandidates,
    required this.onNextEpisode,
    required this.handleProgressBarDragStart,
    required this.handleProgressBarDragEnd,
    required this.showSuperResolutionDialog,
    required this.panelVisibilityController,
    this.onToggleSidePanel,
    required this.keyboardFocus,
    required this.acquirePlayerPanelHold,
    required this.onMenuVisibilityChanged,
    required this.handleDanmaku,
    required this.skipOP,
    required this.showVideoInfo,
    required this.showSyncPlayPanel,
    required this.pauseForTimedShutdown,
    this.disableAnimations = false,
  });

  final PlayerController playerController;
  final VideoPageController videoPageController;
  final bool fillsWindow;
  final VoidCallback onBackPressed;
  final Future<void> Function(double) setPlaybackSpeed;
  final VoidCallback showDanmakuSwitch;
  final VoidCallback? onToggleSidePanel;
  final VoidCallback handleFullscreen;
  final Future<void> Function() enterAndroidPictureInPicture;
  final VoidCallback handleScreenShot;
  final VoidCallback showScreenshotCandidates;
  final VoidCallback handleProgressBarDragStart;
  final void Function(bool cancelled) handleProgressBarDragEnd;
  final VoidCallback showSuperResolutionDialog;
  final AnimationController panelVisibilityController;
  final FocusNode keyboardFocus;
  final PlayerPanelHold Function() acquirePlayerPanelHold;
  final ValueChanged<bool> onMenuVisibilityChanged;
  final VoidCallback handleDanmaku;
  final VoidCallback onNextEpisode;
  final VoidCallback skipOP;
  final VoidCallback showVideoInfo;
  final VoidCallback showSyncPlayPanel;
  final VoidCallback pauseForTimedShutdown;
  final bool disableAnimations;

  @override
  State<CustomPlayerHud> createState() => _CustomPlayerHudState();
}

class _CustomPlayerHudState extends State<CustomPlayerHud> {
  static final LiquidGlassTokens _hudTokens = LiquidGlassTokens.resolve(
    isDarkMode: true,
    solidColorValue: 0xFF0E0E10,
    bgMode: CustomBgMode.wallpaper,
  );

  static const Color _hudTint = Color(0x9E141418);
  static const Color _hudVermilion = Color(0xFFE5484D);
  static final double _hudBlur =
      (Platform.isWindows || Platform.isLinux) ? 20.0 : 0.0;
  static final double _pillBlur =
      (Platform.isWindows || Platform.isLinux) ? 18.0 : 0.0;

  bool _isDraggingProgress = false;

  PlayerController get playerController => widget.playerController;
  VideoPageController get videoPageController => widget.videoPageController;

  @override
  void dispose() {
    if (_isDraggingProgress) {
      _isDraggingProgress = false;
      final onDragEnd = widget.handleProgressBarDragEnd;
      scheduleMicrotask(() => onDragEnd(true));
    }
    super.dispose();
  }

  String _resolveEpisodeLabel() {
    final selection = videoPageController.selectedEpisode;
    final roads = videoPageController.roadList;
    if (selection.road >= 0 && selection.road < roads.length) {
      final identifiers = roads[selection.road].identifier;
      final index = selection.episode - 1;
      if (index >= 0 && index < identifiers.length) {
        final id = identifiers[index].trim();
        if (id.isNotEmpty) {
          return id;
        }
      }
    }
    return '第 ${selection.episode} 集';
  }

  String _resolveRuleLabel() {
    if (videoPageController.isOfflineMode) {
      return '本地缓存';
    }
    try {
      final name = videoPageController.currentPlugin.name.trim();
      return name.isNotEmpty ? name : '在线源';
    } catch (_) {
      return '在线源';
    }
  }

  void _showDanmakuSettings() {
    showDanmakuSettingsSheet(
      context: context,
      danmakuController: playerController.danmaku.canvasController,
      onUpdateDanmakuSpeed: playerController.updateDanmakuSpeed,
      onTimelineOffsetChanged: playerController.danmaku.canvasController.clear,
    );
  }

  List<Widget> _choiceItems<T>(
    Iterable<T> values, {
    required String Function(T) label,
    required bool Function(T) selected,
    required void Function(T) onSelected,
  }) =>
      [
        for (final value in values)
          KazumiMenuItem(
            onPressed: () => onSelected(value),
            label: label(value),
            selected: selected(value),
          ),
      ];

  List<Widget> get _aspectRatioItems => _choiceItems<PlayerAspectRatio>(
        PlayerAspectRatio.values,
        label: (value) => value.label,
        selected: (value) => value == playerController.panel.aspectRatioMode,
        onSelected: (value) => playerController.panel.aspectRatioMode = value,
      );

  List<Widget> get _speedItems => _choiceItems<double>(
        defaultPlaySpeedList,
        label: (value) => '${value}x',
        selected: (value) => value == playerController.playback.playerSpeed,
        onSelected: widget.setPlaybackSpeed,
      );

  @override
  Widget build(BuildContext context) {
    final animDuration = widget.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240);

    return SizedBox.expand(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScaler = MediaQuery.textScalerOf(context);
          final compact = constraints.maxWidth < textScaler.scale(640);
          final showDesktopVolume = !compact &&
              isDesktop() &&
              constraints.maxWidth >= textScaler.scale(780);
          return Stack(
            alignment: Alignment.center,
            children: [
            // Transient seek / speed / volume-brightness HUDs.
            Positioned(
              top: 26,
              child: Observer(
                builder: (context) {
                  final visible = playerController.panel.showSeekTime;
                  return PlayerSeekHud(
                    visible: visible,
                    currentPosition: visible
                        ? playerController.playback.currentPosition
                        : Duration.zero,
                    playerPosition: visible
                        ? playerController.playback.playerPosition
                        : Duration.zero,
                    duration: visible
                        ? playerController.playback.duration
                        : Duration.zero,
                    direction: playerController.panel.seekDirection,
                    cancelPending: playerController.panel.seekCancelPending,
                    disableAnimations: widget.disableAnimations,
                  );
                },
              ),
            ),
            Positioned(
              top: 26,
              child: Observer(
                builder: (context) => PlayerSpeedHud(
                  visible: playerController.panel.showPlaySpeed,
                  speed: playerController.playback.playerSpeed,
                  disableAnimations: widget.disableAnimations,
                ),
              ),
            ),
            Positioned(
              top: 26,
              child: Observer(
                builder: (context) {
                  final showVolume = playerController.panel.showVolume;
                  final showBrightness = playerController.panel.showBrightness;
                  return PlayerAdjustmentHud(
                    visible: showVolume || showBrightness,
                    type: showVolume
                        ? PlayerAdjustmentHudType.volume
                        : PlayerAdjustmentHudType.brightness,
                    value: showVolume
                        ? playerController.playback.volume
                        : playerController.panel.brightness,
                    disableAnimations: widget.disableAnimations,
                  );
                },
              ),
            ),

            // Center crystal-clear orbit loader while loading or buffering.
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Observer(
                    builder: (context) {
                      final busy = playerController.playback.loading ||
                          playerController.playback.isBuffering;
                      if (!busy) {
                        return const SizedBox.shrink();
                      }
                      return LiquidGlassSurface(
                        strong: true,
                        blur: _pillBlur,
                        tintColor: _hudTint,
                        tokens: _hudTokens,
                        borderRadius:
                            const BorderRadius.all(Radius.circular(18)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const DawnOrbitLoader(
                              size: 28,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              playerController.playback.loading
                                  ? '正在加载视频…'
                                  : '正在缓冲…',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            // Right-edge lock toggle pill (always accessible when locked).
            Positioned(
              right: 16,
              child: Observer(
                builder: (context) {
                  final locked = playerController.panel.lockPanel;
                  final showControls =
                      playerController.panel.showVideoController;
                  final showWhenUnlocked = !isDesktop() && showControls;
                  final visible = locked ? showControls : showWhenUnlocked;
                  return IgnorePointer(
                    ignoring: !visible,
                    child: AnimatedOpacity(
                      opacity: visible ? 1.0 : 0.0,
                      duration: animDuration,
                      curve: Curves.easeOutCubic,
                      child: PlayerPanelHoldMouseRegion(
                        acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
                        cursor: SystemMouseCursors.basic,
                        child: LiquidDroplet(
                          onTap: () {
                            playerController.panel.lockPanel = !locked;
                          },
                          child: Tooltip(
                            message: locked ? '解锁面板' : '锁定面板',
                            child: LiquidGlassSurface(
                              blur: _pillBlur,
                              tintColor: _hudTint,
                              tokens: _hudTokens,
                              borderRadius:
                                  const BorderRadius.all(Radius.circular(999)),
                              padding: const EdgeInsets.all(10),
                              child: Icon(
                                locked
                                    ? Icons.lock_rounded
                                    : Icons.lock_open_rounded,
                                color: locked ? _hudVermilion : Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Top floating crystal Liquid Glass bar.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Observer(
                builder: (context) {
                  final show = !playerController.panel.lockPanel &&
                      playerController.panel.showVideoController;
                  return IgnorePointer(
                    ignoring: !show,
                    child: AnimatedSlide(
                      offset: show ? Offset.zero : const Offset(0, -0.35),
                      duration: animDuration,
                      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                      child: AnimatedOpacity(
                        opacity: show ? 1.0 : 0.0,
                        duration: animDuration,
                        curve: Curves.easeOutCubic,
                        child: _buildTopBar(compact),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Bottom floating crystal Liquid Glass control capsule.
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Observer(
                builder: (context) {
                  final show = !playerController.panel.lockPanel &&
                      playerController.panel.showVideoController;
                  return IgnorePointer(
                    ignoring: !show,
                    child: AnimatedSlide(
                      offset: show ? Offset.zero : const Offset(0, 0.35),
                      duration: animDuration,
                      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                      child: AnimatedOpacity(
                        opacity: show ? 1.0 : 0.0,
                        duration: animDuration,
                        curve: Curves.easeOutCubic,
                        child: _buildBottomCapsule(
                          compact,
                          showDesktopVolume: showDesktopVolume,
                          showTooltip: show,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      ),
    );
  }

  Widget _buildWindowDragArea({required Widget child}) {
    if (Platform.isWindows) {
      return WindowDragArea(child: child);
    }
    return dtb.DragToMoveArea(child: child);
  }

  Widget _buildTopBar(bool compact) {
    final cursor = (videoPageController.isFullscreen &&
            !playerController.panel.showVideoController)
        ? SystemMouseCursors.none
        : SystemMouseCursors.basic;
    final superResActive =
        playerController.playback.superResolutionMode != SuperResolutionMode.off;

    return EmbeddedNativeControlArea(
      requireOffset: compact || !videoPageController.isFullscreen,
      child: SafeArea(
        top: true,
        bottom: false,
        left: !compact && widget.fillsWindow,
        right: !compact && widget.fillsWindow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: PlayerPanelHoldMouseRegion(
            acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
            cursor: cursor,
            child: LiquidGlassSurface(
              tokens: _hudTokens,
              tintColor: _hudTint,
              blur: _hudBlur,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  LiquidDroplet(
                    onTap: widget.onBackPressed,
                    child: const Tooltip(
                      message: '返回',
                      child: Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildWindowDragArea(
                      child: SizedBox(
                        height: 36,
                        width: double.infinity,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${videoPageController.title} · ${_resolveEpisodeLabel()}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: compact ? 13 : 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (!compact) ...[
                                const SizedBox(width: 10),
                                _HudPillBadge(
                                  label: _resolveRuleLabel(),
                                  color: Colors.white,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!compact && superResActive) ...[
                    const SizedBox(width: 6),
                    LiquidDroplet(
                      onTap: widget.showSuperResolutionDialog,
                      child: const _HudPillBadge(
                        label: 'Anime4K',
                        color: _hudVermilion,
                      ),
                    ),
                  ],
                  if (!compact) ...[
                    Tooltip(
                      message: '快进 ${playerController.playback.buttonSkipTime} 秒',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.fast_forward_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: widget.skipOP,
                      ),
                    ),
                    if (isDesktop())
                      PlayerScreenshotControls(
                        controller: playerController.screenshots,
                        onCapture: widget.handleScreenShot,
                        onReview: widget.showScreenshotCandidates,
                      ),
                    _buildMenuPill(
                      tooltip: '视频比例',
                      items: _aspectRatioItems,
                      child: const Icon(
                        Icons.aspect_ratio_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ],
                  if ((isDesktop() &&
                          (compact || !videoPageController.isFullscreen)) ||
                      Platform.isAndroid)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '画中画',
                      icon: const Icon(
                        Icons.picture_in_picture_alt_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                      onPressed: _handlePipToggle,
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '弹幕设置',
                    icon: const Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                    onPressed: _showDanmakuSettings,
                  ),
                  PlayerPanelHoldCollectButton(
                    acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
                    bangumiItem: videoPageController.bangumiItem,
                  ),
                  _buildMoreMenu(compact),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomCapsule(
    bool compact, {
    required bool showDesktopVolume,
    required bool showTooltip,
  }) {
    final cursor = (videoPageController.isFullscreen &&
            !playerController.panel.showVideoController)
        ? SystemMouseCursors.none
        : SystemMouseCursors.basic;

    return SafeArea(
      top: false,
      bottom: !compact && widget.fillsWindow,
      left: !compact && widget.fillsWindow,
      right: !compact && widget.fillsWindow,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 20,
          0,
          compact ? 12 : 20,
          compact ? 12 : 16,
        ),
        child: PlayerPanelHoldMouseRegion(
          acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
          cursor: cursor,
          child: LiquidGlassSurface(
            tokens: _hudTokens,
            tintColor: _hudTint,
            blur: _hudBlur,
            borderRadius: const BorderRadius.all(Radius.circular(22)),
            padding: const EdgeInsets.fromLTRB(16, 8, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // DawnTiltSlider with crisp Vermilion accent over monochrome track.
                Observer(
                  builder: (context) {
                    final total = playerController.playback.duration;
                    final pos = playerController.playback.currentPosition;
                    final buf = playerController.playback.buffer;
                    final totalSec = total.inMilliseconds / 1000.0;
                    final maxSec = totalSec > 0 ? totalSec : 1.0;
                    final posSec =
                        (pos.inMilliseconds / 1000.0).clamp(0.0, maxSec).toDouble();
                    final bufSec =
                        (buf.inMilliseconds / 1000.0).clamp(0.0, maxSec).toDouble();

                    return DawnTiltSlider(
                      value: posSec,
                      bufferedValue: bufSec,
                      min: 0.0,
                      max: maxSec,
                      height: 30,
                      showTooltip: showTooltip,
                      activeColor: _hudVermilion,
                      labelBuilder: (sec) => formatDuration(
                        Duration(milliseconds: (sec * 1000).round()),
                      ),
                      onChanged: (sec) {
                        if (totalSec <= 0) return;
                        if (!_isDraggingProgress) {
                          _isDraggingProgress = true;
                          widget.handleProgressBarDragStart();
                        }
                        playerController.seeking.updateInteractiveSeek(
                          Duration(milliseconds: (sec * 1000).round()),
                        );
                      },
                      onChangeEnd: (sec) {
                        if (totalSec <= 0) return;
                        final target =
                            Duration(milliseconds: (sec * 1000).round());
                        if (_isDraggingProgress) {
                          _isDraggingProgress = false;
                          playerController.seeking
                              .updateInteractiveSeek(target);
                          widget.handleProgressBarDragEnd(false);
                        } else {
                          unawaited(playerController.seek(target));
                        }
                      },
                      onChangeCancel: () {
                        if (_isDraggingProgress) {
                          _isDraggingProgress = false;
                          widget.handleProgressBarDragEnd(true);
                        }
                      },
                    );
                  },
                ),
                const SizedBox(height: 2),
                // Transport & utility controls row.
                Row(
                  children: [
                    Observer(
                      builder: (context) => LiquidDroplet(
                        onTap: () => unawaited(playerController.playOrPause()),
                        child: Tooltip(
                          message:
                              playerController.playback.playing ? '暂停' : '播放',
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: PlayPauseIcon(
                              iconColor: Colors.white,
                              playing: playerController.playback.playing,
                            ),
                          ),
                        ),
                      ),
                    ),
                    LiquidDroplet(
                      onTap: widget.onNextEpisode,
                      child: const Tooltip(
                        message: '下一集',
                        child: Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.skip_next_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Observer(
                              builder: (context) => Text(
                                '${formatDuration(playerController.playback.currentPosition)} / ${formatDuration(playerController.playback.duration)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact ? 12 : 13,
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildDanmakuButton(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (showDesktopVolume) _buildDesktopVolumeControl(),
                    if (!compact) ...[
                      const SizedBox(width: 6),
                      _buildSpeedButton(),
                      const SizedBox(width: 4),
                      LiquidDroplet(
                        onTap: widget.showSuperResolutionDialog,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            playerController.playback.superResolutionMode ==
                                    SuperResolutionMode.off
                                ? '超分'
                                : '超分·开',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: playerController
                                          .playback.superResolutionMode ==
                                      SuperResolutionMode.off
                                  ? Colors.white.withValues(alpha: 0.72)
                                  : _hudVermilion,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (widget.onToggleSidePanel != null)
                      LiquidDroplet(
                        onTap: widget.onToggleSidePanel,
                        child: const Tooltip(
                          message: '选集与评论',
                          child: Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              Icons.menu_open_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    _buildFullscreenButton(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDanmakuButton() {
    return Observer(
      builder: (context) {
        final on = playerController.danmaku.danmakuOn;
        final loading = playerController.danmaku.danmakuLoading;
        return LiquidDroplet(
          enabled: !loading,
          onTap: widget.handleDanmaku,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              color: on
                  ? Colors.white.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.06),
              border: Border.all(
                color: on
                    ? Colors.white.withValues(alpha: 0.42)
                    : Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(
                    on ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                    size: 15,
                    color: on
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.65),
                  ),
                const SizedBox(width: 5),
                Text(
                  loading ? '加载中' : (on ? '弹幕 开' : '弹幕 关'),
                  style: TextStyle(
                    color: on
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopVolumeControl() {
    return Observer(
      builder: (context) {
        final vol = playerController.playback.volume.clamp(0.0, 100.0).toDouble();
        final muted = playerController.muted || vol <= 0.0;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: muted ? '取消静音' : '静音',
              icon: Icon(
                muted
                    ? Icons.volume_off_rounded
                    : (vol < 50
                        ? Icons.volume_down_rounded
                        : Icons.volume_up_rounded),
                color: Colors.white,
                size: 19,
              ),
              onPressed: () => unawaited(playerController.toggleMute()),
            ),
            SizedBox(
              width: 82,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 11),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
                  thumbColor: Colors.white,
                ),
                child: Slider(
                  value: vol,
                  min: 0,
                  max: 100,
                  onChanged: (next) {
                    unawaited(playerController.setVolume(next));
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSpeedButton() {
    return Observer(
      builder: (context) {
        final speed = playerController.playback.playerSpeed;
        return _buildMenuPill(
          items: _speedItems,
          child: Text(
            speed == 1.0 ? '倍速' : '${speed}x',
            style: TextStyle(
              color: speed == 1.0
                  ? Colors.white.withValues(alpha: 0.78)
                  : _hudVermilion,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }

  Widget _buildMenuPill({
    required Widget child,
    required List<Widget> items,
    String? tooltip,
  }) {
    return PlayerPanelHoldMenuAnchor(
      acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
      onVisibilityChanged: widget.onMenuVisibilityChanged,
      builder: (context, toggle) => tooltip == null
          ? TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: toggle,
              child: child,
            )
          : IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: toggle,
              icon: child,
              tooltip: tooltip,
            ),
      menuChildren: items,
    );
  }

  Widget _buildFullscreenButton() {
    return Observer(
      builder: (context) {
        if (videoPageController.isPip) {
          return const SizedBox.shrink();
        }
        if (!isDesktop() &&
            widget.fillsWindow &&
            !videoPageController.isFullscreen) {
          return const SizedBox.shrink();
        }
        final isFull = videoPageController.isFullscreen;
        return LiquidDroplet(
          onTap: widget.handleFullscreen,
          child: Tooltip(
            message: isFull ? '退出全屏' : '全屏',
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                isFull
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMoreMenu(bool compact) {
    return PlayerPanelHoldMenuAnchor(
      acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
      onVisibilityChanged: widget.onMenuVisibilityChanged,
      builder: (context, toggle) => IconButton(
        visualDensity: VisualDensity.compact,
        onPressed: toggle,
        tooltip: '更多选项',
        icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 20),
      ),
      menuChildren: [
        if (compact) ...[
          SubmenuButton(
            menuChildren: _aspectRatioItems,
            child: const Text('视频比例'),
          ),
          SubmenuButton(
            menuChildren: _speedItems,
            child: const Text('倍速'),
          ),
          KazumiMenuItem(
            onPressed: widget.showSuperResolutionDialog,
            label: '超分辨率',
          ),
        ],
        KazumiMenuItem(
          onPressed: widget.showDanmakuSwitch,
          label: '弹幕切换',
        ),
        KazumiMenuItem(
          onPressed: widget.showSyncPlayPanel,
          label: '一起看',
        ),
        KazumiMenuItem(
          onPressed: widget.showVideoInfo,
          label: '视频详情',
        ),
        KazumiMenuItem(
          onPressed: _handleRemoteCast,
          label: '远程投屏',
        ),
        KazumiMenuItem(
          onPressed: playerController.launchExternalPlayer,
          label: '外部播放',
        ),
        SubmenuButton(
          menuChildren: [
            KazumiMenuItem(
              onPressed: TimedShutdownService().cancel,
              label: '不开启',
              selected: !TimedShutdownService().isActive,
            ),
            for (final int minutes in [15, 30, 60])
              KazumiMenuItem(
                onPressed: () {
                  TimedShutdownService().start(
                    minutes,
                    onExpired: widget.pauseForTimedShutdown,
                  );
                  KazumiDialog.showToast(
                    message:
                        '已设置 ${TimedShutdownService().formatMinutesToDisplay(minutes)} 后定时关闭',
                  );
                },
                label: '$minutes 分钟',
                selected: TimedShutdownService().setMinutes == minutes,
              ),
            KazumiMenuItem(
              onPressed: () {
                TimedShutdownService.showCustomTimerDialog(
                  onExpired: widget.pauseForTimedShutdown,
                );
              },
              label: '自定义',
            ),
          ],
          child: ValueListenableBuilder<int>(
            valueListenable: TimedShutdownService().remainingSecondsNotifier,
            builder: (context, remainingSeconds, _) => Text(
              remainingSeconds > 0
                  ? '定时关闭 (${TimedShutdownService().formatRemainingTime()})'
                  : '定时关闭',
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handlePipToggle() async {
    if (isDesktop()) {
      if (videoPageController.isPip) {
        await PipUtils.exitDesktopPIPWindow();
      } else {
        await PipUtils.enterDesktopPIPWindow(
          width: playerController.debug.playerWidth,
          height: playerController.debug.playerHeight,
        );
      }
      videoPageController.isPip = !videoPageController.isPip;
      return;
    }
    await widget.enterAndroidPictureInPicture();
  }

  void _handleRemoteCast() {
    if (playerController.isLocalPlayback) {
      KazumiDialog.showToast(message: '暂不支持离线视频');
      return;
    }
    if (playerController.referer.isNotEmpty) {
      KazumiDialog.showToast(message: '暂不支持该规则');
      return;
    }
    final needRestart = playerController.playback.playing;
    unawaited(playerController.pause());
    RemotePlay()
        .castVideo(playerController.videoUrl, title: playerController.mediaTitle)
        .whenComplete(() {
      if (mounted && needRestart) {
        unawaited(playerController.play());
      }
    });
  }
}

class _HudPillBadge extends StatelessWidget {
  const _HudPillBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        color: color.withValues(alpha: 0.16),
        border: Border.all(
          color: color.withValues(alpha: 0.36),
          width: 1,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
