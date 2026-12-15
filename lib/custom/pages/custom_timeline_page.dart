import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/timeline/timeline_controller.dart';
import 'package:kazumi/utils/anime_season.dart';

/// Liquid Glass weekly anime airing schedule page.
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

            return CustomScrollView(
              slivers: <Widget>[
                const SliverToBoxAdapter(child: SizedBox(height: 88)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 19,
                              color: tokens.accentPrimary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              seasonLabel,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            LiquidSpringPress(
                              pressedScale: 0.94,
                              onTap: () => _timelineController
                                  .setOnlyShowWatchingBangumis(
                                !_timelineController.onlyShowWatchingBangumis,
                              ),
                              child: LiquidGlassSurface(
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(999),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 7,
                                ),
                                blur: 16,
                                tintColor:
                                    _timelineController.onlyShowWatchingBangumis
                                        ? tokens.accentPrimary.withValues(
                                            alpha: tokens.isDark ? 0.28 : 0.20,
                                          )
                                        : null,
                                tokens: tokens,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      _timelineController
                                              .onlyShowWatchingBangumis
                                          ? Icons.favorite_rounded
                                          : Icons.filter_list_rounded,
                                      size: 15,
                                      color: _timelineController
                                              .onlyShowWatchingBangumis
                                          ? tokens.accentPrimary
                                          : tokens.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '仅看在追',
                                      style: TextStyle(
                                        color: _timelineController
                                                .onlyShowWatchingBangumis
                                            ? (tokens.isDark
                                                ? Colors.white
                                                : tokens.accentPrimary)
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
                            LiquidSpringPress(
                              pressedScale: 0.92,
                              onTap: loading
                                  ? null
                                  : () => _timelineController
                                      .loadSeason(selectedDate),
                              child: LiquidGlassSurface(
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(999),
                                ),
                                padding: const EdgeInsets.all(8),
                                blur: 16,
                                tokens: tokens,
                                child: Icon(
                                  Icons.refresh_rounded,
                                  size: 17,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildWeekdaySelector(
                          calendar: calendar,
                          todayIndex: todayIndex,
                          tokens: tokens,
                        ),
                      ],
                    ),
                  ),
                ),
                if (loading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: DawnOrbitLoader(size: 44)),
                  )
                else if (failed)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: LiquidGlassSurface(
                        strong: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 22,
                        ),
                        tokens: tokens,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.cloud_off_rounded,
                              size: 36,
                              color: tokens.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '放送时间表加载失败',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            LiquidSpringPress(
                              onTap: () =>
                                  _timelineController.loadSeason(selectedDate),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: tokens.accentPrimary
                                      .withValues(alpha: 0.22),
                                ),
                                child: Text(
                                  '重试',
                                  style: TextStyle(
                                    color: tokens.isDark
                                        ? Colors.white
                                        : tokens.accentPrimary,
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
                      child: LiquidGlassSurface(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26,
                          vertical: 20,
                        ),
                        tokens: tokens,
                        child: Text(
                          _timelineController.onlyShowWatchingBangumis
                              ? '${_weekdayLabels[_selectedDayIndex]}暂无正在追更的新番'
                              : '${_weekdayLabels[_selectedDayIndex]}暂无放送番剧',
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
                            (width / 340).floor().clamp(1, 4).toInt();
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            mainAxisExtent: 136,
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
                              return _TimelineAnimeCard(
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

  Widget _buildWeekdaySelector({
    required List<List<BangumiItem>> calendar,
    required int todayIndex,
    required LiquidGlassTokens tokens,
  }) {
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      padding: const EdgeInsets.all(5),
      blur: 18,
      tokens: tokens,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < _weekdayLabels.length; i++)
            Expanded(
              child: LiquidSpringPress(
                pressedScale: 0.96,
                onTap: () => setState(() => _selectedDayIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    color: _selectedDayIndex == i
                        ? tokens.accentPrimary.withValues(
                            alpha: tokens.isDark ? 0.26 : 0.18,
                          )
                        : Colors.transparent,
                    border: Border.all(
                      color: _selectedDayIndex == i
                          ? tokens.accentPrimary.withValues(alpha: 0.45)
                          : Colors.transparent,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            _weekdayLabels[i],
                            style: TextStyle(
                              color: _selectedDayIndex == i
                                  ? (tokens.isDark
                                      ? Colors.white
                                      : tokens.accentPrimary)
                                  : tokens.textSecondary,
                              fontSize: 13,
                              fontWeight: _selectedDayIndex == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          if (i == todayIndex) ...<Widget>[
                            const SizedBox(width: 4),
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tokens.accentPrimary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        i < calendar.length ? '${calendar[i].length} 部' : '-',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11,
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

class _TimelineAnimeCard extends StatelessWidget {
  const _TimelineAnimeCard({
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
  Widget build(BuildContext context) {
    return LiquidSpringPress(
      pressedScale: 0.98,
      onTap: onOpenInfo,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        padding: const EdgeInsets.all(10),
        blur: 18,
        tintColor: isWatching
            ? tokens.accentPrimary.withValues(
                alpha: tokens.isDark ? 0.14 : 0.10,
              )
            : null,
        tokens: tokens,
        child: Row(
          children: <Widget>[
            NetworkImgLayer(
              src: coverUrl,
              width: 80,
              height: 114,
              borderRadius: BorderRadius.circular(12),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      if (isWatching)
                        _MiniBadge(
                          label: '在追',
                          color: tokens.accentPrimary,
                        ),
                      if (updateItem != null)
                        _MiniBadge(
                          label: '新更第${updateItem!.latestEpisode}集',
                          color: tokens.danger,
                          solid: true,
                        ),
                      if (item.ratingScore > 0)
                        _MiniBadge(
                          label: '★ ${item.ratingScore.toStringAsFixed(1)}',
                          color: tokens.warning,
                        ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          record != null
                              ? '已看第 ${record!.episodeNumber} 集 · ${formatDuration(record!.position)}'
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
                      if (onPlay != null) ...<Widget>[
                        const SizedBox(width: 6),
                        LiquidSpringPress(
                          pressedScale: 0.90,
                          onTap: onPlay,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color:
                                  tokens.accentPrimary.withValues(alpha: 0.22),
                              border: Border.all(
                                color: tokens.accentPrimary
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              '续播',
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
                      ],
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

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.color,
    this.solid = false,
  });

  final String label;
  final Color color;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: solid ? color : color.withValues(alpha: 0.16),
        border: solid
            ? null
            : Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: solid ? Colors.white : color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
