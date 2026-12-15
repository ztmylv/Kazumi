import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_module.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';

/// Liquid Glass Anime Library / Collect page displaying status tabs,
/// cross-rule watch progress bars, bound rule pills, and live update badges.
class CustomCollectPage extends StatefulWidget {
  const CustomCollectPage({
    super.key,
    required this.onResumeHistory,
  });

  final Future<void> Function(History history) onResumeHistory;

  @override
  State<CustomCollectPage> createState() => _CustomCollectPageState();
}

class _CustomCollectPageState extends State<CustomCollectPage> {
  static const List<CollectType> _tabs = <CollectType>[
    CollectType.watching,
    CollectType.planToWatch,
    CollectType.onHold,
    CollectType.watched,
    CollectType.abandoned,
  ];

  late final CollectController _collectController;
  late final HistoryController _historyController;
  CollectType _selectedType = CollectType.watching;

  @override
  void initState() {
    super.initState();
    _collectController = inject<CollectController>();
    _historyController = inject<HistoryController>();
    _collectController.loadCollectibles();
    if (_historyController.histories.isEmpty) {
      _historyController.init();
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

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        CustomWatchRecordService.instance,
        AnimeUpdateService.instance,
      ]),
      builder: (context, _) {
        return Observer(
          builder: (context) {
            final allCollectibles = _collectController.collectibles.toList();
            final filtered = allCollectibles
                .where((entry) => entry.type == _selectedType.value)
                .toList()
              ..sort((a, b) => b.time.compareTo(a.time));

            return CustomScrollView(
              slivers: <Widget>[
                const SliverToBoxAdapter(child: SizedBox(height: 88)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.collections_bookmark_rounded,
                              size: 20,
                              color: tokens.accentPrimary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '我的追番库',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '共 ${allCollectibles.length} 部',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildStatusTabs(allCollectibles, tokens),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: LiquidGlassSurface(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 22,
                        ),
                        tokens: tokens,
                        child: Text(
                          '「${_selectedType.label}」分类下还没有番剧',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 36),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final crossAxisCount =
                            (width / 350).floor().clamp(1, 4).toInt();
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            mainAxisExtent: 158,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final entry = filtered[index];
                              final item = entry.bangumiItem;
                              final record = CustomWatchRecordService.instance
                                  .getLatestForBangumi(
                                item.id,
                                _historyController.histories,
                              );
                              final update = AnimeUpdateService.instance
                                  .getUpdateForBangumi(item.id);
                              return _CollectLibraryCard(
                                item: item,
                                coverUrl: _coverOf(item),
                                title: _titleOf(item),
                                record: record,
                                updateItem: update,
                                tokens: tokens,
                                onOpenInfo: () => context.pushNamed(
                                  '/info/',
                                  arguments: item,
                                ),
                                onPlay: record == null
                                    ? null
                                    : () {
                                        if (update != null) {
                                          AnimeUpdateService.instance
                                              .markRead(item.id);
                                        }
                                        widget.onResumeHistory(record.history);
                                      },
                              );
                            },
                            childCount: filtered.length,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildStatusTabs(
    List<CollectedBangumi> allCollectibles,
    LiquidGlassTokens tokens,
  ) {
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      padding: const EdgeInsets.all(5),
      blur: 18,
      tokens: tokens,
      child: Row(
        children: <Widget>[
          for (final type in _tabs)
            Expanded(
              child: LiquidSpringPress(
                pressedScale: 0.96,
                onTap: () => setState(() => _selectedType = type),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    color: _selectedType == type
                        ? tokens.accentPrimary.withValues(
                            alpha: tokens.isDark ? 0.26 : 0.18,
                          )
                        : Colors.transparent,
                    border: Border.all(
                      color: _selectedType == type
                          ? tokens.accentPrimary.withValues(alpha: 0.45)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        type.label,
                        style: TextStyle(
                          color: _selectedType == type
                              ? (tokens.isDark
                                  ? Colors.white
                                  : tokens.accentPrimary)
                              : tokens.textSecondary,
                          fontSize: 13,
                          fontWeight: _selectedType == type
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${allCollectibles.where((c) => c.type == type.value).length}',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11.5,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CollectLibraryCard extends StatelessWidget {
  const _CollectLibraryCard({
    required this.item,
    required this.coverUrl,
    required this.title,
    required this.record,
    required this.updateItem,
    required this.tokens,
    required this.onOpenInfo,
    this.onPlay,
  });

  final BangumiItem item;
  final String coverUrl;
  final String title;
  final AggregatedWatchRecord? record;
  final AnimeUpdateItem? updateItem;
  final LiquidGlassTokens tokens;
  final VoidCallback onOpenInfo;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final ratio = (record?.progressRatio ?? 0.0).clamp(0.0, 1.0).toDouble();
    final hasUpdate = updateItem != null;

    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      padding: const EdgeInsets.all(12),
      blur: 18,
      tokens: tokens,
      onTap: onOpenInfo,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Row(
            children: <Widget>[
              NetworkImgLayer(
                src: coverUrl,
                width: 92,
                height: 132,
                borderRadius: BorderRadius.circular(13),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.only(right: hasUpdate ? 76 : 0),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (record != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color:
                              tokens.accentSecondary.withValues(alpha: 0.16),
                          border: Border.all(
                            color:
                                tokens.accentSecondary.withValues(alpha: 0.36),
                          ),
                        ),
                        child: Text(
                          '规则 · ${record!.pluginName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.accentSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      Text(
                        item.airDate.isNotEmpty
                            ? '放送日期 ${item.airDate}'
                            : '尚未开始观看',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    const Spacer(),
                    Text(
                      record != null
                          ? '已看至 第 ${record!.episodeNumber} 集 · ${formatDuration(record!.position)}'
                          : '点击进入详情选择播放源',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 11.5,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (record != null) ...<Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 4,
                          child: LinearProgressIndicator(
                            value: ratio,
                            backgroundColor: tokens.isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFF0F172A)
                                    .withValues(alpha: 0.10),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              hasUpdate ? tokens.danger : tokens.accentPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: <Widget>[
                        if (onPlay != null) ...<Widget>[
                          LiquidSpringPress(
                            pressedScale: 0.94,
                            onTap: onPlay,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                gradient: LinearGradient(
                                  colors: <Color>[
                                    tokens.accentPrimary
                                        .withValues(alpha: 0.28),
                                    tokens.accentSecondary
                                        .withValues(alpha: 0.22),
                                  ],
                                ),
                                border: Border.all(
                                  color: tokens.accentPrimary
                                      .withValues(alpha: 0.50),
                                ),
                              ),
                              child: Text(
                                hasUpdate ? '看新集' : '续播',
                                style: TextStyle(
                                  color: tokens.isDark
                                      ? Colors.white
                                      : tokens.accentPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        LiquidSpringPress(
                          pressedScale: 0.94,
                          onTap: onOpenInfo,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: tokens.isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : const Color(0xFF0F172A)
                                      .withValues(alpha: 0.05),
                              border: Border.all(color: tokens.borderSubtle),
                            ),
                            child: Text(
                              '进入详情',
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasUpdate)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: tokens.danger,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: tokens.danger.withValues(alpha: 0.50),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Text(
                  '新更第${updateItem!.latestEpisode}集',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
