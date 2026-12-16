import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
// The custom shell renders its own tab bodies instead of a RouterOutlet.
// Modular 7 exposes reportNestedLocation only on its delegate.
// ignore: implementation_imports
import 'package:flutter_modular/src/navigation/modular_router_delegate.dart';
import 'package:kazumi/custom/custom_app_identity.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/upstream_update/upstream_kazumi_update_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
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

/// Top-level Porcelain & Ink + Crystal Liquid Glass desktop shell replacing
/// Kazumi's classic ScaffoldMenu when `CustomStorage.instance.customUiEnabled` is true.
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
  static const List<String> _tabOrder = <String>[
    'popular',
    'timeline',
    'collect',
    'my',
  ];

  late final CollectController _collectController;
  late final HistoryController _historyController;
  late final PluginsController _pluginsController;

  int _lastIntervalMinutes = CustomStorage.instance.updateCheckIntervalMinutes;
  Timer? _initialCheckTimer;

  late int _selectedTabIndex;
  int _tabSlideDirection = 1;
  double _scrollElevation = 0.0;

  @override
  void initState() {
    super.initState();
    _collectController = inject<CollectController>();
    _historyController = inject<HistoryController>();
    _pluginsController = inject<PluginsController>();
    _selectedTabIndex = _indexForLocation(widget.location);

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
    UpstreamKazumiUpdateService.instance.startPolling(
      interval: Duration(minutes: _lastIntervalMinutes),
      initialDelay: const Duration(seconds: 4),
      isWindowsToastEnabled: () => CustomStorage.instance.windowsToastEnabled,
      onNewAlert: _onUpstreamAppAlert,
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
  void didUpdateWidget(covariant CustomShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _activateTab(_indexForLocation(widget.location));
    }
  }

  @override
  void dispose() {
    _initialCheckTimer?.cancel();
    CustomStorage.instance.removeListener(_onStorageChanged);
    AnimeUpdateService.instance.stopPolling();
    UpstreamKazumiUpdateService.instance.stopPolling();
    super.dispose();
  }

  void _onStorageChanged() {
    final nextInterval = CustomStorage.instance.updateCheckIntervalMinutes;
    if (nextInterval != _lastIntervalMinutes) {
      _lastIntervalMinutes = nextInterval;
      AnimeUpdateService.instance.updatePollingInterval(
        Duration(minutes: nextInterval),
      );
      UpstreamKazumiUpdateService.instance.updatePollingInterval(
        Duration(minutes: nextInterval),
        isWindowsToastEnabled: () => CustomStorage.instance.windowsToastEnabled,
        onNewAlert: _onUpstreamAppAlert,
      );
    }
  }

  void _onUpstreamAppAlert(String title, String body) {
    if (!mounted) return;
    DawnToastController.instance.show(
      title,
      body,
      kind: DawnToastKind.update,
      duration: const Duration(seconds: 6),
      onTap: () => context.pushNamed('/settings/update'),
    );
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
      UpstreamKazumiUpdateService.instance.checkNow(
        notifyOnNew: true,
        sendWindowsToast: CustomStorage.instance.windowsToastEnabled,
        onNewAlert: _onUpstreamAppAlert,
      ),
    );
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
            '当前共有 ${AnimeUpdateService.instance.updates.length} 部当季在追新番有新集数',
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
        onOpenAppUpdates: () => context.pushNamed('/settings/update'),
      ),
    );
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return false;
    }
    final next = (notification.metrics.pixels / 72.0).clamp(0.0, 1.0).toDouble();
    if ((next - _scrollElevation).abs() >= 0.02 ||
        (next == 0.0 && _scrollElevation != 0.0) ||
        (next == 1.0 && _scrollElevation != 1.0)) {
      setState(() => _scrollElevation = next);
    }
    return false;
  }

  int _indexForLocation(String location) {
    final segments = Uri.parse(location).pathSegments;
    final index = _tabOrder.indexWhere(segments.contains);
    return index < 0 ? 0 : index;
  }

  void _activateTab(int index) {
    _tabSlideDirection = index >= _selectedTabIndex ? 1 : -1;
    _selectedTabIndex = index;
    _scrollElevation = 0;
  }

  void _selectTab(String id) {
    final index = _tabOrder.indexOf(id);
    if (index < 0 || index == _selectedTabIndex) return;
    // Root navigate() replaces the shell and destroys the moving lens.
    // Update the body in place and report the tab URL just like an outlet.
    setState(() => _activateTab(index));
    final delegate = Router.of(context).routerDelegate;
    if (delegate is ModularRouterDelegate) {
      delegate.reportNestedLocation(Uri.parse('/tab/$id/'));
    }
  }

  Widget _buildActiveTabBody(String activeId) {
    return switch (activeId) {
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
    final activeId = _tabOrder[_selectedTabIndex];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomBackgroundLayer(
        child: DawnToastHost(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handleScrollNotification,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    reverseDuration: const Duration(milliseconds: 220),
                    switchInCurve: const Cubic(0.22, 1.0, 0.36, 1.0),
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) {
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      );
                    },
                    transitionBuilder: (child, animation) {
                      final isIncoming =
                          child.key == ValueKey<String>(activeId);
                      final offsetX = isIncoming
                          ? 0.045 * _tabSlideDirection
                          : -0.03 * _tabSlideDirection;
                      final slide = Tween<Offset>(
                        begin: Offset(offsetX, 0),
                        end: Offset.zero,
                      ).animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(position: slide, child: child),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<String>(activeId),
                      child: _buildActiveTabBody(activeId),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: ListenableBuilder(
                    listenable: Listenable.merge(<Listenable>[
                      AnimeUpdateService.instance,
                      UpstreamKazumiUpdateService.instance,
                    ]),
                    builder: (context, _) {
                      final unread = AnimeUpdateService.instance.unreadCount;
                      final appUnread =
                          UpstreamKazumiUpdateService.instance.hasUnreadAppUpdate
                              ? 1
                              : 0;
                      return LiquidPillNavBar(
                        scrollElevation: _scrollElevation,
                        items: <LiquidNavItem>[
                          const LiquidNavItem(
                            id: 'popular',
                            label: '推荐',
                            icon: Icons.explore_outlined,
                          ),
                          const LiquidNavItem(
                            id: 'timeline',
                            label: '新番',
                            icon: Icons.calendar_today_outlined,
                          ),
                          LiquidNavItem(
                            id: 'collect',
                            label: '追番',
                            icon: Icons.bookmark_border_rounded,
                            badgeCount: unread,
                          ),
                          const LiquidNavItem(
                            id: 'my',
                            label: '我的',
                            icon: Icons.grid_view_rounded,
                          ),
                        ],
                        activeId: activeId,
                        unreadUpdateCount: unread + appUnread,
                        onSelect: _selectTab,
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

/// Editorial pure-white architectural hub for "我的" (zero LiquidGlassSurface
/// smear on bento tiles).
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
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 96, 28, 44),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Top architectural overview banner.
                StaggeredReveal(
                  index: 0,
                  child: EditorialCard(
                    borderRadius: const BorderRadius.all(Radius.circular(22)),
                    padding: const EdgeInsets.all(24),
                    hoverLift: false,
                    child: Observer(
                      builder: (_) {
                        return Row(
                          children: <Widget>[
                            SizedBox(
                              width: 54,
                              height: 54,
                              child: Image.asset(
                                CustomAppIdentity.roundedLogoAsset,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    CustomAppIdentity.appName,
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '追番 ${collectController.collectibles.length} 部  ·  历史 ${historyController.histories.length} 条  ·  规则源 ${pluginsController.pluginList.length} 个',
                                    style: TextStyle(
                                      color: tokens.textSecondary,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ListenableBuilder(
                              listenable: AnimeUpdateService.instance,
                              builder: (context, _) {
                                final checking =
                                    AnimeUpdateService.instance.isChecking;
                                return LiquidDroplet(
                                  enabled: !checking,
                                  onTap: onCheckUpdates,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: tokens.accentPrimary,
                                    ),
                                    child: checking
                                        ? DawnOrbitLoader(
                                            size: 18,
                                            color: onPrimary,
                                          )
                                        : Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                Icons.refresh_rounded,
                                                size: 16,
                                                color: onPrimary,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '检测追番更新',
                                                style: TextStyle(
                                                  color: onPrimary,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // Crisp pure-white architectural bento grid.
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth > 720 ? 3 : 2;
                    final cards = <_HubActionTile>[
                      _HubActionTile(
                        title: '观看历史',
                        subtitle: '查看跨规则播放进度与记录',
                        icon: Icons.history_rounded,
                        onTap: () => context.pushNamed('/settings/history/'),
                      ),
                      _HubActionTile(
                        title: '离线缓存',
                        subtitle: '管理本地已下载番剧剧集',
                        icon: Icons.download_done_rounded,
                        onTap: () => context.pushNamed('/settings/download/'),
                      ),
                      _HubActionTile(
                        title: '规则管理',
                        subtitle: '管理与导入视频解析规则',
                        icon: Icons.extension_outlined,
                        onTap: () => context.pushNamed('/settings/plugin/'),
                      ),
                      _HubActionTile(
                        title: '外观与背景工坊',
                        subtitle: '切换画布配色、主题与壁纸',
                        icon: Icons.palette_outlined,
                        onTap: onOpenThemeStudio,
                      ),
                      _HubActionTile(
                        title: '应用设置',
                        subtitle: '播放器、弹幕、同步与网络选项',
                        icon: Icons.tune_rounded,
                        onTap: () => context.pushNamed('/settings/'),
                      ),
                      _HubActionTile(
                        title: '关于 ${CustomAppIdentity.appName}',
                        subtitle: '版本信息、开源致谢与检查更新',
                        icon: Icons.info_outline_rounded,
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
                        return StaggeredReveal(
                          index: index + 1,
                          child: EditorialCard(
                            borderRadius:
                                const BorderRadius.all(Radius.circular(18)),
                            padding: const EdgeInsets.all(16),
                            onTap: tile.onTap,
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    color: tokens.quietSurface,
                                    border: Border.all(
                                      color: tokens.hairlineBorder,
                                    ),
                                  ),
                                  child: Icon(
                                    tile.icon,
                                    size: 20,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 14),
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
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        tile.subtitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: tokens.textMuted,
                                          fontSize: 12,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: tokens.textMuted,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 22),
                StaggeredReveal(
                  index: 7,
                  child: EditorialCard(
                    borderRadius: const BorderRadius.all(Radius.circular(16)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    onTap: () =>
                        CustomStorage.instance.setCustomUiEnabled(false),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '切回原版 Kazumi UI',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13.5,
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
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
}
