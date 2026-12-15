import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/dialog/adaptive_bottom_sheet.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/pages/custom_shell.dart';
import 'package:kazumi/custom/theme/custom_background_layer.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/info/info_actions_menu.dart';
import 'package:kazumi/pages/info/info_controller.dart';
import 'package:kazumi/pages/info/source_sheet.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/services/logging/logger.dart';

/// Porcelain & Ink editorial magazine Anime Detail page matching [InfoPage]'s
/// exact route contract (`inputBangumiItem`, `infoController`, `pluginsController`).
class CustomInfoPage extends StatefulWidget {
  const CustomInfoPage({
    super.key,
    required this.inputBangumiItem,
    required this.infoController,
    required this.pluginsController,
  });

  final BangumiItem inputBangumiItem;
  final InfoController infoController;
  final PluginsController pluginsController;

  @override
  State<CustomInfoPage> createState() => _CustomInfoPageState();
}

class _CustomInfoPageState extends State<CustomInfoPage> {
  static const List<String> _sectionTabs = <String>[
    '概览与标签',
    '角色',
    '关联作品',
    '制作人员',
  ];

  late final CollectController _collectController;
  late final HistoryController _historyController;

  InfoController get infoController => widget.infoController;

  int _activeTab = 0;
  bool _charactersLoading = false;
  bool _charactersLoaded = false;
  bool _staffLoading = false;
  bool _staffLoaded = false;

  @override
  void initState() {
    super.initState();
    _collectController = inject<CollectController>();
    _historyController = inject<HistoryController>();

    infoController.bangumiItem = widget.inputBangumiItem;
    infoController.characterList.clear();
    infoController.clearComments();
    infoController.staffList.clear();
    infoController.clearRelations();
    infoController.pluginSearchResponseList.clear();

    if (_historyController.histories.isEmpty) {
      _historyController.init();
    }
    if (_collectController.collectibles.isEmpty) {
      _collectController.loadCollectibles();
    }
    if (_needsRefresh(infoController.bangumiItem)) {
      unawaited(_refreshMetadata());
    }
  }

  @override
  void dispose() {
    infoController.characterList.clear();
    infoController.clearComments();
    infoController.staffList.clear();
    infoController.clearRelations();
    infoController.pluginSearchResponseList.clear();
    super.dispose();
  }

  bool _needsRefresh(BangumiItem item) {
    final votesCount = item.votesCount;
    return item.summary.isEmpty ||
        votesCount.isEmpty ||
        item.votes <= 0 ||
        votesCount.length < 10;
  }

  Future<void> _refreshMetadata() async {
    try {
      await infoController.queryBangumiInfoByID(
        infoController.bangumiItem.id,
        type: 'attach',
      );
      if (mounted) {
        setState(() {});
      }
    } catch (error) {
      KazumiLogger()
          .e('CustomInfoPage: failed to refresh bangumi info', error: error);
    }
  }

  void _selectTab(int index) {
    setState(() => _activeTab = index);
    if (index == 1 && !_charactersLoaded && !_charactersLoading) {
      unawaited(_loadCharacters());
    } else if (index == 2 && infoController.canLoadRelations) {
      unawaited(_loadRelations());
    } else if (index == 3 && !_staffLoaded && !_staffLoading) {
      unawaited(_loadStaff());
    }
  }

  Future<void> _loadCharacters() async {
    setState(() => _charactersLoading = true);
    try {
      await infoController
          .queryBangumiCharactersByID(infoController.bangumiItem.id);
    } catch (error) {
      KazumiLogger().w('CustomInfoPage: load characters failed', error: error);
    } finally {
      if (mounted) {
        setState(() {
          _charactersLoading = false;
          _charactersLoaded = true;
        });
      }
    }
  }

  Future<void> _loadRelations() async {
    try {
      await infoController
          .queryBangumiRelationsByID(infoController.bangumiItem.id);
    } catch (error) {
      KazumiLogger().w('CustomInfoPage: load relations failed', error: error);
    }
  }

  Future<void> _loadStaff() async {
    setState(() => _staffLoading = true);
    try {
      await infoController
          .queryBangumiStaffsByID(infoController.bangumiItem.id);
    } catch (error) {
      KazumiLogger().w('CustomInfoPage: load staff failed', error: error);
    } finally {
      if (mounted) {
        setState(() {
          _staffLoading = false;
          _staffLoaded = true;
        });
      }
    }
  }

  void _openSourceSheet() {
    if (widget.pluginsController.pluginList.isEmpty) {
      DawnToastController.instance.show(
        '尚未导入播放规则',
        '请先前往规则管理添加视频解析规则',
        kind: DawnToastKind.warning,
        onTap: () {
          if (mounted) {
            context.pushNamed('/settings/plugin/');
          }
        },
      );
      return;
    }
    showAdaptiveBottomSheet<void>(
      context: context,
      maxHeightFactor: 0.88,
      builder: (_) => SourceSheet(infoController: infoController),
    );
  }

  Future<void> _toggleCollect(BangumiItem item) async {
    final currentType = _collectController.getCollectType(item);
    if (currentType == CollectType.none.value) {
      await _collectController.addCollect(
        item,
        type: CollectType.watching.value,
      );
      DawnToastController.instance.show(
        '已加入追番',
        '已设为「在看」，将自动跟踪最新剧集更新',
        kind: DawnToastKind.success,
      );
    } else {
      await _collectController.deleteCollect(item);
      DawnToastController.instance.show(
        '已取消追番',
        '随时可以重新收藏这部番剧',
        kind: DawnToastKind.info,
      );
    }
  }

  static String _coverOf(BangumiItem item) {
    return item.images['large'] ??
        item.images['common'] ??
        item.images['medium'] ??
        item.images['grid'] ??
        '';
  }

  static String _titleOf(BangumiItem item) {
    return item.nameCn.isNotEmpty ? item.nameCn : item.name;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomBackgroundLayer(
        child: DawnToastHost(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              CustomWatchRecordService.instance,
              AnimeUpdateService.instance,
            ]),
            builder: (context, _) {
              return Observer(
                builder: (context) {
                  final item = infoController.bangumiItem;
                  final collectTypeVal = _collectController.getCollectType(item);
                  final collectType = CollectType.fromValue(collectTypeVal);
                  final watchRecord = CustomWatchRecordService.instance
                      .getLatestForBangumi(
                    item.id,
                    _historyController.histories,
                  );
                  final updateItem = AnimeUpdateService.instance
                      .getUpdateForBangumi(item.id);

                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(28, 90, 28, 48),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1040),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _buildHeroSection(
                                  item: item,
                                  collectType: collectType,
                                  watchRecord: watchRecord,
                                  updateItem: updateItem,
                                  tokens: tokens,
                                ),
                                const SizedBox(height: 28),
                                StaggeredReveal(
                                  index: 2,
                                  child: _buildSectionTabs(tokens),
                                ),
                                const SizedBox(height: 16),
                                StaggeredReveal(
                                  index: 3,
                                  child: _buildSectionBody(item, tokens),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        left: 20,
                        right: 20,
                        child: SafeArea(
                          bottom: false,
                          child: _buildFloatingHeader(item, tokens),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingHeader(BangumiItem item, LiquidGlassTokens tokens) {
    return Row(
      children: <Widget>[
        LiquidDroplet(
          onTap: () => context.maybePop(),
          child: LiquidGlassSurface(
            blur: 18,
            elevationFactor: 0.4,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            tokens: tokens,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.arrow_back_rounded,
                  size: 18,
                  color: tokens.textPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  '返回',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        LiquidGlassSurface(
          blur: 18,
          elevationFactor: 0.4,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          tokens: tokens,
          child: InfoActionsMenu(bangumiItem: item),
        ),
      ],
    );
  }

  Widget _buildHeroSection({
    required BangumiItem item,
    required CollectType collectType,
    required AggregatedWatchRecord? watchRecord,
    required AnimeUpdateItem? updateItem,
    required LiquidGlassTokens tokens,
  }) {
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        final poster = Hero(
          tag: 'anime-poster-${item.id}',
          child: Container(
            width: wide ? 228 : 168,
            height: wide ? 316 : 234,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: tokens.isDark ? 0.50 : 0.14,
                  ),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                  spreadRadius: -6,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: NetworkImgLayer(
                src: _coverOf(item),
                width: wide ? 228 : 168,
                height: wide ? 316 : 234,
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
        );

        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _titleOf(item),
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: wide ? 26 : 21,
                fontWeight: FontWeight.w800,
                height: 1.18,
                letterSpacing: -0.5,
              ),
            ),
            if (item.name.isNotEmpty && item.name != _titleOf(item)) ...<Widget>[
              const SizedBox(height: 5),
              Text(
                item.name,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 13.5,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (item.ratingScore > 0)
                  _EditorialMetaPill(
                    icon: Icons.star_rounded,
                    label:
                        '${item.ratingScore.toStringAsFixed(1)} (${item.votes}人)',
                    iconColor: tokens.ratingAmber,
                    tokens: tokens,
                  ),
                if (item.rank > 0)
                  _EditorialMetaPill(
                    icon: Icons.leaderboard_rounded,
                    label: '排名 #${item.rank}',
                    iconColor: tokens.textSecondary,
                    tokens: tokens,
                  ),
                if (item.airDate.isNotEmpty)
                  _EditorialMetaPill(
                    icon: Icons.calendar_today_outlined,
                    label: item.airDate,
                    iconColor: tokens.textSecondary,
                    tokens: tokens,
                  ),
                if (updateItem != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: tokens.accentEditorial,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.fiber_new_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '新更第 ${updateItem.latestEpisode} 集',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            // Clean Watch Record summary pill.
            if (watchRecord != null) ...<Widget>[
              EditorialCard(
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                hoverLift: false,
                backgroundColor: tokens.quietSurface,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tokens.success,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        watchRecord.duration != null
                            ? '上次看到：第 ${watchRecord.episodeNumber} 集 · ${formatDuration(watchRecord.position)} / ${formatDuration(watchRecord.duration!)} · 规则 ${watchRecord.pluginName}'
                            : '上次看到：第 ${watchRecord.episodeNumber} 集 · ${formatDuration(watchRecord.position)} · 规则 ${watchRecord.pluginName}',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            // Primary action bar.
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (watchRecord != null)
                  LiquidDroplet(
                    onTap: () {
                      if (updateItem != null) {
                        AnimeUpdateService.instance.markRead(item.id);
                      }
                      resumeHistoryWithFeedback(context, watchRecord.history);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: tokens.accentPrimary,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 19,
                            color: onPrimary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '一键按上次规则续播',
                            style: TextStyle(
                              color: onPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                LiquidDroplet(
                  onTap: _openSourceSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: watchRecord == null
                          ? tokens.accentPrimary
                          : tokens.elevatedSurface,
                      border: watchRecord == null
                          ? null
                          : Border.all(color: tokens.hairlineBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          watchRecord == null
                              ? Icons.play_arrow_rounded
                              : Icons.swap_horiz_rounded,
                          size: 18,
                          color: watchRecord == null
                              ? onPrimary
                              : tokens.textPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          watchRecord == null ? '开始观看 / 选择规则' : '选择 / 切换播放规则',
                          style: TextStyle(
                            color: watchRecord == null
                                ? onPrimary
                                : tokens.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                DawnHeartBurstButton(
                  isCollected: collectType.isCollected,
                  label: collectType.isCollected ? collectType.label : '追番',
                  onPressed: () => unawaited(_toggleCollect(item)),
                ),
                _CollectStatusMenu(
                  currentType: collectType,
                  tokens: tokens,
                  onSelected: (type) async {
                    await _collectController.addCollect(item, type: type.value);
                    DawnToastController.instance.show(
                      '追番状态已更新',
                      '已标记为「${type.label}」',
                      kind: DawnToastKind.success,
                    );
                  },
                ),
              ],
            ),
            if (item.summary.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                item.summary.trim(),
                maxLines: wide ? 4 : 5,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 13.5,
                  height: 1.65,
                ),
              ),
            ],
          ],
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              poster,
              const SizedBox(width: 28),
              Expanded(child: details),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(child: poster),
            const SizedBox(height: 20),
            details,
          ],
        );
      },
    );
  }

  Widget _buildSectionTabs(LiquidGlassTokens tokens) {
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (int i = 0; i < _sectionTabs.length; i++)
          LiquidDroplet(
            onTap: () => _selectTab(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: const Cubic(0.22, 1.0, 0.36, 1.0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: _activeTab == i
                    ? tokens.accentPrimary
                    : tokens.quietSurface,
                border: _activeTab == i
                    ? null
                    : Border.all(color: tokens.hairlineBorder),
              ),
              child: Text(
                _sectionTabs[i],
                style: TextStyle(
                  color: _activeTab == i ? onPrimary : tokens.textSecondary,
                  fontSize: 13,
                  fontWeight:
                      _activeTab == i ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSectionBody(BangumiItem item, LiquidGlassTokens tokens) {
    return EditorialCard(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      padding: const EdgeInsets.all(22),
      hoverLift: false,
      child: switch (_activeTab) {
        1 => _buildCharactersTab(tokens),
        2 => _buildRelationsTab(tokens),
        3 => _buildStaffTab(tokens),
        _ => _buildOverviewTab(item, tokens),
      },
    );
  }

  Widget _buildOverviewTab(BangumiItem item, LiquidGlassTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '简介',
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          item.summary.isNotEmpty ? item.summary.trim() : '暂无简介',
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 13.5,
            height: 1.72,
          ),
        ),
        if (item.tags.isNotEmpty) ...<Widget>[
          const SizedBox(height: 22),
          Text(
            '标签',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final tag in item.tags.take(24))
                LiquidDroplet(
                  onTap: () => context.pushNamed(
                    '/search/${Uri.encodeComponent(tag.name)}',
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: tokens.quietSurface,
                      border: Border.all(color: tokens.hairlineBorder),
                    ),
                    child: Text(
                      '${tag.name} (${tag.count})',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCharactersTab(LiquidGlassTokens tokens) {
    if (_charactersLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(child: DawnOrbitLoader(size: 36)),
      );
    }
    final chars = infoController.characterList;
    if (chars.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            '暂无角色信息',
            style: TextStyle(color: tokens.textMuted, fontSize: 13.5),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        for (int i = 0; i < chars.take(24).length; i++)
          Builder(
            builder: (context) {
              final c = chars[i];
              return StaggeredReveal(
                index: i,
                child: SizedBox(
                  width: 224,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: tokens.quietSurface,
                      border: Border.all(color: tokens.hairlineBorder),
                    ),
                    child: Row(
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: NetworkImgLayer(
                            src: c.avator.medium.isNotEmpty
                                ? c.avator.medium
                                : c.avator.grid,
                            width: 44,
                            height: 44,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                c.info.nameCn.isNotEmpty
                                    ? c.info.nameCn
                                    : c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                c.relation,
                                maxLines: 1,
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
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildRelationsTab(LiquidGlassTokens tokens) {
    if (infoController.relationsIsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(child: DawnOrbitLoader(size: 36)),
      );
    }
    final relations = infoController.relationList;
    if (relations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            '暂无关联作品',
            style: TextStyle(color: tokens.textMuted, fontSize: 13.5),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        for (int i = 0; i < relations.length; i++)
          Builder(
            builder: (context) {
              final rel = relations[i];
              return StaggeredReveal(
                index: i,
                child: SizedBox(
                  width: 244,
                  child: EditorialCard(
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                    padding: const EdgeInsets.all(10),
                    backgroundColor: tokens.quietSurface,
                    onTap: () =>
                        context.pushNamed('/info/', arguments: rel.bangumiItem),
                    child: Row(
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: NetworkImgLayer(
                            src: _coverOf(rel.bangumiItem),
                            width: 48,
                            height: 66,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                rel.relation,
                                style: TextStyle(
                                  color: tokens.accentEditorial,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _titleOf(rel.bangumiItem),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildStaffTab(LiquidGlassTokens tokens) {
    if (_staffLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(child: DawnOrbitLoader(size: 36)),
      );
    }
    final staff = infoController.staffList;
    if (staff.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            '暂无制作人员信息',
            style: TextStyle(color: tokens.textMuted, fontSize: 13.5),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (int i = 0; i < staff.take(30).length; i++)
          Builder(
            builder: (context) {
              final entry = staff[i];
              return StaggeredReveal(
                index: i,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: tokens.quietSurface,
                    border: Border.all(color: tokens.hairlineBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        entry.staff.nameCN.isNotEmpty
                            ? entry.staff.nameCN
                            : entry.staff.name,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (entry.relations.isNotEmpty)
                        Text(
                          entry.relations.join(' / '),
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11,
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
  }
}

class _EditorialMetaPill extends StatelessWidget {
  const _EditorialMetaPill({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.tokens,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final LiquidGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: tokens.quietSurface,
        border: Border.all(color: tokens.hairlineBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13.5, color: iconColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectStatusMenu extends StatelessWidget {
  const _CollectStatusMenu({
    required this.currentType,
    required this.tokens,
    required this.onSelected,
  });

  final CollectType currentType;
  final LiquidGlassTokens tokens;
  final ValueChanged<CollectType> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<CollectType>(
      tooltip: '切换追番分类',
      onSelected: onSelected,
      color: tokens.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tokens.hairlineBorder),
      ),
      itemBuilder: (context) => <PopupMenuEntry<CollectType>>[
        for (final type in const <CollectType>[
          CollectType.watching,
          CollectType.planToWatch,
          CollectType.onHold,
          CollectType.watched,
          CollectType.abandoned,
        ])
          PopupMenuItem<CollectType>(
            value: type,
            child: Row(
              children: <Widget>[
                Icon(
                  type == currentType
                      ? Icons.check_rounded
                      : Icons.circle_outlined,
                  size: 16,
                  color: type == currentType
                      ? tokens.accentEditorial
                      : tokens.textMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  type.label,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight:
                        type == currentType ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: tokens.quietSurface,
          border: Border.all(color: tokens.hairlineBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '分类',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: tokens.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
