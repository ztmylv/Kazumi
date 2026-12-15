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
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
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

/// Liquid Glass player HUD overlay accepting the exact same contract as
/// Kazumi's upstream `PlayerItemPanel` so media_kit, danmaku, shortcuts,
/// gestures, PiP, screenshots, and WebView sniffing remain 100% intact.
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
    solidColorValue: CustomStorage.defaultDarkSolidColor,
    bgMode: CustomBgMode.wallpaper,
  );

  late final Animation<Offset> _topOffsetAnimation;
  late final Animation<Offset> _bottomOffsetAnimation;
  late final Animation<double> _fadeAnimation;

  bool _isDraggingProgress = false;

  PlayerController get playerController => widget.playerController;
  VideoPageController get videoPageController => widget.videoPageController;

  @override
  void initState() {
    super.initState();
    final curved = widget.panelVisibilityController.drive(
      CurveTween(curve: Curves.easeOutCubic),
    );
    _fadeAnimation = curved;
    _topOffsetAnimation = curved.drive(
      Tween<Offset>(begin: const Offset(0, -1.1), end: Offset.zero),
    );
    _bottomOffsetAnimation = curved.drive(
      Tween<Offset>(begin: const Offset(0, 1.1), end: Offset.zero),
    );
  }

  @override
  void dispose() {
    if (_isDraggingProgress) {
      _isDraggingProgress = false;
      widget.handleProgressBarDragEnd(true);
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(640);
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

            // Center Liquid Glass orbit loader while loading or buffering.
            IgnorePointer(
              child: Observer(
                builder: (context) {
                  final busy = playerController.playback.loading ||
                      playerController.playback.isBuffering;
                  if (!busy) {
                    return const SizedBox.shrink();
                  }
                  return LiquidGlassSurface(
                    strong: true,
                    blur: 20,
                    tokens: _hudTokens,
                    borderRadius: const BorderRadius.all(Radius.circular(18)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DawnOrbitLoader(
                          size: 30,
                          color: _hudTokens.accentPrimary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          playerController.playback.loading
                              ? '正在加载视频...'
                              : '正在缓冲...',
                          style: TextStyle(
                            color: _hudTokens.textPrimary,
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

            // Right-edge lock toggle pill (always accessible when locked).
            Positioned(
              right: 16,
              child: Observer(
                builder: (context) {
                  final locked = playerController.panel.lockPanel;
                  final showWhenUnlocked =
                      !isDesktop() && playerController.panel.showVideoController;
                  if (!locked && !showWhenUnlocked) {
                    return const SizedBox.shrink();
                  }
                  final visible = widget.disableAnimations
                      ? playerController.panel.showVideoController
                      : true;
                  return Visibility(
                    visible: visible,
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: PlayerPanelHoldMouseRegion(
                        acquirePlayerPanelHold: widget.acquirePlayerPanelHold,
                        cursor: SystemMouseCursors.basic,
                        child: LiquidGlassSurface(
                          tokens: _hudTokens,
                          borderRadius:
                              const BorderRadius.all(Radius.circular(999)),
                          padding: const EdgeInsets.all(4),
                          child: IconButton(
                            icon: Icon(
                              locked
                                  ? Icons.lock_rounded
                                  : Icons.lock_open_rounded,
                              color: locked
                                  ? _hudTokens.accentPrimary
                                  : Colors.white,
                              size: 20,
                            ),
                            tooltip: locked ? '解锁面板' : '锁定面板',
                            onPressed: () {
                              playerController.panel.lockPanel = !locked;
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Top floating Liquid Glass bar.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Observer(
                builder: (context) {
                  final visible = !playerController.panel.lockPanel &&
                      (widget.disableAnimations
                          ? playerController.panel.showVideoController
                          : true);
                  final bar = _buildTopBar(compact);
                  return Visibility(
                    visible: visible,
                    child: widget.disableAnimations
                        ? bar
                        : SlideTransition(
                            position: _topOffsetAnimation,
                            child: FadeTransition(
                              opacity: _fadeAnimation,
                              child: bar,
                            ),
                          ),
                  );
                },
              ),
            ),

            // Bottom floating Liquid Glass control capsule.
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Observer(
                builder: (context) {
                  final visible = !playerController.panel.lockPanel &&
                      (widget.disableAnimations
                          ? playerController.panel.showVideoController
                          : true);
                  final capsule = _buildBottomCapsule(compact);
                  return Visibility(
                    visible: visible,
                    child: widget.disableAnimations
                        ? capsule
                        : SlideTransition(
                            position: _bottomOffsetAnimation,
                            child: FadeTransition(
                              opacity: _fadeAnimation,
                              child: capsule,
                            ),
                          ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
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
              blur: 24,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  LiquidSpringPress(
                    onTap: widget.onBackPressed,
                    child: Tooltip(
                      message: '返回',
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: _hudTokens.textPrimary,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: dtb.DragToMoveArea(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${videoPageController.title} · ${_resolveEpisodeLabel()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _hudTokens.textPrimary,
                                fontSize: compact ? 13 : 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (!compact) ...[
                            const SizedBox(width: 10),
                            _GlassPillBadge(
                              label: _resolveRuleLabel(),
                              color: _hudTokens.accentSecondary,
                            ),
                            if (superResActive) ...[
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: widget.showSuperResolutionDialog,
                                child: _GlassPillBadge(
                                  label: 'Anime4K',
                                  color: _hudTokens.accentPrimary,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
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

  Widget _buildBottomCapsule(bool compact) {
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
            blur: 26,
            borderRadius: const BorderRadius.all(Radius.circular(22)),
            padding: const EdgeInsets.fromLTRB(16, 8, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // DawnTiltSlider progress bar.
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
                      activeColor: _hudTokens.accentPrimary,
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
                    );
                  },
                ),
                const SizedBox(height: 2),
                // Transport & utility controls row.
                Row(
                  children: [
                    Observer(
                      builder: (context) => LiquidSpringPress(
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
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      color: Colors.white,
                      tooltip: '下一集',
                      icon: const Icon(Icons.skip_next_rounded, size: 22),
                      onPressed: widget.onNextEpisode,
                    ),
                    const SizedBox(width: 6),
                    Observer(
                      builder: (context) => Text(
                        '${formatDuration(playerController.playback.currentPosition)} / ${formatDuration(playerController.playback.duration)}',
                        style: TextStyle(
                          color: _hudTokens.textPrimary,
                          fontSize: compact ? 12 : 13,
                          fontWeight: FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _buildDanmakuButton(),
                    const Spacer(),
                    if (!compact && isDesktop()) _buildDesktopVolumeControl(),
                    if (!compact) ...[
                      const SizedBox(width: 6),
                      _buildSpeedButton(),
                      const SizedBox(width: 4),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _hudTokens.textPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: widget.showSuperResolutionDialog,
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
                                ? _hudTokens.textSecondary
                                : _hudTokens.accentPrimary,
                          ),
                        ),
                      ),
                    ],
                    if (widget.onToggleSidePanel != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        color: Colors.white,
                        tooltip: '选集与评论',
                        icon: const Icon(Icons.menu_open_rounded, size: 20),
                        onPressed: widget.onToggleSidePanel,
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
        return LiquidSpringPress(
          enabled: !loading,
          onTap: widget.handleDanmaku,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              color: on
                  ? _hudTokens.accentPrimary.withValues(alpha: 0.20)
                  : Colors.white.withValues(alpha: 0.08),
              border: Border.all(
                color: on
                    ? _hudTokens.accentPrimary.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: _hudTokens.accentPrimary,
                    ),
                  )
                else
                  Icon(
                    on ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                    size: 15,
                    color: on ? _hudTokens.accentPrimary : _hudTokens.textSecondary,
                  ),
                const SizedBox(width: 5),
                Text(
                  loading ? '加载中' : (on ? '弹幕 开' : '弹幕 关'),
                  style: TextStyle(
                    color: on ? _hudTokens.accentPrimary : _hudTokens.textSecondary,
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
                  activeTrackColor: _hudTokens.accentPrimary,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.20),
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
                  ? _hudTokens.textSecondary
                  : _hudTokens.accentPrimary,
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
        return IconButton(
          visualDensity: VisualDensity.compact,
          color: Colors.white,
          icon: Icon(
            isFull ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            size: 21,
          ),
          tooltip: isFull ? '退出全屏' : '全屏',
          onPressed: widget.handleFullscreen,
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

class _GlassPillBadge extends StatelessWidget {
  const _GlassPillBadge({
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
          color: color.withValues(alpha: 0.45),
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
