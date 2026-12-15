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
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/popular/popular_controller.dart';
import 'package:kazumi/utils/constants.dart';

/// Liquid Glass Discover / Popular desktop page featuring:
/// - Top Continue Watching strip (cross-rule aggregated watch records)
/// - Tag filter pill bar
/// - Responsive desktop poster grid with scroll pagination
class CustomPopularPage extends StatefulWidget {
  const CustomPopularPage({
    super.key,
    required this.onResumeHistory,
  });

  final Future<void> Function(History history) onResumeHistory;

  @override
  State<CustomPopularPage> createState() => _CustomPopularPageState();
}

class _CustomPopularPageState extends State<CustomPopularPage> {
  late final PopularController _popularController;
  late final HistoryController _historyController;
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _popularController = inject<PopularController>();
    _historyController = inject<HistoryController>();
    _scrollController = ScrollController(
      initialScrollOffset: _popularController.scrollOffset,
    );
    _scrollController.addListener(_onScroll);
    if (_historyController.histories.isEmpty) {
      _historyController.init();
    }
    if (_popularController.trendList.isEmpty) {
      _popularController.queryBangumiByTrend();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    _popularController.scrollOffset = _scrollController.offset;
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 280 &&
        !_popularController.isLoadingMore) {
      if (_popularController.currentTag.isNotEmpty) {
        _popularController.queryBangumiByTag();
      } else {
        _popularController.queryBangumiByTrend();
      }
    }
  }

  void _selectTag(String tag) {
    if (_popularController.currentTag == tag) return;
    _popularController.setCurrentTag(tag);
    if (tag.isEmpty) {
      if (_popularController.trendList.isEmpty) {
        _popularController.queryBangumiByTrend(type: 'init');
      }
    } else {
      _popularController.queryBangumiByTag(type: 'init');
    }
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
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

    return CustomScrollView(
      controller: _scrollController,
      slivers: <Widget>[
        const SliverToBoxAdapter(child: SizedBox(height: 88)),
        SliverToBoxAdapter(
          child: _buildContinueWatchingSection(tokens),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
            child: _buildTagBar(tokens),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 36),
          sliver: Observer(
            builder: (context) {
              final items = _popularController.currentTag.isEmpty
                  ? _popularController.trendList
                  : _popularController.bangumiList;
              final isLoading = _popularController.isLoadingMore;
              final isTimeOut = _popularController.isTimeOut;

              if (isTimeOut && items.isEmpty) {
                return SliverToBoxAdapter(
                  child: _buildErrorState(tokens),
                );
              }

              if (items.isEmpty && isLoading) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 96),
                    child: Center(child: DawnOrbitLoader(size: 44)),
                  ),
                );
              }

              return SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final crossAxisCount =
                      (width / 192).floor().clamp(2, 7).toInt();
                  return SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 0.66,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = items[index];
                        return ListenableBuilder(
                          listenable: AnimeUpdateService.instance,
                          builder: (context, _) {
                            final update = AnimeUpdateService.instance
                                .getUpdateForBangumi(item.id);
                            return _PosterGlassCard(
                              item: item,
                              coverUrl: _coverOf(item),
                              title: _titleOf(item),
                              updateItem: update,
                              tokens: tokens,
                              onTap: () => context.pushNamed(
                                '/info/',
                                arguments: item,
                              ),
                            );
                          },
                        );
                      },
                      childCount: items.length,
                    ),
                  );
                },
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: Observer(
            builder: (_) {
              if (!_popularController.isLoadingMore) {
                return const SizedBox(height: 16);
              }
              return const Padding(
                padding: EdgeInsets.only(bottom: 32),
                child: Center(child: DawnOrbitLoader(size: 32)),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildContinueWatchingSection(LiquidGlassTokens tokens) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        CustomWatchRecordService.instance,
        AnimeUpdateService.instance,
      ]),
      builder: (context, _) {
        return Observer(
          builder: (context) {
            final records = CustomWatchRecordService.instance
                .getContinueWatching(_historyController.histories, limit: 12);
            if (records.isEmpty) {
              return const SizedBox.shrink();
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.play_circle_filled_rounded,
                        size: 20,
                        color: tokens.accentPrimary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '继续观看',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '跨规则聚合进度',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      const Spacer(),
                      LiquidSpringPress(
                        onTap: () => context.pushNamed('/settings/history/'),
                        child: Text(
                          '全部历史 ›',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 124,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: records.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final record = records[index];
                      final update = AnimeUpdateService.instance
                          .getUpdateForBangumi(record.bangumiItem.id);
                      return _ContinueWatchingCard(
                        record: record,
                        updateItem: update,
                        coverUrl: _coverOf(record.bangumiItem),
                        title: _titleOf(record.bangumiItem),
                        tokens: tokens,
                        onPlay: () => widget.onResumeHistory(record.history),
                        onOpenInfo: () => context.pushNamed(
                          '/info/',
                          arguments: record.bangumiItem,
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

  Widget _buildTagBar(LiquidGlassTokens tokens) {
    final allTags = <String>['', ...defaultAnimeTags];
    return Observer(
      builder: (context) {
        final currentTag = _popularController.currentTag;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 20,
                  color: tokens.accentSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  currentTag.isEmpty ? '热门推荐' : '分类 · $currentTag',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: allTags.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final tag = allTags[index];
                  final selected = currentTag == tag;
                  return LiquidSpringPress(
                    pressedScale: 0.94,
                    onTap: () => _selectTag(tag),
                    child: LiquidGlassSurface(
                      borderRadius: const BorderRadius.all(Radius.circular(999)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      blur: 16,
                      tintColor: selected
                          ? tokens.accentPrimary.withValues(
                              alpha: tokens.isDark ? 0.28 : 0.20,
                            )
                          : null,
                      tokens: tokens,
                      child: Center(
                        child: Text(
                          tag.isEmpty ? '全部热门' : tag,
                          style: TextStyle(
                            color: selected
                                ? (tokens.isDark
                                    ? Colors.white
                                    : tokens.accentPrimary)
                                : tokens.textSecondary,
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                          ),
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
    );
  }

  Widget _buildErrorState(LiquidGlassTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Center(
        child: LiquidGlassSurface(
          strong: true,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          tokens: tokens,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.cloud_off_rounded,
                size: 38,
                color: tokens.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                '加载番剧列表超时',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              LiquidSpringPress(
                onTap: () {
                  if (_popularController.currentTag.isEmpty) {
                    _popularController.queryBangumiByTrend(type: 'init');
                  } else {
                    _popularController.queryBangumiByTag(type: 'init');
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: tokens.accentPrimary.withValues(alpha: 0.22),
                    border: Border.all(
                      color: tokens.accentPrimary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    '重新加载',
                    style: TextStyle(
                      color: tokens.isDark ? Colors.white : tokens.accentPrimary,
                      fontWeight: FontWeight.w600,
                    ),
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

class _ContinueWatchingCard extends StatelessWidget {
  const _ContinueWatchingCard({
    required this.record,
    required this.updateItem,
    required this.coverUrl,
    required this.title,
    required this.tokens,
    required this.onPlay,
    required this.onOpenInfo,
  });

  final AggregatedWatchRecord record;
  final AnimeUpdateItem? updateItem;
  final String coverUrl;
  final String title;
  final LiquidGlassTokens tokens;
  final VoidCallback onPlay;
  final VoidCallback onOpenInfo;

  @override
  Widget build(BuildContext context) {
    final posText = formatDuration(record.position);
    final durText =
        record.duration != null ? ' / ${formatDuration(record.duration!)}' : '';
    final ratio = record.progressRatio ?? 0.0;

    return SizedBox(
      width: 312,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        padding: const EdgeInsets.all(10),
        tokens: tokens,
        onTap: onOpenInfo,
        child: Row(
          children: <Widget>[
            NetworkImgLayer(
              src: coverUrl,
              width: 72,
              height: 102,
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (updateItem != null) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: tokens.danger,
                          ),
                          child: Text(
                            '新更第${updateItem!.latestEpisode}集',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: tokens.accentSecondary.withValues(alpha: 0.16),
                      border: Border.all(
                        color: tokens.accentSecondary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '规则 · ${record.pluginName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.accentSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '第 ${record.episodeNumber} 集 · $posText$durText',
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
                      ),
                      const SizedBox(width: 6),
                      LiquidSpringPress(
                        pressedScale: 0.90,
                        onTap: onPlay,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: <Color>[
                                tokens.accentPrimary,
                                tokens.accentSecondary,
                              ],
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 19,
                            color: Color(0xFF061019),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 4,
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0).toDouble(),
                        backgroundColor: tokens.isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFF0F172A).withValues(alpha: 0.10),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          tokens.accentPrimary,
                        ),
                      ),
                    ),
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

class _PosterGlassCard extends StatefulWidget {
  const _PosterGlassCard({
    required this.item,
    required this.coverUrl,
    required this.title,
    required this.updateItem,
    required this.tokens,
    required this.onTap,
  });

  final BangumiItem item;
  final String coverUrl;
  final String title;
  final AnimeUpdateItem? updateItem;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;

  @override
  State<_PosterGlassCard> createState() => _PosterGlassCardState();
}

class _PosterGlassCardState extends State<_PosterGlassCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final rating = widget.item.ratingScore;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LiquidSpringPress(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.025 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: LiquidGlassSurface(
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            padding: const EdgeInsets.all(6),
            blur: 18,
            tokens: tokens,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        LayoutBuilder(
                          builder: (context, constraints) {
                            return NetworkImgLayer(
                              src: widget.coverUrl,
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              borderRadius: BorderRadius.circular(13),
                            );
                          },
                        ),
                        if (rating > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: Colors.black.withValues(alpha: 0.62),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 12,
                                    color: Color(0xFFFBBF24),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    rating.toStringAsFixed(1),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (widget.updateItem != null)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: tokens.danger,
                              ),
                              child: Text(
                                '新更第${widget.updateItem!.latestEpisode}集',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                  child: Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
