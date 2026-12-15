import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/liquid_option_bar.dart';
import 'package:kazumi/custom/widgets/custom_window_caption.dart';

/// Navigation tab descriptor for [LiquidPillNavBar].
@immutable
class LiquidNavItem {
  const LiquidNavItem({
    required this.id,
    required this.label,
    this.badgeCount = 0,
    this.icon,
  });

  final String id;
  final String label;
  final int badgeCount;
  final IconData? icon;
}

/// Floating search, sliding glass navigation and utility controls.
class LiquidPillNavBar extends StatelessWidget {
  const LiquidPillNavBar({
    super.key,
    required this.items,
    required this.activeId,
    required this.onSelect,
    this.onSearchTap,
    this.onBellTap,
    this.onThemeTap,
    this.onSettingsTap,
    this.unreadUpdateCount = 0,
    this.searchHint = '搜索番剧...',
    this.scrollElevation = 0.0,
  });

  final List<LiquidNavItem> items;
  final String activeId;
  final ValueChanged<String> onSelect;
  final VoidCallback? onSearchTap;
  final VoidCallback? onBellTap;
  final VoidCallback? onThemeTap;
  final VoidCallback? onSettingsTap;
  final int unreadUpdateCount;
  final String searchHint;
  final double scrollElevation;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();

    return Stack(
      children: [
        // Only empty space moves the window. Tabs keep their own drag gesture.
        if (Platform.isWindows)
          const Positioned.fill(
            child: WindowDragArea(child: SizedBox.expand()),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: <Widget>[
              _buildSearchPill(tokens),
              Expanded(child: Center(child: _buildCenterCapsule(tokens))),
              _buildUtilityPill(tokens),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchPill(LiquidGlassTokens tokens) {
    return LiquidDroplet(
      onTap: onSearchTap,
      hoverScaleX: 1.028,
      hoverScaleY: 1.038,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        elevationFactor: scrollElevation,
        tokens: tokens,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.search_rounded, size: 17, color: tokens.textSecondary),
            const SizedBox(width: 8),
            Text(
              searchHint,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterCapsule(LiquidGlassTokens tokens) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LiquidOptionBar(
      tokens: tokens,
      navigation: true,
      elevation: scrollElevation,
      selected: items
          .indexWhere((item) => item.id == activeId)
          .clamp(0, items.length - 1),
      onSelect: (index) => onSelect(items[index].id),
      labels: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                Icon(item.icon),
                const SizedBox(width: 6),
              ],
              Text(item.label),
              if (item.badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentEditorial,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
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
      ],
    );
  }

  Widget _buildUtilityPill(LiquidGlassTokens tokens) {
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      elevationFactor: scrollElevation,
      tokens: tokens,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _UtilityIconButton(
            icon: Icons.notifications_none_rounded,
            activeIcon: Icons.notifications_rounded,
            tooltip: '番剧更新中心',
            badgeCount: unreadUpdateCount,
            tokens: tokens,
            onTap: onBellTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.palette_outlined,
            tooltip: '外观与背景工坊',
            tokens: tokens,
            onTap: onThemeTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.settings_outlined,
            tooltip: '设置',
            tokens: tokens,
            onTap: onSettingsTap,
          ),
        ],
      ),
    );
  }
}

class _UtilityIconButton extends StatefulWidget {
  const _UtilityIconButton({
    required this.icon,
    this.activeIcon,
    required this.tooltip,
    required this.tokens,
    this.badgeCount = 0,
    this.onTap,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String tooltip;
  final LiquidGlassTokens tokens;
  final int badgeCount;
  final VoidCallback? onTap;

  @override
  State<_UtilityIconButton> createState() => _UtilityIconButtonState();
}

class _UtilityIconButtonState extends State<_UtilityIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final hasBadge = widget.badgeCount > 0;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: LiquidDroplet(
        hoverScaleX: 1.05,
        hoverScaleY: 1.07,
        pressScale: 0.90,
        onHoverChanged: (hover) => setState(() => _hovered = hover),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hovered
                ? (tokens.isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.055))
                : Colors.transparent,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              Icon(
                hasBadge ? (widget.activeIcon ?? widget.icon) : widget.icon,
                size: 19,
                color: tokens.textPrimary,
              ),
              if (hasBadge)
                Positioned(
                  top: 3,
                  right: 2,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: tokens.accentEditorial,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.badgeCount > 99 ? '99+' : '${widget.badgeCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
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
