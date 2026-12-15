import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/custom_background_layer.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/search/search_controller.dart';
import 'package:kazumi/utils/constants.dart';
import 'package:kazumi/utils/search_parser.dart';

/// Porcelain & Ink x Crystal Liquid Glass Search Page matching upstream
/// [SearchPage]'s exact constructor and [SearchPageController] contract.
class CustomSearchPage extends StatefulWidget {
  const CustomSearchPage({
    super.key,
    required this.controller,
    this.initialQuery = '',
  });

  final SearchPageController controller;
  final String initialQuery;

  @override
  State<CustomSearchPage> createState() => _CustomSearchPageState();
}

class _CustomSearchPageState extends State<CustomSearchPage> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();

  late final HistoryController _historyController;

  String? _submittedQuery;
  double _scrollElevation = 0.0;

  SearchPageController get _controller => widget.controller;
  bool get _hasSearched => _submittedQuery != null;

  @override
  void initState() {
    super.initState();
    _historyController = inject<HistoryController>();
    if (_historyController.histories.isEmpty) {
      _historyController.init();
    }
    _scroll.addListener(_onScroll);
    _controller.loadSearchHistories();

    if (widget.initialQuery.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_submit(widget.initialQuery));
        }
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _inputFocus.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final nextElev = (_scroll.offset / 56.0).clamp(0.0, 1.0).toDouble();
    if ((nextElev - _scrollElevation).abs() > 0.02) {
      setState(() => _scrollElevation = nextElev);
    }
    if (_scroll.position.extentAfter <= 360) {
      final query = _submittedQuery;
      if (query != null) {
        unawaited(_controller.searchBangumi(query));
      }
    }
  }

  void _writeInput(String value) {
    _input.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<void> _submit(String value) async {
    final filters = SearchParser(value).toFilterState();
    final query = SearchParser.fromFilterState(filters);
    if (query.trim().isEmpty) return;

    _inputFocus.unfocus();
    _writeInput(query);
    setState(() => _submittedQuery = query);
    final request = _controller.searchBangumi(query, type: 'init');
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    await request;
  }

  void _clearSearch() {
    _writeInput('');
    setState(() => _submittedQuery = null);
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    _inputFocus.requestFocus();
  }

  Future<void> _openImageSearch() async {
    _inputFocus.unfocus();
    final result = await context.pushNamed('/search/image');
    if (!mounted || result is! String || result.isEmpty) return;
    await _submit(result);
  }

  Future<void> _openFilterPopover() async {
    _inputFocus.unfocus();
    final initial = SearchParser(_input.text).toFilterState();
    final result = await showLiquidPopover<_CustomSearchFilterResult>(
      context: context,
      alignment: Alignment.topRight,
      padding: const EdgeInsets.only(top: 84, right: 24, left: 24, bottom: 24),
      builder: (dialogContext) => _SearchFilterPopover(
        initialState: initial,
        initialNotShowWatched: _controller.notShowWatchedBangumis,
        initialNotShowAbandoned: _controller.notShowAbandonedBangumis,
        onClose: () => Navigator.of(dialogContext).maybePop(),
        onApply: (res) => Navigator.of(dialogContext).pop(res),
      ),
    );
    if (!mounted || result == null) return;
    await _controller.setNotShowWatchedBangumis(result.notShowWatched);
    await _controller.setNotShowAbandonedBangumis(result.notShowAbandoned);
    if (!mounted) return;
    final query = SearchParser.fromFilterState(result.filterState);
    if (query.trim().isNotEmpty) {
      await _submit(query);
    } else {
      _writeInput('');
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
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(
                child: _hasSearched
                    ? _buildResultsView(tokens)
                    : _buildDiscoveryView(tokens),
              ),
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: _buildFloatingSearchHeader(tokens),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingSearchHeader(LiquidGlassTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Row(
            children: <Widget>[
              LiquidDroplet(
                hoverScaleX: 1.04,
                hoverScaleY: 1.05,
                onTap: () => context.maybePop(),
                child: LiquidGlassSurface(
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
                  padding: const EdgeInsets.all(11),
                  elevationFactor: _scrollElevation,
                  tokens: tokens,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 19,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _input,
                  builder: (context, value, _) {
                    final parsed = SearchParser(value.text).toFilterState();
                    final hasFilters = parsed.hasAdvancedFilters ||
                        _controller.notShowWatchedBangumis ||
                        _controller.notShowAbandonedBangumis;

                    return LiquidGlassSurface(
                      borderRadius: const BorderRadius.all(Radius.circular(999)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      elevationFactor: _scrollElevation,
                      tokens: tokens,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: tokens.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _input,
                              focusNode: _inputFocus,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (q) => unawaited(_submit(q)),
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                hintText: '搜索番剧名称、标签或 Bangumi ID...',
                                hintStyle: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: 14,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          if (value.text.isNotEmpty || _hasSearched)
                            _HeaderIconAction(
                              icon: Icons.close_rounded,
                              tooltip: '清空搜索',
                              tokens: tokens,
                              onTap: _clearSearch,
                            ),
                          _HeaderIconAction(
                            icon: Icons.tune_rounded,
                            tooltip: '按条件筛选',
                            showDot: hasFilters,
                            tokens: tokens,
                            onTap: () => unawaited(_openFilterPopover()),
                          ),
                          _HeaderIconAction(
                            icon: Icons.image_search_rounded,
                            tooltip: '以图搜番',
                            tokens: tokens,
                            onTap: () => unawaited(_openImageSearch()),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoveryView(LiquidGlassTokens tokens) {
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(24, 96, 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Observer(
                builder: (context) {
                  final histories = _controller.searchHistories.toList();
                  if (histories.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Text(
                              '搜索历史',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            LiquidDroplet(
                              hoverScaleX: 1.03,
                              hoverScaleY: 1.04,
                              onTap: () =>
                                  unawaited(_controller.clearSearchHistory()),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '清空历史',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (int i = 0; i < histories.length; i++)
                              StaggeredReveal(
                                index: i,
                                child: LiquidDroplet(
                                  hoverScaleX: 1.024,
                                  hoverScaleY: 1.034,
                                  onTap: () =>
                                      unawaited(_submit(histories[i].keyword)),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      13,
                                      7,
                                      8,
                                      7,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: tokens.quietSurface,
                                      border: Border.all(
                                        color: tokens.hairlineBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Icon(
                                          Icons.history_rounded,
                                          size: 14,
                                          color: tokens.textMuted,
                                        ),
                                        const SizedBox(width: 6),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            histories[i].keyword,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: tokens.textPrimary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () => unawaited(
                                            _controller.deleteSearchHistory(
                                              histories[i],
                                            ),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(2),
                                            child: Icon(
                                              Icons.close_rounded,
                                              size: 14,
                                              color: tokens.textMuted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              Text(
                '按题材探索',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (int i = 0; i < defaultAnimeTags.length; i++)
                    StaggeredReveal(
                      index: i,
                      child: LiquidDroplet(
                        hoverScaleX: 1.028,
                        hoverScaleY: 1.038,
                        onTap: () => unawaited(
                          _submit(
                            SearchParser.fromFilterState(
                              SearchFilterState(
                                tags: <String>[defaultAnimeTags[i]],
                              ),
                            ),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: tokens.quietSurface,
                            border: Border.all(color: tokens.hairlineBorder),
                          ),
                          child: Text(
                            defaultAnimeTags[i],
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 26),
              EditorialCard(
                hoverLift: false,
                padding: const EdgeInsets.all(16),
                backgroundColor: tokens.quietSurface,
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: tokens.elevatedSurface,
                        border: Border.all(color: tokens.hairlineBorder),
                      ),
                      child: Icon(
                        Icons.auto_awesome_outlined,
                        size: 18,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '支持组合条件与以图搜番',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '可直接输入关键词，或使用 tag:科幻、score:8..10、id:条目编号，也可以点击右侧图标进行条件筛选或以图搜番。',
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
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
  }

  Widget _buildResultsView(LiquidGlassTokens tokens) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        CustomWatchRecordService.instance,
        AnimeUpdateService.instance,
      ]),
      builder: (context, _) {
        return Observer(
          builder: (context) {
            final watchedIds = _controller.notShowWatchedBangumis
                ? _controller.loadWatchedBangumiIds()
                : const <int>{};
            final abandonedIds = _controller.notShowAbandonedBangumis
                ? _controller.loadAbandonedBangumiIds()
                : const <int>{};
            final results = _controller.bangumiList
                .where(
                  (item) =>
                      !watchedIds.contains(item.id) &&
                      !abandonedIds.contains(item.id),
                )
                .toList();
            final isLoading = _controller.isLoading;
            final isTimeOut = _controller.isTimeOut;

            return CustomScrollView(
              controller: _scroll,
              slivers: <Widget>[
                const SliverToBoxAdapter(child: SizedBox(height: 92)),
                if (isLoading && results.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: DawnOrbitLoader(size: 42)),
                  )
                else if (isTimeOut && results.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: EditorialCard(
                        hoverLift: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 22,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.search_off_rounded,
                              size: 36,
                              color: tokens.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '未找到匹配番剧或请求超时',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            LiquidDroplet(
                              onTap: () {
                                final query = _submittedQuery;
                                if (query != null) {
                                  unawaited(_submit(query));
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
                                  '重新搜索',
                                  style: TextStyle(
                                    color: tokens.isDark
                                        ? const Color(0xFF111113)
                                        : Colors.white,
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
                  )
                else ...<Widget>[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 4, 28, 14),
                      child: Row(
                        children: <Widget>[
                          Text(
                            '搜索结果',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${results.length} 部',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final crossAxisCount =
                            (width / 188).floor().clamp(2, 7).toInt();
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 22,
                            crossAxisSpacing: 18,
                            childAspectRatio: 0.62,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = results[index];
                              final update = AnimeUpdateService.instance
                                  .getUpdateForBangumi(item.id);
                              final record = CustomWatchRecordService.instance
                                  .getLatestForBangumi(
                                item.id,
                                _historyController.histories,
                              );
                              return StaggeredReveal(
                                index: index,
                                child: _SearchGalleryPosterCard(
                                  item: item,
                                  coverUrl: _coverOf(item),
                                  title: _titleOf(item),
                                  updateItem: update,
                                  record: record,
                                  tokens: tokens,
                                  onTap: () => context.pushNamed(
                                    '/info/',
                                    arguments: item,
                                  ),
                                ),
                              );
                            },
                            childCount: results.length,
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: isLoading
                        ? const Padding(
                            padding: EdgeInsets.only(bottom: 32),
                            child: Center(child: DawnOrbitLoader(size: 30)),
                          )
                        : const SizedBox(height: 16),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _HeaderIconAction extends StatefulWidget {
  const _HeaderIconAction({
    required this.icon,
    required this.tooltip,
    required this.tokens,
    required this.onTap,
    this.showDot = false,
  });

  final IconData icon;
  final String tooltip;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;
  final bool showDot;

  @override
  State<_HeaderIconAction> createState() => _HeaderIconActionState();
}

class _HeaderIconActionState extends State<_HeaderIconAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    return Tooltip(
      message: widget.tooltip,
      child: LiquidDroplet(
        hoverScaleX: 1.05,
        hoverScaleY: 1.07,
        pressScale: 0.90,
        onHoverChanged: (hover) => setState(() => _hovered = hover),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hovered
                ? (tokens.isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.055))
                : Colors.transparent,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Icon(widget.icon, size: 18, color: tokens.textPrimary),
              if (widget.showDot)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.accentEditorial,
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

class _SearchGalleryPosterCard extends StatefulWidget {
  const _SearchGalleryPosterCard({
    required this.item,
    required this.coverUrl,
    required this.title,
    required this.updateItem,
    required this.record,
    required this.tokens,
    required this.onTap,
  });

  final BangumiItem item;
  final String coverUrl;
  final String title;
  final AnimeUpdateItem? updateItem;
  final AggregatedWatchRecord? record;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;

  @override
  State<_SearchGalleryPosterCard> createState() =>
      _SearchGalleryPosterCardState();
}

class _SearchGalleryPosterCardState extends State<_SearchGalleryPosterCard> {
  static const Cubic _curve = Cubic(0.22, 1.0, 0.36, 1.0);

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final rating = widget.item.ratingScore;
    final lifted = _hovered && !_pressed;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: _curve,
            transform: Matrix4.translationValues(0.0, lifted ? -5.0 : 0.0, 0.0),
            child: AnimatedScale(
              scale: _pressed ? 0.975 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: _curve,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: tokens.isDark
                                  ? (lifted ? 0.48 : 0.28)
                                  : (lifted ? 0.14 : 0.065),
                            ),
                            blurRadius: lifted ? 26 : 12,
                            offset: Offset(0, lifted ? 12 : 5),
                            spreadRadius: lifted ? -4 : -2,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            Hero(
                              tag: 'anime-poster-${widget.item.id}',
                              child: AnimatedScale(
                                scale: _hovered ? 1.055 : 1.0,
                                duration: const Duration(milliseconds: 380),
                                curve: _curve,
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    return NetworkImgLayer(
                                      src: widget.coverUrl,
                                      width: constraints.maxWidth,
                                      height: constraints.maxHeight,
                                      borderRadius: BorderRadius.circular(14),
                                    );
                                  },
                                ),
                              ),
                            ),
                            if (rating > 0)
                              Positioned(
                                top: 8,
                                left: 8,
                                child: LiquidGlassSurface(
                                  blur: 14,
                                  trackPointer: false,
                                  tintColor: Colors.black.withValues(alpha: 0.52),
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(999),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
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
                                    color: tokens.accentEditorial,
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
                  ),
                  const SizedBox(height: 9),
                  Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                    ),
                  ),
                  if (widget.record != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      '已看第 ${widget.record!.episodeNumber} 集 · ${widget.record!.pluginName}',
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
      ),
    );
  }
}

class _CustomSearchFilterResult {
  const _CustomSearchFilterResult({
    required this.filterState,
    required this.notShowWatched,
    required this.notShowAbandoned,
  });

  final SearchFilterState filterState;
  final bool notShowWatched;
  final bool notShowAbandoned;
}

class _SearchFilterPopover extends StatefulWidget {
  const _SearchFilterPopover({
    required this.initialState,
    required this.initialNotShowWatched,
    required this.initialNotShowAbandoned,
    required this.onClose,
    required this.onApply,
  });

  final SearchFilterState initialState;
  final bool initialNotShowWatched;
  final bool initialNotShowAbandoned;
  final VoidCallback onClose;
  final ValueChanged<_CustomSearchFilterResult> onApply;

  @override
  State<_SearchFilterPopover> createState() => _SearchFilterPopoverState();
}

class _SearchFilterPopoverState extends State<_SearchFilterPopover> {
  static const List<(String, String)> _sortOptions = <(String, String)>[
    ('heat', '按热度'),
    ('match', '按相关度'),
    ('score', '按评分'),
    ('rank', '按排名'),
  ];

  static const List<(String, double?)> _scorePresets = <(String, double?)>[
    ('不限', null),
    ('7.0+', 7.0),
    ('7.5+', 7.5),
    ('8.0+', 8.0),
    ('8.5+', 8.5),
  ];

  late String _sort;
  late List<String> _selectedTags;
  double? _minScore;
  late bool _notShowWatched;
  late bool _notShowAbandoned;

  @override
  void initState() {
    super.initState();
    _sort = widget.initialState.sort;
    _selectedTags = List<String>.from(widget.initialState.tags);
    _minScore = widget.initialState.scoreRange?.min;
    _notShowWatched = widget.initialNotShowWatched;
    _notShowAbandoned = widget.initialNotShowAbandoned;
  }

  void _reset() {
    setState(() {
      _sort = 'heat';
      _selectedTags.clear();
      _minScore = null;
      _notShowWatched = false;
      _notShowAbandoned = false;
    });
  }

  void _apply() {
    final nextState = widget.initialState.copyWith(
      sort: _sort,
      tags: _selectedTags,
      scoreRange: _minScore == null
          ? null
          : SearchDoubleRange(min: _minScore, max: 10.0),
    );
    widget.onApply(
      _CustomSearchFilterResult(
        filterState: nextState,
        notShowWatched: _notShowWatched,
        notShowAbandoned: _notShowAbandoned,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final activeFg = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
      child: LiquidGlassSurface(
        strong: true,
        blur: 24,
        borderRadius: const BorderRadius.all(Radius.circular(24)),
        padding: const EdgeInsets.all(20),
        tokens: tokens,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '按条件筛选',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  LiquidDroplet(
                    onTap: _reset,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '重置',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  LiquidDroplet(
                    onTap: widget.onClose,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '排序方式',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final option in _sortOptions)
                    LiquidDroplet(
                      onTap: () => setState(() => _sort = option.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: _sort == option.$1
                              ? tokens.accentPrimary
                              : tokens.quietSurface,
                          border: Border.all(
                            color: _sort == option.$1
                                ? tokens.accentPrimary
                                : tokens.hairlineBorder,
                          ),
                        ),
                        child: Text(
                          option.$2,
                          style: TextStyle(
                            color: _sort == option.$1
                                ? activeFg
                                : tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '最低评分',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final preset in _scorePresets)
                    LiquidDroplet(
                      onTap: () => setState(() => _minScore = preset.$2),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: _minScore == preset.$2
                              ? tokens.accentPrimary
                              : tokens.quietSurface,
                          border: Border.all(
                            color: _minScore == preset.$2
                                ? tokens.accentPrimary
                                : tokens.hairlineBorder,
                          ),
                        ),
                        child: Text(
                          preset.$1,
                          style: TextStyle(
                            color: _minScore == preset.$2
                                ? activeFg
                                : tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '题材标签',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: <Widget>[
                  for (final tag in defaultAnimeTags)
                    LiquidDroplet(
                      onTap: () {
                        setState(() {
                          if (_selectedTags.contains(tag)) {
                            _selectedTags.remove(tag);
                          } else {
                            _selectedTags.add(tag);
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: _selectedTags.contains(tag)
                              ? tokens.accentPrimary
                              : tokens.quietSurface,
                          border: Border.all(
                            color: _selectedTags.contains(tag)
                                ? tokens.accentPrimary
                                : tokens.hairlineBorder,
                          ),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            color: _selectedTags.contains(tag)
                                ? activeFg
                                : tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _buildFilterSwitch(
                label: '隐藏已看过番剧',
                value: _notShowWatched,
                tokens: tokens,
                onChanged: (val) => setState(() => _notShowWatched = val),
              ),
              const SizedBox(height: 8),
              _buildFilterSwitch(
                label: '隐藏已抛弃番剧',
                value: _notShowAbandoned,
                tokens: tokens,
                onChanged: (val) => setState(() => _notShowAbandoned = val),
              ),
              const SizedBox(height: 18),
              LiquidDroplet(
                onTap: _apply,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: tokens.accentPrimary,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '应用筛选',
                    style: TextStyle(
                      color: activeFg,
                      fontSize: 13.5,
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

  Widget _buildFilterSwitch({
    required String label,
    required bool value,
    required LiquidGlassTokens tokens,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: tokens.quietSurface,
        border: Border.all(color: tokens.hairlineBorder),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
