import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/dialog/adaptive_bottom_sheet.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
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

/// Liquid Glass Anime Detail page matching [InfoPage]'s exact route contract.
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
      await _collectController.addCollect(item, type: CollectType.watching.value);
      DawnToastController.instance.show(
        '已加入追番',
        '已设为「在看」，将自动跟踪最新剧集更新',
        kind: DawnToastKind.success,
      );
    } else {
      await _collectController.deleteCollect(item);
      DawnToastController.instance.show(
        '已取消追番',
        '已从追番库移除',
        kind: DawnToastKind.info,
      );
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _setCollectType(BangumiItem item, CollectType type) async {
    if (type == CollectType.none) {
      await _collectController.deleteCollect(item);
    } else {
      await _collectController.addCollect(item, type: type.value);
      DawnToastController.instance.show(
        '追番状态已更新',
        '当前分类：${type.label}',
        kind: DawnToastKind.success,
      );
    }
    if (mounted) {
      setState(() {});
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
                  final title = _titleOf(item);
                  final coverUrl = _coverOf(item);
                  final collectTypeValue =
                      _collectController.getCollectType(item);
                  final collectType = CollectType.fromValue(collectTypeValue);
                  final record = CustomWatchRecordService.instance
                      .getLatestForBangumi(
                    item.id,
                    _historyController.histories,
                  );
                  final update =
                      AnimeUpdateService.instance.getUpdateForBangumi(item.id);

                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 86, 24, 42),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1040),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _buildHeroCard(
                                  item: item,
                                  title: title,
                                  coverUrl: coverUrl,
                                  collectType: collectType,
                                  record: record,
                                  update: update,
                                  tokens: tokens,
                                ),
                                const SizedBox(height: 18),
                                _buildSectionCard(item, tokens),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 24,
                        right: 24,
                        child: SafeArea(
                          bottom: false,
                          child: _buildFloatingHeader(item, title, tokens),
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

  Widget _buildFloatingHeader(
    BangumiItem item,
    String title,
    LiquidGlassTokens tokens,
  ) {
    return Row(
      children: <Widget>[
        LiquidSpringPress(
          pressedScale: 0.92,
          onTap: () => context.maybePop(),
          child: LiquidGlassSurface(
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
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: LiquidGlassSurface(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              tokens: tokens,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        LiquidGlassSurface(
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          tokens: tokens,
          child: InfoActionsMenu(bangumiItem: item),
        ),
      ],
    );
  }

  Widget _buildHeroCard({
    required BangumiItem item,
    required String title,
    required String coverUrl,
    required CollectType collectType,
    required AggregatedWatchRecord? record,
    required AnimeUpdateItem? update,
    required LiquidGlassTokens tokens,
  }) {
    final posText = record != null ? formatDuration(record.position) : '';
    final recordDuration = record?.duration;
    final durText =
        recordDuration != null ? ' / ${formatDuration(recordDuration)}' : '';

    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(26)),
      padding: const EdgeInsets.all(24),
      tokens: tokens,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          NetworkImgLayer(
            src: coverUrl,
            width: 210,
            height: 296,
            borderRadius: BorderRadius.circular(18),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.2,
                  ),
                ),
                if (item.name.isNotEmpty && item.name != title) ...<Widget>[
                  const SizedBox(height: 5),
                  Text(
                    item.name,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 13.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (item.ratingScore > 0)
                      _MetaPill(
                        icon: Icons.star_rounded,
                        label:
                            '${item.ratingScore.toStringAsFixed(1)} · ${item.votes} 人评分',
                        color: tokens.warning,
                      ),
                    if (item.rank > 0)
                      _MetaPill(
                        icon: Icons.leaderboard_rounded,
                        label: '排名 #${item.rank}',
                        color: tokens.accentSecondary,
                      ),
                    if (item.airDate.isNotEmpty)
                      _MetaPill(
                        icon: Icons.calendar_today_rounded,
                        label: '首播 ${item.airDate}',
                        color: tokens.textSecondary,
                      ),
                    if (update != null)
                      _MetaPill(
                        icon: Icons.auto_awesome_rounded,
                        label: '新更至第 ${update.latestEpisode} 集',
                        color: tokens.danger,
                        solid: true,
                      ),
                  ],
                ),
                if (record != null) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: tokens.accentPrimary.withValues(
                        alpha: tokens.isDark ? 0.14 : 0.10,
                      ),
                      border: Border.all(
                        color: tokens.accentPrimary.withValues(alpha: 0.36),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.history_rounded,
                          size: 17,
                          color: tokens.accentPrimary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '上次看到：第 ${record.episodeNumber} 集 · $posText$durText · 规则：${record.pluginName}',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  item.summary.isNotEmpty
                      ? item.summary
                      : (infoController.isLoading ? '正在加载番剧简介...' : '暂无简介'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 13.5,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (record != null)
                      LiquidSpringPress(
                        onTap: () {
                          if (update != null) {
                            AnimeUpdateService.instance.markRead(item.id);
                          }
                          unawaited(
                            resumeHistoryWithFeedback(context, record.history),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: <Color>[
                                tokens.accentPrimary,
                                tokens.accentSecondary,
                              ],
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color:
                                    tokens.accentPrimary.withValues(alpha: 0.38),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.play_arrow_rounded,
                                size: 20,
                                color: Color(0xFF061019),
                              ),
                              SizedBox(width: 6),
                              Text(
                                '一键按上次规则续播',
                                style: TextStyle(
                                  color: Color(0xFF061019),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    LiquidSpringPress(
                      onTap: _openSourceSheet,
                      child: LiquidGlassSurface(
                        borderRadius:
                            const BorderRadius.all(Radius.circular(999)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        tintColor: record == null
                            ? tokens.accentPrimary.withValues(
                                alpha: tokens.isDark ? 0.26 : 0.18,
                              )
                            : null,
                        tokens: tokens,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.playlist_play_rounded,
                              size: 19,
                              color: tokens.accentPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              record == null ? '开始观看 / 选择播放规则' : '选择/切换播放规则',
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
                    DawnHeartBurstButton(
                      isCollected: collectType.isCollected,
                      label: collectType.isCollected ? collectType.label : '追番',
                      onPressed: () => unawaited(_toggleCollect(item)),
                    ),
                    if (collectType.isCollected)
                      _CollectStatusMenu(
                        currentType: collectType,
                        tokens: tokens,
                        onSelected: (next) =>
                            unawaited(_setCollectType(item, next)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(BangumiItem item, LiquidGlassTokens tokens) {
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      padding: const EdgeInsets.all(20),
      tokens: tokens,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              for (int i = 0; i < _sectionTabs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                LiquidSpringPress(
                  pressedScale: 0.95,
                  onTap: () => _selectTab(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: _activeTab == i
                          ? tokens.accentPrimary.withValues(
                              alpha: tokens.isDark ? 0.24 : 0.16,
                            )
                          : Colors.transparent,
                      border: Border.all(
                        color: _activeTab == i
                            ? tokens.accentPrimary.withValues(alpha: 0.45)
                            : tokens.borderSubtle,
                      ),
                    ),
                    child: Text(
                      _sectionTabs[i],
                      style: TextStyle(
                        color: _activeTab == i
                            ? (tokens.isDark
                                ? Colors.white
                                : tokens.accentPrimary)
                            : tokens.textSecondary,
                        fontSize: 13,
                        fontWeight:
                            _activeTab == i ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          switch (_activeTab) {
            0 => _buildOverviewTab(item, tokens),
            1 => _buildCharactersTab(tokens),
            2 => _buildRelationsTab(tokens),
            _ => _buildStaffTab(tokens),
          },
        ],
      ),
    );
  }

  Widget _buildOverviewTab(BangumiItem item, LiquidGlassTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '剧情简介',
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(
          item.summary.isNotEmpty ? item.summary : '暂无简介',
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 13.5,
            height: 1.65,
          ),
        ),
        if (item.tags.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Text(
            'Bangumi 标签',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final tag in item.tags.take(24))
                LiquidSpringPress(
                  pressedScale: 0.95,
                  onTap: () => context.pushNamed('/search/${tag.name}'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: tokens.isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : const Color(0xFF0F172A).withValues(alpha: 0.05),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Text(
                      '${tag.name} (${tag.count})',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12,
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
        for (final c in chars.take(24))
          SizedBox(
            width: 220,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: tokens.isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFF0F172A).withValues(alpha: 0.04),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Row(
                children: <Widget>[
                  NetworkImgLayer(
                    src: c.avator.medium.isNotEmpty
                        ? c.avator.medium
                        : c.avator.grid,
                    width: 44,
                    height: 44,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          c.info.nameCn.isNotEmpty ? c.info.nameCn : c.name,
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
        for (final rel in relations)
          LiquidSpringPress(
            onTap: () => context.pushNamed('/info/', arguments: rel.bangumiItem),
            child: SizedBox(
              width: 240,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: tokens.isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFF0F172A).withValues(alpha: 0.04),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Row(
                  children: <Widget>[
                    NetworkImgLayer(
                      src: _coverOf(rel.bangumiItem),
                      width: 48,
                      height: 66,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            rel.relation,
                            style: TextStyle(
                              color: tokens.accentPrimary,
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
        for (final entry in staff.take(30))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: tokens.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : const Color(0xFF0F172A).withValues(alpha: 0.04),
              border: Border.all(color: tokens.borderSubtle),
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
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
    this.solid = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: solid ? color : color.withValues(alpha: 0.14),
        border: solid ? null : Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13.5, color: solid ? Colors.white : color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: solid ? Colors.white : color,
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
      color: tokens.glassStrongTint,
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
                      ? tokens.accentPrimary
                      : tokens.textMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  type.label,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        tokens: tokens,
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
