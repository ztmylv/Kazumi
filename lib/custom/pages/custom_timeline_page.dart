import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/timeline/timeline_controller.dart';
import 'package:kazumi/utils/anime_season.dart';

/// Porcelain & Ink editorial weekly anime airing schedule page.
class CustomTimelinePage extends StatefulWidget {
  const CustomTimelinePage({
    super.key,
    required this.onResumeHistory,
  });

  final Future<void> Function(History history) onResumeHistory;

  @override
  State<CustomTimelinePage> createState() => _CustomTimelinePageState();
}

class _CustomTimelinePageState extends State<CustomTimelinePage> {
  static const List<String> _weekdayLabels = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  late final TimelineController _timelineController;
  late final CollectController _collectController;
  late final HistoryController _historyController;
  late int _selectedDayIndex;

  @override
  void initState() {
    super.initState();
    _timelineController = inject<TimelineController>();
    _collectController = inject<CollectController>();
    _historyController = inject<HistoryController>();
    _selectedDayIndex = (DateTime.now().weekday - 1).clamp(0, 6).toInt();

    if (_collectController.collectibles.isEmpty) {
      _collectController.loadCollectibles();
    }
    if (_historyController.histories.isEmpty) {
      _historyController.init();
    }
    if (_timelineController.bangumiCalendar.isEmpty) {
      _timelineController.loadSeason(_timelineController.selectedDate);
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
    final todayIndex = (DateTime.now().weekday - 1).clamp(0, 6).toInt();
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        CustomWatchRecordService.instance,
        AnimeUpdateService.instance,
      ]),
      builder: (context, _) {
        return Observer(
          builder: (context) {
            final loading = _timelineController.isLoading;
            final failed = _timelineController.isTimeOut;
            final watchingIds = _timelineController.loadWatchingBangumiIds();
            final calendar = _timelineController.filterCalendar(watchingIds);
            final dayItems = _selectedDayIndex < calendar.length
                ? calendar[_selectedDayIndex]
                : const <BangumiItem>[];
            final selectedDate = _timelineController.selectedDate;
            final seasonLabel =
                '${selectedDate.year}年${getSeasonStringByMonth(selectedDate.month)}季新番';
            final onlyWatching = _timelineController.onlyShowWatchingBangumis;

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
                          children: <Widget>[
                            Text(
                              seasonLabel,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.35,
                              ),
                            ),
                            const Spacer(),
                            LiquidDroplet(
                              onTap: () => _timelineController
                                  .setOnlyShowWatchingBangumis(!onlyWatching),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: onlyWatching
                                      ? tokens.accentPrimary
                                      : tokens.quietSurface,
                                  border: onlyWatching
                                      ? null
                                      : Border.all(
                                          color: tokens.hairlineBorder,
                                        ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      onlyWatching
                                          ? Icons.favorite_rounded
                                          : Icons.filter_list_rounded,
                                      size: 14,
                                      color: onlyWatching
                                          ? tokens.accentEditorial
                                          : tokens.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '仅看在追',
                                      style: TextStyle(
                                        color: onlyWatching
                                            ? onPrimary
                                            : tokens.textSecondary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            LiquidDroplet(
                              enabled: !loading,
                              onTap: () =>
                                  _timelineController.loadSeason(selectedDate),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: tokens.quietSurface,
                                  border: Border.all(
                                    color: tokens.hairlineBorder,
                                  ),
                                ),
                                child: Icon(
                                  Icons.refresh_rounded,
                                  size: 17,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (int i = 0; i < _weekdayLabels.length; i++)
                              _buildWeekdayPill(
                                index: i,
                                todayIndex: todayIndex,
                                count: i < calendar.length
                                    ? calendar[i].length
                                    : 0,
                                tokens: tokens,
                                onPrimary: onPrimary,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (loading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: DawnOrbitLoader(size: 42)),
                  )
                else if (failed && dayItems.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: EditorialCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 22,
                        ),
                        hoverLift: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              '放送表加载失败',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            LiquidDroplet(
                              onTap: () =>
                                  _timelineController.loadSeason(selectedDate),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: tokens.accentPrimary,
                                ),
                                child: Text(
                                  '重新加载',
                                  style: TextStyle(
                                    color: onPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (dayItems.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        onlyWatching
                            ? '${_weekdayLabels[_selectedDayIndex]}暂无在追番剧'
                            : '${_weekdayLabels[_selectedDayIndex]}暂无新番放送',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 14,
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
                            (width / 350).floor().clamp(1, 4).toInt();
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            mainAxisExtent: 146,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = dayItems[index];
                              final isWatching = watchingIds.contains(item.id);
                              final record = CustomWatchRecordService.instance
                                  .getLatestForBangumi(
                                item.id,
                                _historyController.histories,
                              );
                              final update = AnimeUpdateService.instance
                                  .getUpdateForBangumi(item.id);
                              return StaggeredReveal(
                                index: index,
                                child: _TimelineEditorialCard(
                                  item: item,
                                  coverUrl: _coverOf(item),
                                  title: _titleOf(item),
                                  isWatching: isWatching,
                                  record: record,
                                  updateItem: update,
                                  tokens: tokens,
                                  onOpenInfo: () => context.pushNamed(
                                    '/info/',
                                    arguments: item,
                                  ),
                                  onPlay: record == null
                                      ? null
                                      : () =>
                                          widget.onResumeHistory(record.history),
                                ),
                              );
                            },
                            childCount: dayItems.length,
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

  Widget _buildWeekdayPill({
    required int index,
    required int todayIndex,
    required int count,
    required LiquidGlassTokens tokens,
    required Color onPrimary,
  }) {
    final selected = _selectedDayIndex == index;
    final isToday = index == todayIndex;

    return LiquidDroplet(
      hoverScaleX: 1.03,
      hoverScaleY: 1.045,
      pressScale: 0.94,
      onTap: () => setState(() => _selectedDayIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected ? tokens.accentPrimary : tokens.quietSurface,
          border: selected ? null : Border.all(color: tokens.hairlineBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (isToday) ...<Widget>[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.accentEditorial,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              isToday ? '${_weekdayLabels[index]} · 今日' : _weekdayLabels[index],
              style: TextStyle(
                color: selected ? onPrimary : tokens.textPrimary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (count > 0) ...<Widget>[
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
          ],
        ),
      ),
    );
  }
}

class _TimelineEditorialCard extends StatefulWidget {
  const _TimelineEditorialCard({
    required this.item,
    required this.coverUrl,
    required this.title,
    required this.isWatching,
    required this.record,
    required this.updateItem,
    required this.tokens,
    required this.onOpenInfo,
    this.onPlay,
  });

  final BangumiItem item;
  final String coverUrl;
  final String title;
  final bool isWatching;
  final AggregatedWatchRecord? record;
  final AnimeUpdateItem? updateItem;
  final LiquidGlassTokens tokens;
  final VoidCallback onOpenInfo;
  final VoidCallback? onPlay;

  @override
  State<_TimelineEditorialCard> createState() => _TimelineEditorialCardState();
}

class _TimelineEditorialCardState extends State<_TimelineEditorialCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final item = widget.item;
    final record = widget.record;
    final updateItem = widget.updateItem;
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: EditorialCard(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        padding: const EdgeInsets.all(12),
        onTap: widget.onOpenInfo,
        child: Row(
          children: <Widget>[
            Hero(
              tag: 'anime-poster-${item.id}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 86,
                  height: 122,
                  child: AnimatedScale(
                    scale: _hovered ? 1.055 : 1.0,
                    duration: const Duration(milliseconds: 360),
                    curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                    child: NetworkImgLayer(
                      src: widget.coverUrl,
                      width: 86,
                      height: 122,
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
                    children: <Widget>[
                      if (widget.isWatching) ...<Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: tokens.success.withValues(alpha: 0.12),
                            border: Border.all(
                              color: tokens.success.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Text(
                            '在追',
                            style: TextStyle(
                              color: tokens.success,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (updateItem != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: tokens.accentEditorial,
                          ),
                          child: Text(
                            '新更第${updateItem.latestEpisode}集',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      const Spacer(),
                      if (item.ratingScore > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: tokens.ratingAmber,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              item.ratingScore.toStringAsFixed(1),
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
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
                  const Spacer(),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          record != null
                              ? '已看第 ${record.episodeNumber} 集 · ${formatDuration(record.position)}'
                              : (item.airDate.isNotEmpty
                                  ? '首播 ${item.airDate}'
                                  : '点击查看详情'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      if (widget.onPlay != null)
                        LiquidDroplet(
                          onTap: widget.onPlay,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: tokens.accentPrimary,
                            ),
                            child: Text(
                              '续播',
                              style: TextStyle(
                                color: onPrimary,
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
