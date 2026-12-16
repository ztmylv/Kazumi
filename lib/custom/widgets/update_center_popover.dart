import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/upstream_update/upstream_kazumi_update_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';

/// Anchored Crystal Liquid Glass popover listing detected updates for watching anime.
class UpdateCenterPopover extends StatelessWidget {
  const UpdateCenterPopover({
    super.key,
    required this.onPlayUpdate,
    required this.onRefresh,
    this.onOpenAppUpdates,
    this.onClose,
  });

  final Future<void> Function(AnimeUpdateItem item) onPlayUpdate;
  final VoidCallback onRefresh;
  final VoidCallback? onOpenAppUpdates;
  final VoidCallback? onClose;

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(AnimeUpdateItem item) onPlayUpdate,
    required VoidCallback onRefresh,
    VoidCallback? onOpenAppUpdates,
  }) {
    return showLiquidPopover<void>(
      context: context,
      alignment: Alignment.topRight,
      padding: const EdgeInsets.only(top: 74, right: 20, left: 20, bottom: 20),
      builder: (dialogContext) => UpdateCenterPopover(
        onPlayUpdate: onPlayUpdate,
        onRefresh: onRefresh,
        onOpenAppUpdates: onOpenAppUpdates,
        onClose: () => Navigator.of(dialogContext).maybePop(),
      ),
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
    final service = AnimeUpdateService.instance;
    final upstreamService = UpstreamKazumiUpdateService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[service, upstreamService]),
      builder: (context, _) {
        final updates = service.updates;
        final tokens = LiquidGlassTokens.current();
        final combinedUnread =
            service.unreadCount + (upstreamService.hasUnreadAppUpdate ? 1 : 0);

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 600),
          child: LiquidGlassSurface(
            strong: true,
            blur: 24,
            elevationFactor: 0.9,
            borderRadius: const BorderRadius.all(Radius.circular(24)),
            padding: const EdgeInsets.all(20),
            tokens: tokens,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeader(service, combinedUnread, tokens),
                const SizedBox(height: 14),
                Divider(height: 1, thickness: 1, color: tokens.hairlineBorder),
                const SizedBox(height: 14),
                if (upstreamService.hasAnyAppUpdate) ...<Widget>[
                  _UpstreamAppUpdateBanner(
                    service: upstreamService,
                    tokens: tokens,
                    onTap: () {
                      upstreamService.markUpdatesSeen();
                      onClose?.call();
                      if (onOpenAppUpdates != null) {
                        onOpenAppUpdates!();
                      } else {
                        context.pushNamed('/settings/update');
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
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
                            return StaggeredReveal(
                              index: index,
                              stepDelay: const Duration(milliseconds: 24),
                              slideOffsetY: 10,
                              child: _UpdateEntryCard(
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
                              ),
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

  Widget _buildHeader(
    AnimeUpdateService service,
    int combinedUnread,
    LiquidGlassTokens tokens,
  ) {
    return Row(
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: tokens.quietSurface,
            border: Border.all(color: tokens.hairlineBorder),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Icon(
                Icons.notifications_none_rounded,
                size: 20,
                color: tokens.textPrimary,
              ),
              if (combinedUnread > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.accentEditorial,
                    ),
                  ),
                ),
            ],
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
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                '${_formatCheckedAt(service.lastCheckedAt)} · 未读 $combinedUnread 条',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (service.unreadCount > 0) ...<Widget>[
          LiquidDroplet(
            onTap: service.markAllRead,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: tokens.quietSurface,
                border: Border.all(color: tokens.hairlineBorder),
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
        LiquidDroplet(
          enabled: !service.isChecking,
          onTap: onRefresh,
          child: Tooltip(
            message: '立即检测更新',
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.quietSurface,
                border: Border.all(color: tokens.hairlineBorder),
              ),
              child: Center(
                child: service.isChecking
                    ? DawnOrbitLoader(size: 18, color: tokens.accentPrimary)
                    : Icon(
                        Icons.refresh_rounded,
                        size: 17,
                        color: tokens.textPrimary,
                      ),
              ),
            ),
          ),
        ),
        if (onClose != null) ...<Widget>[
          const SizedBox(width: 6),
          LiquidDroplet(
            onTap: onClose,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.quietSurface,
                border: Border.all(color: tokens.hairlineBorder),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 17,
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
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 42),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (service.isChecking) ...<Widget>[
            DawnOrbitLoader(size: 38, color: tokens.accentPrimary),
            const SizedBox(height: 14),
            Text(
              '正在检测当季在追新番最新剧集…',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else ...<Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.quietSurface,
                border: Border.all(color: tokens.hairlineBorder),
              ),
              child: Icon(
                Icons.check_rounded,
                size: 24,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '所有当季在追新番均已是最新进度',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '仅追踪当季在追新番（自动忽略已完结未看作品），按设定周期检测规则源与 Bangumi 放送',
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            LiquidDroplet(
              onTap: onRefresh,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: tokens.accentPrimary,
                ),
                child: Text(
                  '立即检测',
                  style: TextStyle(
                    color: onPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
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
    final isRule = item.sourceKind == AnimeUpdateSourceKind.ruleSource;
    final statusColor = isRule ? tokens.success : tokens.accentEditorial;
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return EditorialCard(
      borderRadius: const BorderRadius.all(Radius.circular(16)),
      padding: const EdgeInsets.all(11),
      hoverLift: false,
      onTap: onPrimaryAction,
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: NetworkImgLayer(
              src: coverUrl,
              width: 50,
              height: 68,
              borderRadius: BorderRadius.circular(10),
            ),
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
                          color: tokens.accentEditorial,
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
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.watchedEpisode > 0
                      ? '更新至第 ${item.latestEpisode} 集 · 已看至第 ${item.watchedEpisode} 集'
                      : '已更新至第 ${item.latestEpisode} 集',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: statusColor.withValues(alpha: 0.10),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: statusColor,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          isRule
                              ? '规则源可播 · ${item.pluginName ?? '已绑定规则'}'
                              : 'Bangumi 放送兜底',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          LiquidDroplet(
            onTap: onPrimaryAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: isRule ? tokens.accentPrimary : tokens.quietSurface,
                border: isRule
                    ? null
                    : Border.all(color: tokens.hairlineBorder),
              ),
              child: Text(
                isRule ? '播放' : '去选源',
                style: TextStyle(
                  color: isRule ? onPrimary : tokens.textPrimary,
                  fontSize: 12,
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

class _UpstreamAppUpdateBanner extends StatelessWidget {
  const _UpstreamAppUpdateBanner({
    required this.service,
    required this.tokens,
    required this.onTap,
  });

  final UpstreamKazumiUpdateService service;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    final parts = <String>[
      if (service.hasNewerUpstreamKernel)
        '原版内核 ${service.latestUpstreamRelease?.version}',
      if (service.hasNewerStudioRelease)
        'Studio ${service.latestStudioRelease?.version}',
      if (service.hasNewerVanillaAppUpdate)
        '本机原版可更新',
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tokens.accentEditorial.withValues(alpha: 0.08),
        border: Border.all(
          color: tokens.accentEditorial.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.system_update_alt_rounded,
            size: 18,
            color: tokens.accentEditorial,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '检测到 Kazumi 内核 / 应用新版本',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  parts.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          LiquidDroplet(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: tokens.accentPrimary,
              ),
              child: Text(
                '前往更新',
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
    );
  }
}
