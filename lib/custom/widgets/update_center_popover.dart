import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';

/// Floating Liquid Glass popover listing detected updates for watching anime.
class UpdateCenterPopover extends StatelessWidget {
  const UpdateCenterPopover({
    super.key,
    required this.onPlayUpdate,
    required this.onRefresh,
    this.onClose,
  });

  final Future<void> Function(AnimeUpdateItem item) onPlayUpdate;
  final VoidCallback onRefresh;
  final VoidCallback? onClose;

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(AnimeUpdateItem item) onPlayUpdate,
    required VoidCallback onRefresh,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '番剧更新中心',
      barrierColor: Colors.black.withValues(alpha: 0.36),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogContext, _, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              type: MaterialType.transparency,
              child: UpdateCenterPopover(
                onPlayUpdate: onPlayUpdate,
                onRefresh: onRefresh,
                onClose: () => Navigator.of(dialogContext).maybePop(),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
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

  static String _formatCheckedAt(DateTime? time) {
    if (time == null) return '尚未检测';
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '上次检测 $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AnimeUpdateService.instance,
      builder: (context, _) {
        final service = AnimeUpdateService.instance;
        final updates = service.updates;
        final tokens = LiquidGlassTokens.current();

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: LiquidGlassSurface(
            strong: true,
            blur: 28,
            borderRadius: const BorderRadius.all(Radius.circular(28)),
            padding: const EdgeInsets.all(22),
            tokens: tokens,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeader(service, tokens),
                const SizedBox(height: 16),
                Flexible(
                  child: updates.isEmpty
                      ? _buildEmptyState(service, tokens)
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: updates.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (itemContext, index) {
                            final item = updates[index];
                            return _UpdateEntryCard(
                              item: item,
                              tokens: tokens,
                              coverUrl: _coverOf(item.bangumiItem),
                              title: _titleOf(item.bangumiItem),
                              onPrimaryAction: () {
                                service.markRead(item.bangumiItem.id);
                                onClose?.call();
                                if (item.sourceKind ==
                                    AnimeUpdateSourceKind.ruleSource) {
                                  onPlayUpdate(item);
                                } else {
                                  context.pushNamed(
                                    '/info/',
                                    arguments: item.bangumiItem,
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(AnimeUpdateService service, LiquidGlassTokens tokens) {
    return Row(
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              colors: <Color>[
                tokens.accentPrimary.withValues(alpha: 0.28),
                tokens.accentSecondary.withValues(alpha: 0.22),
              ],
            ),
            border: Border.all(
              color: tokens.accentPrimary.withValues(alpha: 0.45),
            ),
          ),
          child: Icon(
            Icons.notifications_active_rounded,
            size: 20,
            color: tokens.accentPrimary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '番剧更新中心',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${_formatCheckedAt(service.lastCheckedAt)} · 未读 ${service.unreadCount} 条',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (service.unreadCount > 0) ...<Widget>[
          LiquidSpringPress(
            onTap: service.markAllRead,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: tokens.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFF0F172A).withValues(alpha: 0.05),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Text(
                '全部已读',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        LiquidSpringPress(
          enabled: !service.isChecking,
          onTap: service.isChecking ? null : onRefresh,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: tokens.accentPrimary.withValues(alpha: 0.18),
              border: Border.all(
                color: tokens.accentPrimary.withValues(alpha: 0.42),
              ),
            ),
            child: service.isChecking
                ? DawnOrbitLoader(size: 18, color: tokens.accentPrimary)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.refresh_rounded,
                        size: 15,
                        color: tokens.accentPrimary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '检测',
                        style: TextStyle(
                          color: tokens.isDark
                              ? Colors.white
                              : tokens.accentPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        if (onClose != null) ...<Widget>[
          const SizedBox(width: 6),
          LiquidSpringPress(
            onTap: onClose,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.close_rounded,
                size: 19,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(
    AnimeUpdateService service,
    LiquidGlassTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (service.isChecking)
            const DawnOrbitLoader(size: 44)
          else
            Icon(
              Icons.check_circle_outline_rounded,
              size: 42,
              color: tokens.textMuted.withValues(alpha: 0.7),
            ),
          const SizedBox(height: 12),
          Text(
            service.isChecking ? '正在扫描在追番剧最新集数...' : '暂无新的在追番剧更新',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '优先检查已绑定的播放规则源，未绑定时自动回退 Bangumi 放送进度。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateEntryCard extends StatelessWidget {
  const _UpdateEntryCard({
    required this.item,
    required this.tokens,
    required this.coverUrl,
    required this.title,
    required this.onPrimaryAction,
  });

  final AnimeUpdateItem item;
  final LiquidGlassTokens tokens;
  final String coverUrl;
  final String title;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final isRuleSource = item.sourceKind == AnimeUpdateSourceKind.ruleSource;
    final badgeColor = isRuleSource ? tokens.accentPrimary : tokens.warning;
    final sourceLabel = isRuleSource
        ? '规则源可播 · ${item.pluginName ?? '已绑规则'}'
        : 'Bangumi 放送兜底';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: tokens.isDark
            ? Colors.white.withValues(alpha: item.isRead ? 0.04 : 0.08)
            : const Color(0xFF0F172A)
                .withValues(alpha: item.isRead ? 0.03 : 0.06),
        border: Border.all(
          color: item.isRead
              ? tokens.borderSubtle
              : badgeColor.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: <Widget>[
          NetworkImgLayer(
            src: coverUrl,
            width: 52,
            height: 70,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (!item.isRead) ...<Widget>[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.danger,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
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
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '已看至第 ${item.watchedEpisode} 集 · 更新至第 ${item.latestEpisode} 集',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: badgeColor.withValues(alpha: 0.15),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    sourceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          LiquidSpringPress(
            onTap: onPrimaryAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: isRuleSource
                    ? LinearGradient(
                        colors: <Color>[
                          tokens.accentPrimary.withValues(alpha: 0.28),
                          tokens.accentSecondary.withValues(alpha: 0.24),
                        ],
                      )
                    : null,
                color: isRuleSource
                    ? null
                    : tokens.warning.withValues(alpha: 0.16),
                border: Border.all(
                  color: badgeColor.withValues(alpha: 0.50),
                ),
              ),
              child: Text(
                isRuleSource ? '播放' : '去选源',
                style: TextStyle(
                  color: tokens.isDark ? Colors.white : badgeColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
