import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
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

/// Top floating Crystal Liquid Glass Pill Navbar featuring:
/// - Left: compact search pill droplet
/// - Center: convex pure-white refractive water-droplet active lens driven by
///   decoupled [AnalyticalSpring]s (X travel + elastic X/Y stretch wobble)
/// - Right: paired crystal utility pill (Update Bell with Vermilion badge,
///   Theme Studio, Settings)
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
  State<LiquidPillNavBar> createState() => _LiquidPillNavBarState();
}

class _LiquidPillNavBarState extends State<LiquidPillNavBar>
    with SingleTickerProviderStateMixin {
  static const double _posOmega = 18.0;
  static const double _posZeta = 0.56;
  static const double _wobbleXOmega = 17.0;
  static const double _wobbleXZeta = 0.42;
  static const double _wobbleYOmega = 12.0;
  static const double _wobbleYZeta = 0.34;

  late final Ticker _ticker;
  late final AnalyticalSpring _posSpring;
  final AnalyticalSpring _lensScaleX = AnalyticalSpring(x: 1.0);
  final AnalyticalSpring _lensScaleY = AnalyticalSpring(x: 1.0);

  final GlobalKey _capsuleRowKey = GlobalKey();
  final Map<String, GlobalKey> _tabKeys = <String, GlobalKey>{};
  final Map<String, _TabSlotGeometry> _tabGeometries =
      <String, _TabSlotGeometry>{};

  Duration _lastElapsed = Duration.zero;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncTabKeys();
    _activeIndex = _indexForId(widget.activeId);
    _posSpring = AnalyticalSpring(x: _activeIndex.toDouble());
    _ticker = createTicker(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTabs());
  }

  @override
  void didUpdateWidget(covariant LiquidPillNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTabKeys();
    final nextIndex = _indexForId(widget.activeId);
    if (nextIndex != _activeIndex) {
      final distance = (nextIndex - _activeIndex).abs();
      _activeIndex = nextIndex;
      // Kick decoupled X/Y springs out of phase for elastic water-droplet stretch.
      final clampedDistance = distance.clamp(1, 3).toInt();
      _lensScaleX.v += 1.45 * clampedDistance;
      _lensScaleY.v -= 0.72 * clampedDistance;
      _ensureTicking();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTabs());
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureTicking() {
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? (1.0 / 60.0)
        : (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;

    final targetIndex = _activeIndex.toDouble();
    _posSpring.step(targetIndex, _posOmega, _posZeta, dt);

    final speed = _posSpring.v.abs();
    final targetSX = (1.0 + (speed * 0.026).clamp(0.0, 0.16)).toDouble();
    final targetSY = (1.0 - (speed * 0.011).clamp(0.0, 0.07)).toDouble();
    _lensScaleX.step(targetSX, _wobbleXOmega, _wobbleXZeta, dt);
    _lensScaleY.step(targetSY, _wobbleYOmega, _wobbleYZeta, dt);

    if (_posSpring.isSettled(targetIndex) &&
        _lensScaleX.isSettled(1.0) &&
        _lensScaleY.isSettled(1.0)) {
      _posSpring
        ..x = targetIndex
        ..v = 0.0;
      _lensScaleX
        ..x = 1.0
        ..v = 0.0;
      _lensScaleY
        ..x = 1.0
        ..v = 0.0;
      _ticker.stop();
    }

    if (mounted) {
      setState(() {});
    }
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
    final overshootDx = overshoot * 10.0;
    final left = lowGeo.left + (highGeo.left - lowGeo.left) * t + overshootDx;
    final width = lowGeo.width + (highGeo.width - lowGeo.width) * t;
    final height = lowGeo.height + (highGeo.height - lowGeo.height) * t;

    return _TabSlotGeometry(left: left, width: width, height: height);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
    return LiquidDroplet(
      onTap: widget.onSearchTap,
      hoverScaleX: 1.028,
      hoverScaleY: 1.038,
      child: LiquidGlassSurface(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        elevationFactor: widget.scrollElevation,
        tokens: tokens,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.search_rounded,
              size: 17,
              color: tokens.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              widget.searchHint,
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
    final slot = _interpolatedSlot(_posSpring.x);
    final sx = _lensScaleX.x.clamp(0.88, 1.18).toDouble();
    final sy = _lensScaleY.x.clamp(0.88, 1.14).toDouble();

    return LiquidGlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      padding: const EdgeInsets.all(5),
      elevationFactor: widget.scrollElevation,
      tokens: tokens,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          if (slot != null)
            Transform.translate(
              offset: Offset(slot.left, 0),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                child: Container(
                  width: slot.width,
                  height: slot.height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: tokens.isDark
                        ? const Color(0xFF2C2C32)
                        : const Color(0xFFFFFFFF),
                    border: Border.all(
                      color: tokens.isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.black.withValues(alpha: 0.06),
                      width: 0.9,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: tokens.isDark ? 0.34 : 0.08,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                        spreadRadius: -2,
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: tokens.isDark ? 0.16 : 0.04,
                        ),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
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
      elevationFactor: widget.scrollElevation,
      tokens: tokens,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _UtilityIconButton(
            icon: Icons.notifications_none_rounded,
            activeIcon: Icons.notifications_rounded,
            tooltip: '番剧更新中心',
            badgeCount: widget.unreadUpdateCount,
            tokens: tokens,
            onTap: widget.onBellTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.palette_outlined,
            tooltip: '外观与背景工坊',
            tokens: tokens,
            onTap: widget.onThemeTap,
          ),
          const SizedBox(width: 2),
          _UtilityIconButton(
            icon: Icons.settings_outlined,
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
        ? tokens.textPrimary
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

    return LiquidDroplet(
      hoverScaleX: 1.022,
      hoverScaleY: 1.032,
      pressScale: 0.955,
      onHoverChanged: (hover) => setState(() => _hovered = hover),
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (widget.item.icon != null) ...<Widget>[
              Icon(widget.item.icon, size: 15.5, color: textColor),
              const SizedBox(width: 6),
            ],
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              style: TextStyle(
                color: textColor,
                fontSize: 13.5,
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(widget.item.label),
            ),
            if (widget.item.badgeCount > 0) ...<Widget>[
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
