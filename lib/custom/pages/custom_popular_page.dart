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
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/popular/popular_controller.dart';
import 'package:kazumi/utils/constants.dart';

/// Porcelain & Ink editorial gallery Discover / Popular page:
/// - Clean Continue Watching editorial strip (sharp covers + floating glass play droplet)
/// - Crisp Obsidian Ink / Alabaster tag filter pills
/// - Razor-sharp poster gallery grid (ZERO glass haze on posters!) with hover zoom & Hero flight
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
        duration: const Duration(milliseconds: 280),
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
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
        const SliverToBoxAdapter(child: SizedBox(height: 92)),
        SliverToBoxAdapter(
          child: _buildContinueWatchingSection(tokens),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 22, 28, 16),
            child: _buildTagBar(tokens),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(28, 2, 28, 40),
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
                    child: Center(child: DawnOrbitLoader(size: 42)),
                  ),
                );
              }

              return SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final crossAxisCount =
                      (width / 196).floor().clamp(2, 7).toInt();
                  return SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 22,
                      crossAxisSpacing: 18,
                      childAspectRatio: 0.62,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = items[index];
                        return ListenableBuilder(
                          listenable: AnimeUpdateService.instance,
                          builder: (context, _) {
                            final update = AnimeUpdateService.instance
                                .getUpdateForBangumi(item.id);
                            return StaggeredReveal(
                              index: index,
                              child: _EditorialPosterCard(
                                item: item,
                                coverUrl: _coverOf(item),
                                title: _titleOf(item),
                                updateItem: update,
                                tokens: tokens,
                                onTap: () => context.pushNamed(
                                  '/info/',
                                  arguments: item,
                                ),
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
                padding: EdgeInsets.only(bottom: 36),
                child: Center(child: DawnOrbitLoader(size: 30)),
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
                  padding: const EdgeInsets.fromLTRB(28, 2, 28, 14),
                  child: Row(
                    children: <Widget>[
                      Text(
                        '继续观看',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.35,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '跨规则聚合进度',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const Spacer(),
                      LiquidDroplet(
                        onTap: () => context.pushNamed('/settings/history/'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                '全部历史',
                                style: TextStyle(
                                  color: tokens.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: tokens.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 196,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    itemCount: records.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 16),
                    itemBuilder: (context, index) {
                      final record = records[index];
                      final update = AnimeUpdateService.instance
                          .getUpdateForBangumi(record.bangumiItem.id);
                      return StaggeredReveal(
                        index: index,
                        child: _ContinueWatchingEditorialCard(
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
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return Observer(
      builder: (context) {
        final currentTag = _popularController.currentTag;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  currentTag.isEmpty ? '热门推荐' : '分类 · $currentTag',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.35,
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
                  return LiquidDroplet(
                    hoverScaleX: 1.03,
                    hoverScaleY: 1.04,
                    pressScale: 0.94,
                    onTap: () => _selectTag(tag),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.quietSurface,
                        border: selected
                            ? null
                            : Border.all(color: tokens.hairlineBorder),
                      ),
                      child: Center(
                        child: Text(
                          tag.isEmpty ? '全部热门' : tag,
                          style: TextStyle(
                            color: selected ? onPrimary : tokens.textSecondary,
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
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Center(
        child: EditorialCard(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          hoverLift: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.cloud_off_rounded,
                size: 34,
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
              LiquidDroplet(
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
                    borderRadius: BorderRadius.circular(999),
                    color: tokens.accentPrimary,
                  ),
                  child: Text(
                    '重试',
                    style: TextStyle(
                      color: onPrimary,
                      fontSize: 13,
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

/// Editorial Continue Watching card: sharp 16:9 artwork + floating crystal play
/// droplet + rule pill + crisp thin progress bar underneath.
class _ContinueWatchingEditorialCard extends StatefulWidget {
  const _ContinueWatchingEditorialCard({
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
  State<_ContinueWatchingEditorialCard> createState() =>
      _ContinueWatchingEditorialCardState();
}

class _ContinueWatchingEditorialCardState
    extends State<_ContinueWatchingEditorialCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final record = widget.record;
    final updateItem = widget.updateItem;
    final progressText = record.duration != null
        ? '第 ${record.episodeNumber} 集 · ${formatDuration(record.position)} / ${formatDuration(record.duration!)}'
        : '第 ${record.episodeNumber} 集 · ${formatDuration(record.position)}';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        width: 268,
        child: EditorialCard(
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          padding: EdgeInsets.zero,
          onTap: widget.onOpenInfo,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Razor-sharp 16:9 artwork with hover zoom & floating crystal play droplet.
              SizedBox(
                height: 122,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      AnimatedScale(
                        scale: _hovered ? 1.055 : 1.0,
                        duration: const Duration(milliseconds: 380),
                        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                        child: NetworkImgLayer(
                          src: widget.coverUrl,
                          width: 268,
                          height: 122,
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      // Subtle bottom scrim solely for rule pill legibility.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.45),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Top-left rule pill.
                      Positioned(
                        left: 8,
                        top: 8,
                        child: LiquidGlassSurface(
                          blur: 14,
                          borderRadius:
                              const BorderRadius.all(Radius.circular(999)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          tintColor: Colors.black.withValues(alpha: 0.46),
                          child: Text(
                            record.pluginName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      // Optional update badge.
                      if (updateItem != null)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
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
                        ),
                      // Floating Crystal Liquid Glass play droplet button.
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: LiquidDroplet(
                          onTap: widget.onPlay,
                          child: Tooltip(
                            message: '一键续播',
                            child: LiquidGlassSurface(
                              strong: true,
                              blur: 16,
                              borderRadius:
                                  const BorderRadius.all(Radius.circular(999)),
                              width: 36,
                              height: 36,
                              tintColor: Colors.white.withValues(alpha: 0.86),
                              child: const Center(
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  size: 20,
                                  color: Color(0xFF111113),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Thin progress bar flush under artwork.
              ClipRRect(
                child: SizedBox(
                  height: 2.5,
                  child: LinearProgressIndicator(
                    value: record.progressRatio ?? 0.0,
                    backgroundColor: tokens.quietSurface,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      updateItem != null
                          ? tokens.accentEditorial
                          : tokens.accentPrimary,
                    ),
                  ),
                ),
              ),
              // Crisp editorial metadata footer.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        progressText,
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
                    ],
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

/// Razor-sharp Editorial Gallery Poster Card — ZERO LiquidGlassSurface wrap!
/// Hover zooms poster 1.0 -> 1.055 inside ClipRRect, lifts -5px with blooming
/// gallery shadow, and connects via Hero('anime-poster-${item.id}') to Detail.
class _EditorialPosterCard extends StatefulWidget {
  const _EditorialPosterCard({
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
  State<_EditorialPosterCard> createState() => _EditorialPosterCardState();
}

class _EditorialPosterCardState extends State<_EditorialPosterCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final item = widget.item;
    final updateItem = widget.updateItem;
    final scale = _pressed ? 0.975 : 1.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: const Cubic(0.22, 1.0, 0.36, 1.0),
            transform: Matrix4.translationValues(0, _hovered ? -5.0 : 0.0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: tokens.isDark
                                ? (_hovered ? 0.52 : 0.30)
                                : (_hovered ? 0.16 : 0.07),
                          ),
                          blurRadius: _hovered ? 24 : 12,
                          offset: Offset(0, _hovered ? 12 : 5),
                          spreadRadius: _hovered ? -4 : -3,
                        ),
                      ],
                    ),
                    child: Hero(
                      tag: 'anime-poster-${item.id}',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            AnimatedScale(
                              scale: _hovered ? 1.055 : 1.0,
                              duration: const Duration(milliseconds: 380),
                              curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                              child: LayoutBuilder(
                                builder: (context, constraints) =>
                                    NetworkImgLayer(
                                  src: widget.coverUrl,
                                  width: constraints.maxWidth,
                                  height: constraints.maxHeight,
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                            ),
                            // Tiny floating crystal glass score badge in top-left.
                            if (item.ratingScore > 0)
                              Positioned(
                                left: 8,
                                top: 8,
                                child: LiquidGlassSurface(
                                  blur: 14,
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(999),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  tintColor:
                                      Colors.black.withValues(alpha: 0.44),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.star_rounded,
                                        size: 12,
                                        color: tokens.ratingAmber,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        item.ratingScore.toStringAsFixed(1),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            // Crisp Vermilion update pill in top-right.
                            if (updateItem != null)
                              Positioned(
                                right: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: tokens.accentEditorial,
                                  ),
                                  child: Text(
                                    '第${updateItem.latestEpisode}集',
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
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.32,
                    letterSpacing: -0.15,
                  ),
                ),
                if (item.airDate.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    item.airDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
