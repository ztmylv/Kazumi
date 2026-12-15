import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_module.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';

/// Porcelain & Ink editorial Anime Library / Collect page displaying
/// Obsidian Ink status tabs, razor-sharp covers, cross-rule watch progress
/// bars, bound rule pills, and crisp Vermilion/Emerald update badges.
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
                const SliverToBoxAdapter(child: SizedBox(height: 92)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 4, 28, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: <Widget>[
                            Text(
                              '我的追番库',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.35,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '共 ${allCollectibles.length} 部',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 13,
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
                      child: EditorialCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 22,
                        ),
                        hoverLift: false,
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
                    padding: const EdgeInsets.fromLTRB(28, 2, 28, 40),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final crossAxisCount =
                            (width / 360).floor().clamp(1, 4).toInt();
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            mainAxisExtent: 162,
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
                              return StaggeredReveal(
                                index: index,
                                child: _CollectEditorialCard(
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
                                ),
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
    List<CollectedBangumi> all,
    LiquidGlassTokens tokens,
  ) {
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final type in _tabs)
          Builder(
            builder: (context) {
              final selected = _selectedType == type;
              final count = all.where((e) => e.type == type.value).length;
              return LiquidDroplet(
                hoverScaleX: 1.03,
                hoverScaleY: 1.04,
                pressScale: 0.94,
                onTap: () => setState(() => _selectedType = type),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: selected ? tokens.accentPrimary : tokens.quietSurface,
                    border: selected
                        ? null
                        : Border.all(color: tokens.hairlineBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        type.label,
                        style: TextStyle(
                          color: selected ? onPrimary : tokens.textPrimary,
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$count',
                        style: TextStyle(
                          color: selected
                              ? onPrimary.withValues(alpha: 0.72)
                              : tokens.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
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

class _CollectEditorialCard extends StatefulWidget {
  const _CollectEditorialCard({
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
  State<_CollectEditorialCard> createState() => _CollectEditorialCardState();
}

class _CollectEditorialCardState extends State<_CollectEditorialCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final item = widget.item;
    final record = widget.record;
    final updateItem = widget.updateItem;
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    final progressLabel = record == null
        ? '尚未开始观看'
        : record.duration != null
            ? '已看至 第 ${record.episodeNumber} 集 · ${formatDuration(record.position)} / ${formatDuration(record.duration!)}'
            : '已看至 第 ${record.episodeNumber} 集 · ${formatDuration(record.position)}';

    final isRuleUpdate = updateItem != null &&
        updateItem.sourceKind == AnimeUpdateSourceKind.ruleSource;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: EditorialCard(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        padding: const EdgeInsets.all(12),
        onTap: widget.onOpenInfo,
        child: Row(
          children: <Widget>[
            // Razor-sharp cover with smooth hover zoom & Hero flight.
            Hero(
              tag: 'anime-poster-${item.id}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 92,
                  height: 136,
                  child: AnimatedScale(
                    scale: _hovered ? 1.055 : 1.0,
                    duration: const Duration(milliseconds: 360),
                    curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                    child: NetworkImgLayer(
                      src: widget.coverUrl,
                      width: 92,
                      height: 136,
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ),
                      if (updateItem != null) ...<Widget>[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: isRuleUpdate
                                ? tokens.success
                                : tokens.accentEditorial,
                          ),
                          child: Text(
                            '新更第${updateItem.latestEpisode}集',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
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
                        color: tokens.quietSurface,
                        border: Border.all(color: tokens.hairlineBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tokens.success,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '规则 · ${record.pluginName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Spacer(),
                  Text(
                    progressLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 11.5,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 3.5,
                      child: LinearProgressIndicator(
                        value: record?.progressRatio ?? 0.0,
                        backgroundColor: tokens.quietSurface,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          updateItem != null
                              ? tokens.accentEditorial
                              : tokens.accentPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: <Widget>[
                      if (widget.onPlay != null) ...<Widget>[
                        LiquidDroplet(
                          onTap: widget.onPlay,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: updateItem != null
                                  ? tokens.accentEditorial
                                  : tokens.accentPrimary,
                            ),
                            child: Text(
                              updateItem != null ? '看新集' : '续播',
                              style: TextStyle(
                                color: updateItem != null
                                    ? Colors.white
                                    : onPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      LiquidDroplet(
                        onTap: widget.onOpenInfo,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: tokens.quietSurface,
                            border: Border.all(color: tokens.hairlineBorder),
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
      ),
    );
  }
}
