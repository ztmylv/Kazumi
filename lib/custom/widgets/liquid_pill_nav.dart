import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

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

/// Top floating Liquid Glass Pill Navbar featuring:
/// - Left: compact search pill button
/// - Center: spring-overshoot sliding capsule indicator with liquid stretch
/// - Right: paired utility pill (Update Bell with badge, Theme Studio, Settings)
class LiquidPillNavBar extends StatefulWidget {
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

  @override
  State<LiquidPillNavBar> createState() => _LiquidPillNavBarState();
}

class _LiquidPillNavBarState extends State<LiquidPillNavBar>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _pillSpring = SpringDescription(
    mass: 1.0,
    stiffness: 340.0,
    damping: 22.0,
  );

  late final AnimationController _indicatorController;
  final GlobalKey _capsuleRowKey = GlobalKey();
  final Map<String, GlobalKey> _tabKeys = <String, GlobalKey>{};
  final Map<String, _TabSlotGeometry> _tabGeometries =
      <String, _TabSlotGeometry>{};

  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncTabKeys();
    _activeIndex = _indexForId(widget.activeId);
    _indicatorController = AnimationController.unbounded(
      vsync: this,
      value: _activeIndex.toDouble(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTabs());
  }

  @override
  void didUpdateWidget(covariant LiquidPillNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTabKeys();
    final nextIndex = _indexForId(widget.activeId);
    if (nextIndex != _activeIndex) {
      _activeIndex = nextIndex;
      _animateIndicatorTo(nextIndex.toDouble());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTabs());
  }

  @override
  void dispose() {
    _indicatorController.dispose();
    super.dispose();
  }

  void _syncTabKeys() {
    final validIds = widget.items.map((item) => item.id).toSet();
    _tabKeys.removeWhere((key, _) => !validIds.contains(key));
    _tabGeometries.removeWhere((key, _) => !validIds.contains(key));
    for (final item in widget.items) {
      _tabKeys.putIfAbsent(item.id, GlobalKey.new);
    }
  }

  int _indexForId(String id) {
    final index = widget.items.indexWhere((item) => item.id == id);
    return index >= 0 ? index : 0;
  }

  void _animateIndicatorTo(double targetIndex) {
    final simulation = SpringSimulation(
      _pillSpring,
      _indicatorController.value,
      targetIndex,
      _indicatorController.velocity,
    );
    _indicatorController.animateWith(simulation);
  }

  void _measureTabs() {
    if (!mounted) return;
    final rowContext = _capsuleRowKey.currentContext;
    if (rowContext == null) return;
    final rowBox = rowContext.findRenderObject();
    if (rowBox is! RenderBox || !rowBox.hasSize) return;

    bool changed = false;
    for (final item in widget.items) {
      final tabContext = _tabKeys[item.id]?.currentContext;
      if (tabContext == null) continue;
      final tabBox = tabContext.findRenderObject();
      if (tabBox is! RenderBox || !tabBox.hasSize) continue;

      final topLeft = tabBox.localToGlobal(Offset.zero, ancestor: rowBox);
      final next = _TabSlotGeometry(
        left: topLeft.dx,
        width: tabBox.size.width,
        height: tabBox.size.height,
      );
      final prev = _tabGeometries[item.id];
      if (prev == null ||
          (prev.left - next.left).abs() > 0.5 ||
          (prev.width - next.width).abs() > 0.5) {
        _tabGeometries[item.id] = next;
        changed = true;
      }
    }

    if (changed && mounted) {
      setState(() {});
    }
  }

  _TabSlotGeometry? _interpolatedSlot(double position) {
    if (widget.items.isEmpty) return null;
    final maxIdx = widget.items.length - 1;
    final clamped = position.clamp(0.0, maxIdx.toDouble()).toDouble();
    final lowIdx = clamped.floor();
    final highIdx = clamped.ceil();
    final t = clamped - lowIdx;

    final lowGeo = _tabGeometries[widget.items[lowIdx].id];
    final highGeo = _tabGeometries[widget.items[highIdx].id];
    if (lowGeo == null || highGeo == null) {
      return _tabGeometries[widget.items[_activeIndex].id];
    }

    final overshoot = position - clamped;
    final overshootDx = overshoot * 14.0;
    final left = lowGeo.left + (highGeo.left - lowGeo.left) * t + overshootDx;
    final width = lowGeo.width + (highGeo.width - lowGeo.width) * t;
    final height = lowGeo.height + (highGeo.height - lowGeo.height) * t;

    return _TabSlotGeometry(left: left, width: width, height: height);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        children: <Widget>[
          _buildSearchPill(tokens),
          const Spacer(),
          _buildCenterCapsule(tokens),
          const Spacer(),
          _buildUtilityPill(tokens),
        ],
      ),
    );
  }

  Widget _buildSearchPill(LiquidGlassTokens tokens) {
    return LiquidSpringPress(
      onTap: widget.onSearchTap,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        tokens: tokens,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.search_rounded,
              size: 18,
              color: tokens.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              widget.searchHint,
              style: TextStyle(
                color: tokens.textMuted,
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
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      padding: const EdgeInsets.all(5),
      tokens: tokens,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          AnimatedBuilder(
            animation: _indicatorController,
            builder: (context, _) {
              final slot = _interpolatedSlot(_indicatorController.value);
              if (slot == null) {
                return const SizedBox.shrink();
              }
              final velocity = _indicatorController.velocity.abs();
              final stretchX =
                  1.0 + (velocity * 0.042).clamp(0.0, 0.22).toDouble();
              final squashY =
                  1.0 - (velocity * 0.010).clamp(0.0, 0.08).toDouble();

              return Transform.translate(
                offset: Offset(slot.left, 0),
                child: Transform.scale(
                  scaleX: stretchX,
                  scaleY: squashY,
                  child: Container(
                    width: slot.width,
                    height: slot.height,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: tokens.isDark
                            ? <Color>[
                                tokens.accentPrimary.withValues(alpha: 0.26),
                                tokens.accentSecondary.withValues(alpha: 0.18),
                              ]
                            : <Color>[
                                tokens.accentPrimary.withValues(alpha: 0.18),
                                tokens.accentSecondary.withValues(alpha: 0.14),
                              ],
                      ),
                      border: Border.all(
                        color: tokens.accentPrimary
                            .withValues(alpha: tokens.isDark ? 0.45 : 0.36),
                        width: 1.0,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: tokens.accentPrimary.withValues(alpha: 0.18),
                          blurRadius: 14,
                          spreadRadius: -3,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Row(
            key: _capsuleRowKey,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final item in widget.items)
                _NavTabButton(
                  key: _tabKeys[item.id],
                  item: item,
                  selected: item.id == widget.activeId,
                  tokens: tokens,
                  onTap: () => widget.onSelect(item.id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUtilityPill(LiquidGlassTokens tokens) {
    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      tokens: tokens,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _UtilityIconButton(
            icon: Icons.notifications_rounded,
            tooltip: '番剧更新通知',
            badgeCount: widget.unreadUpdateCount,
            tokens: tokens,
            onTap: widget.onBellTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.palette_rounded,
            tooltip: '外观与背景工坊',
            tokens: tokens,
            onTap: widget.onThemeTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.settings_rounded,
            tooltip: '设置',
            tokens: tokens,
            onTap: widget.onSettingsTap,
          ),
        ],
      ),
    );
  }
}

class _NavTabButton extends StatefulWidget {
  const _NavTabButton({
    super.key,
    required this.item,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final LiquidNavItem item;
  final bool selected;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;

  @override
  State<_NavTabButton> createState() => _NavTabButtonState();
}

class _NavTabButtonState extends State<_NavTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final textColor = widget.selected
        ? (tokens.isDark ? Colors.white : tokens.accentPrimary)
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LiquidSpringPress(
        pressedScale: 0.96,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.item.icon != null) ...<Widget>[
                Icon(widget.item.icon, size: 16, color: textColor),
                const SizedBox(width: 6),
              ],
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w500,
                ),
                child: Text(widget.item.label),
              ),
              if (widget.item.badgeCount > 0) ...<Widget>[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.danger,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.item.badgeCount > 99
                        ? '99+'
                        : '${widget.item.badgeCount}',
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
        ),
      ),
    );
  }
}

class _UtilityIconButton extends StatefulWidget {
  const _UtilityIconButton({
    required this.icon,
    required this.tooltip,
    required this.tokens,
    this.badgeCount = 0,
    this.onTap,
  });

  final IconData icon;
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
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: LiquidSpringPress(
          pressedScale: 0.90,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _hovered
                  ? (tokens.isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : const Color(0xFF0F172A).withValues(alpha: 0.06))
                  : Colors.transparent,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: <Widget>[
                Icon(
                  widget.icon,
                  size: 19,
                  color: hasBadge ? tokens.accentPrimary : tokens.textPrimary,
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
                        color: tokens.danger,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: tokens.danger.withValues(alpha: 0.55),
                            blurRadius: 6,
                          ),
                        ],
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
      ),
    );
  }
}

class _TabSlotGeometry {
  const _TabSlotGeometry({
    required this.left,
    required this.width,
    required this.height,
  });

  final double left;
  final double width;
  final double height;
}
