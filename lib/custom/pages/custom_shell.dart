import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/pages/custom_collect_page.dart';
import 'package:kazumi/custom/pages/custom_popular_page.dart';
import 'package:kazumi/custom/pages/custom_timeline_page.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/custom_background_layer.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/custom_theme_studio_popover.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/custom/widgets/liquid_pill_nav.dart';
import 'package:kazumi/custom/widgets/update_center_popover.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/player/history_playback_service.dart';

/// Shared helper that resolves [history] via [HistoryPlaybackService] and pushes
/// `/video/`, showing Dawn Toast feedback and falling back to `/info/` on failure.
Future<void> resumeHistoryWithFeedback(
  BuildContext context,
  History history,
) async {
  final playbackService = inject<HistoryPlaybackService>();
  final title = history.bangumiItem.nameCn.isNotEmpty
      ? history.bangumiItem.nameCn
      : history.bangumiItem.name;

  DawnToastController.instance.show(
    '正在恢复播放',
    '《$title》 · 规则 ${history.adapterName}',
    kind: DawnToastKind.info,
    duration: const Duration(seconds: 2),
  );

  try {
    final result = await playbackService.open(history);
    if (!context.mounted) return;
    switch (result) {
      case HistoryPlaybackReady(:final args):
        await context.pushNamed('/video/', arguments: args);
      case HistoryPlaybackUnavailable(:final reason):
        DawnToastController.instance.show(
          '无法直接续播',
          '$reason，已为你打开详情页',
          kind: DawnToastKind.warning,
        );
        await context.pushNamed('/info/', arguments: history.bangumiItem);
    }
  } catch (error) {
    KazumiLogger().w('CustomShell: resume history failed', error: error);
    if (!context.mounted) return;
    DawnToastController.instance.show(
      '解析线路失败',
      '已为你打开番剧详情页重新选源',
      kind: DawnToastKind.warning,
    );
    await context.pushNamed('/info/', arguments: history.bangumiItem);
  }
}

/// Top-level Liquid Glass desktop shell replacing Kazumi's classic ScaffoldMenu
/// when `CustomStorage.instance.customUiEnabled` is true.
class CustomShell extends StatefulWidget {
  const CustomShell({
    super.key,
    required this.location,
  });

  final String location;

  @override
  State<CustomShell> createState() => _CustomShellState();
}

class _CustomShellState extends State<CustomShell> {
  late final CollectController _collectController;
  late final HistoryController _historyController;
  late final PluginsController _pluginsController;

  int _lastIntervalMinutes = CustomStorage.instance.updateCheckIntervalMinutes;
  Timer? _initialCheckTimer;

  @override
  void initState() {
    super.initState();
    _collectController = inject<CollectController>();
    _historyController = inject<HistoryController>();
    _pluginsController = inject<PluginsController>();

    if (_collectController.collectibles.isEmpty) {
      _collectController.loadCollectibles();
    }
    if (_historyController.histories.isEmpty) {
      _historyController.init();
    }

    CustomStorage.instance.addListener(_onStorageChanged);
    AnimeUpdateService.instance.startPolling(
      collectController: _collectController,
      historyController: _historyController,
      pluginsController: _pluginsController,
      interval: Duration(minutes: _lastIntervalMinutes),
      isWindowsToastEnabled: () => CustomStorage.instance.windowsToastEnabled,
      onNewUpdates: _onNewUpdatesDetected,
    );

    _initialCheckTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      unawaited(
        AnimeUpdateService.instance.checkNow(
          collectController: _collectController,
          historyController: _historyController,
          pluginsController: _pluginsController,
          sendWindowsToast: CustomStorage.instance.windowsToastEnabled,
          onNewUpdates: _onNewUpdatesDetected,
        ),
      );
    });
  }

  @override
  void dispose() {
    _initialCheckTimer?.cancel();
    CustomStorage.instance.removeListener(_onStorageChanged);
    AnimeUpdateService.instance.stopPolling();
    super.dispose();
  }

  void _onStorageChanged() {
    final nextInterval = CustomStorage.instance.updateCheckIntervalMinutes;
    if (nextInterval != _lastIntervalMinutes) {
      _lastIntervalMinutes = nextInterval;
      AnimeUpdateService.instance.updatePollingInterval(
        Duration(minutes: nextInterval),
      );
    }
  }

  void _onNewUpdatesDetected(List<AnimeUpdateItem> newlyDetected) {
    if (newlyDetected.isEmpty || !mounted) return;
    if (newlyDetected.length == 1) {
      final item = newlyDetected.first;
      final title = item.bangumiItem.nameCn.isNotEmpty
          ? item.bangumiItem.nameCn
          : item.bangumiItem.name;
      DawnToastController.instance.show(
        '《$title》更新至第 ${item.latestEpisode} 集',
        item.sourceKind == AnimeUpdateSourceKind.ruleSource
            ? '规则源 ${item.pluginName ?? ''} 已可播，点击查看'
            : 'Bangumi 已放送，点击前往选源',
        kind: DawnToastKind.update,
        onTap: () => _playUpdateItem(item),
      );
    } else {
      DawnToastController.instance.show(
        '发现 ${newlyDetected.length} 部在追番剧更新',
        '点击打开番剧更新中心查看最新集数',
        kind: DawnToastKind.update,
        onTap: _openUpdateCenter,
      );
    }
  }

  Future<void> _playUpdateItem(AnimeUpdateItem item) async {
    if (!mounted) return;
    if (item.sourceKind == AnimeUpdateSourceKind.ruleSource &&
        item.history != null) {
      await resumeHistoryWithFeedback(context, item.history!);
    } else {
      await context.pushNamed('/info/', arguments: item.bangumiItem);
    }
  }

  void _triggerManualUpdateCheck() {
    unawaited(
      AnimeUpdateService.instance
          .checkNow(
        collectController: _collectController,
        historyController: _historyController,
        pluginsController: _pluginsController,
        sendWindowsToast: CustomStorage.instance.windowsToastEnabled,
        onNewUpdates: _onNewUpdatesDetected,
      )
          .then((newlyDetected) {
        if (!mounted) return;
        if (newlyDetected.isEmpty) {
          DawnToastController.instance.show(
            '检测完成',
            '当前共有 ${AnimeUpdateService.instance.updates.length} 部在追番剧有新集数',
            kind: DawnToastKind.success,
          );
        }
      }),
    );
  }

  void _openUpdateCenter() {
    if (!mounted) return;
    unawaited(
      UpdateCenterPopover.show(
        context,
        onPlayUpdate: _playUpdateItem,
        onRefresh: _triggerManualUpdateCheck,
      ),
    );
  }

  String get _activeTabId {
    final loc = widget.location;
    if (loc.contains('/timeline')) return 'timeline';
    if (loc.contains('/collect')) return 'collect';
    if (loc.contains('/my')) return 'my';
    return 'popular';
  }

  Widget _buildActiveTabBody() {
    return switch (_activeTabId) {
      'timeline' => CustomTimelinePage(
          onResumeHistory: (history) =>
              resumeHistoryWithFeedback(context, history),
        ),
      'collect' => CustomCollectPage(
          onResumeHistory: (history) =>
              resumeHistoryWithFeedback(context, history),
        ),
      'my' => _CustomMyHubView(
          collectController: _collectController,
          historyController: _historyController,
          pluginsController: _pluginsController,
          onCheckUpdates: _triggerManualUpdateCheck,
          onOpenThemeStudio: () => CustomThemeStudioPopover.show(
            context,
            onSwitchToClassicUi: () =>
                CustomStorage.instance.setCustomUiEnabled(false),
          ),
        ),
      _ => CustomPopularPage(
          onResumeHistory: (history) =>
              resumeHistoryWithFeedback(context, history),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final activeId = _activeTabId;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomBackgroundLayer(
        child: DawnToastHost(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: KeyedSubtree(
                    key: ValueKey<String>(activeId),
                    child: _buildActiveTabBody(),
                  ),
                ),
              ),
              Positioned(
                top: 6,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: ListenableBuilder(
                    listenable: AnimeUpdateService.instance,
                    builder: (context, _) {
                      final unread = AnimeUpdateService.instance.unreadCount;
                      return LiquidPillNavBar(
                        items: <LiquidNavItem>[
                          const LiquidNavItem(
                            id: 'popular',
                            label: '推荐',
                            icon: Icons.explore_rounded,
                          ),
                          const LiquidNavItem(
                            id: 'timeline',
                            label: '新番',
                            icon: Icons.calendar_today_rounded,
                          ),
                          LiquidNavItem(
                            id: 'collect',
                            label: '追番',
                            icon: Icons.favorite_rounded,
                            badgeCount: unread,
                          ),
                          const LiquidNavItem(
                            id: 'my',
                            label: '我的',
                            icon: Icons.space_dashboard_rounded,
                          ),
                        ],
                        activeId: activeId,
                        unreadUpdateCount: unread,
                        onSelect: (id) => context.navigate('/tab/$id/'),
                        onSearchTap: () => context.pushNamed('/search/'),
                        onBellTap: _openUpdateCenter,
                        onThemeTap: () => CustomThemeStudioPopover.show(
                          context,
                          onSwitchToClassicUi: () =>
                              CustomStorage.instance.setCustomUiEnabled(false),
                        ),
                        onSettingsTap: () => context.pushNamed('/settings/'),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomMyHubView extends StatelessWidget {
  const _CustomMyHubView({
    required this.collectController,
    required this.historyController,
    required this.pluginsController,
    required this.onCheckUpdates,
    required this.onOpenThemeStudio,
  });

  final CollectController collectController;
  final HistoryController historyController;
  final PluginsController pluginsController;
  final VoidCallback onCheckUpdates;
  final VoidCallback onOpenThemeStudio;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 92, 24, 36),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LiquidGlassSurface(
                  borderRadius: const BorderRadius.all(Radius.circular(24)),
                  padding: const EdgeInsets.all(22),
                  tokens: tokens,
                  child: Observer(
                    builder: (_) {
                      return Row(
                        children: <Widget>[
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: LinearGradient(
                                colors: <Color>[
                                  tokens.accentPrimary.withValues(alpha: 0.30),
                                  tokens.accentSecondary
                                      .withValues(alpha: 0.24),
                                ],
                              ),
                              border: Border.all(
                                color: tokens.accentPrimary
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 26,
                              color: tokens.accentPrimary,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Kazumi Liquid Glass',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '已追番 ${collectController.collectibles.length} 部 · 历史记录 ${historyController.histories.length} 条 · 规则源 ${pluginsController.pluginList.length} 个',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          LiquidSpringPress(
                            onTap: onCheckUpdates,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: tokens.accentPrimary
                                    .withValues(alpha: 0.22),
                                border: Border.all(
                                  color: tokens.accentPrimary
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: ListenableBuilder(
                                listenable: AnimeUpdateService.instance,
                                builder: (context, _) {
                                  if (AnimeUpdateService.instance.isChecking) {
                                    return DawnOrbitLoader(
                                      size: 18,
                                      color: tokens.accentPrimary,
                                    );
                                  }
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                        color: tokens.accentPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '立即检测更新',
                                        style: TextStyle(
                                          color: tokens.isDark
                                              ? Colors.white
                                              : tokens.accentPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth > 720 ? 3 : 2;
                    final cards = <_HubActionTile>[
                      _HubActionTile(
                        title: '观看历史',
                        subtitle: '查看跨规则播放进度与记录',
                        icon: Icons.history_rounded,
                        color: tokens.accentPrimary,
                        onTap: () => context.pushNamed('/settings/history/'),
                      ),
                      _HubActionTile(
                        title: '离线缓存',
                        subtitle: '管理本地已下载番剧剧集',
                        icon: Icons.download_done_rounded,
                        color: tokens.accentSecondary,
                        onTap: () => context.pushNamed('/settings/download/'),
                      ),
                      _HubActionTile(
                        title: '规则管理',
                        subtitle: '管理与导入视频解析规则',
                        icon: Icons.extension_rounded,
                        color: tokens.success,
                        onTap: () => context.pushNamed('/settings/plugin/'),
                      ),
                      _HubActionTile(
                        title: '外观与背景工坊',
                        subtitle: '切换明暗主题、氛围光与壁纸',
                        icon: Icons.palette_rounded,
                        color: const Color(0xFFA78BFA),
                        onTap: onOpenThemeStudio,
                      ),
                      _HubActionTile(
                        title: '应用设置',
                        subtitle: '播放器、弹幕、同步与网络选项',
                        icon: Icons.settings_rounded,
                        color: tokens.warning,
                        onTap: () => context.pushNamed('/settings/'),
                      ),
                      _HubActionTile(
                        title: '关于 Kazumi',
                        subtitle: '版本信息、开源致谢与检查更新',
                        icon: Icons.info_outline_rounded,
                        color: tokens.textSecondary,
                        onTap: () => context.pushNamed('/settings/about/'),
                      ),
                    ];
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: cards.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        mainAxisExtent: 108,
                      ),
                      itemBuilder: (context, index) {
                        final tile = cards[index];
                        return LiquidSpringPress(
                          onTap: tile.onTap,
                          child: LiquidGlassSurface(
                            borderRadius:
                                const BorderRadius.all(Radius.circular(20)),
                            padding: const EdgeInsets.all(16),
                            tokens: tokens,
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(13),
                                    color: tile.color.withValues(alpha: 0.16),
                                    border: Border.all(
                                      color: tile.color.withValues(alpha: 0.36),
                                    ),
                                  ),
                                  child: Icon(
                                    tile.icon,
                                    size: 21,
                                    color: tile.color,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        tile.title,
                                        style: TextStyle(
                                          color: tokens.textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        tile.subtitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: tokens.textMuted,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 20),
                LiquidSpringPress(
                  onTap: () => CustomStorage.instance.setCustomUiEnabled(false),
                  child: LiquidGlassSurface(
                    borderRadius: const BorderRadius.all(Radius.circular(18)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    tokens: tokens,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 19,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '切回原版 Kazumi UI',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HubActionTile {
  const _HubActionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}
