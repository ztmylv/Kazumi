import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/settings/settings_detail_scaffold.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/custom_window_caption.dart';
import 'package:kazumi/utils/constants.dart';

class _CustomSettingsCategory {
  const _CustomSettingsCategory({
    required this.label,
    required this.description,
    required this.icon,
    required this.path,
  });

  final String label;
  final String description;
  final IconData icon;
  final String path;
}

class _CustomSettingsGroup {
  const _CustomSettingsGroup({
    required this.title,
    required this.categories,
  });

  final String title;
  final List<_CustomSettingsCategory> categories;
}

const List<_CustomSettingsGroup> _customSettingsGroups =
    <_CustomSettingsGroup>[
  _CustomSettingsGroup(
    title: '播放',
    categories: <_CustomSettingsCategory>[
      _CustomSettingsCategory(
        label: '播放设置',
        description: '解码、渲染与播放行为',
        icon: Icons.display_settings_outlined,
        path: '/settings/player',
      ),
      _CustomSettingsCategory(
        label: '弹幕设置',
        description: '弹幕来源与显示效果',
        icon: Icons.subtitles_outlined,
        path: '/settings/danmaku',
      ),
      _CustomSettingsCategory(
        label: '操作设置',
        description: '播放器按键映射',
        icon: Icons.keyboard_outlined,
        path: '/settings/keyboard',
      ),
    ],
  ),
  _CustomSettingsGroup(
    title: '资源',
    categories: <_CustomSettingsCategory>[
      _CustomSettingsCategory(
        label: '规则管理',
        description: '番剧资源规则',
        icon: Icons.extension_outlined,
        path: '/settings/plugin',
      ),
      _CustomSettingsCategory(
        label: '下载设置',
        description: '并发数与弹幕缓存',
        icon: Icons.downloading_outlined,
        path: '/settings/download-settings',
      ),
    ],
  ),
  _CustomSettingsGroup(
    title: '应用',
    categories: <_CustomSettingsCategory>[
      _CustomSettingsCategory(
        label: '外观设置',
        description: '主题、配色与字体',
        icon: Icons.palette_outlined,
        path: '/settings/theme',
      ),
      _CustomSettingsCategory(
        label: '界面设置',
        description: '启动、窗口行为与展示信息',
        icon: Icons.pages_outlined,
        path: '/settings/interface',
      ),
      _CustomSettingsCategory(
        label: '网络设置',
        description: '访问加速与代理',
        icon: Icons.language_outlined,
        path: '/settings/proxy',
      ),
    ],
  ),
  _CustomSettingsGroup(
    title: '同步',
    categories: <_CustomSettingsCategory>[
      _CustomSettingsCategory(
        label: '本机 Kazumi 同步',
        description: '与本机原版 Kazumi 双向同步数据',
        icon: Icons.sync_alt_rounded,
        path: '/settings/local-sync',
      ),
      _CustomSettingsCategory(
        label: '云端同步设置',
        description: 'Bangumi 与 WebDAV 多设备同步',
        icon: Icons.cloud_outlined,
        path: '/settings/sync',
      ),
    ],
  ),
  _CustomSettingsGroup(
    title: '其他',
    categories: <_CustomSettingsCategory>[
      _CustomSettingsCategory(
        label: '更新设置',
        description: '应用与规则更新',
        icon: Icons.update_rounded,
        path: '/settings/update',
      ),
      _CustomSettingsCategory(
        label: '存储与日志',
        description: '图片缓存与错误日志',
        icon: Icons.storage_outlined,
        path: '/settings/storage',
      ),
      _CustomSettingsCategory(
        label: '关于',
        description: '版本与开源信息',
        icon: Icons.info_outline_rounded,
        path: '/settings/about',
      ),
    ],
  ),
];

String _normalizePath(String path) =>
    path.endsWith('/') ? path.substring(0, path.length - 1) : path;

bool _isWithinPath(String location, String path) =>
    location == path || location.startsWith('$path/');

String _resolveCategoryPath(String location) {
  if (location == '/settings') {
    return '/settings/player';
  }
  if (_isWithinPath(location, '/settings/bangumi') ||
      _isWithinPath(location, '/settings/webdav')) {
    return '/settings/sync';
  }
  for (final group in _customSettingsGroups) {
    for (final category in group.categories) {
      if (_isWithinPath(location, category.path)) {
        return category.path;
      }
    }
  }
  return location;
}

/// Porcelain & Ink desktop two-pane Settings Shell matching upstream
/// [SettingsPage]'s exact [RouterOutlet] and [SettingsPaneScope] contract.
class CustomSettingsPage extends StatefulWidget {
  const CustomSettingsPage({
    super.key,
    required this.location,
  });

  final String location;

  @override
  State<CustomSettingsPage> createState() => _CustomSettingsPageState();
}

class _CustomSettingsPageState extends State<CustomSettingsPage> {
  final GlobalKey<RouterOutletState> _outletKey =
      GlobalKey<RouterOutletState>();
  Object? _categoryNavigation;
  late String _location = _normalizePath(widget.location);

  String get _selectedCategoryPath => _resolveCategoryPath(_location);
  bool get _isSecondaryRoute =>
      _location != '/settings' && _location != _selectedCategoryPath;

  @override
  void didUpdateWidget(covariant CustomSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _categoryNavigation = null;
      _location = _normalizePath(widget.location);
    }
  }

  void _replaceCategory(String path) {
    final outlet = _outletKey.currentState;
    if (outlet == null) return;
    if (!outlet.canPop &&
        !_isSecondaryRoute &&
        _selectedCategoryPath == path) {
      return;
    }
    _categoryNavigation = null;
    outlet.navigate(path);
    setState(() => _location = path);
  }

  Future<void> _pushCategory(String path) async {
    final outlet = _outletKey.currentState;
    if (outlet == null || _categoryNavigation != null) return;
    final navigation = Object();
    final previousLocation = _location;
    _categoryNavigation = navigation;
    setState(() => _location = path);
    await outlet.push<void>(path);
    if (!mounted || _categoryNavigation != navigation) return;
    setState(() {
      _categoryNavigation = null;
      _location = previousLocation;
    });
  }

  void _goBack() {
    if (_outletKey.currentState?.maybePop() ?? false) return;
    _exitSettings();
  }

  void _exitSettings() {
    if (!context.maybePop()) {
      context.navigate('/tab/my/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final sidebarBg =
        tokens.isDark ? const Color(0xFF141417) : const Color(0xFFF7F7F8);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > LayoutBreakpoint.compact['width']!;

        return NavigatorPopHandler<Object?>(
          onPopWithResult: (_) => _goBack(),
          child: Scaffold(
            backgroundColor: tokens.surfaceBg,
            body: SafeArea(
              child: Column(
                children: <Widget>[
                  CustomWindowCaption(tokens: tokens),
                  if (wide) _buildTopHeader(tokens),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // Keep RouterOutlet at the same tree position across resize.
                        SizedBox(
                          width: wide ? 268 : 0,
                          child: Offstage(
                            offstage: !wide,
                            child: Container(
                              decoration: BoxDecoration(
                                color: sidebarBg,
                                border: Border(
                                  right: BorderSide(
                                    color: tokens.hairlineBorder,
                                    width: 1.0,
                                  ),
                                ),
                              ),
                              child: _CustomSettingsSidebar(
                                selectedPath: _selectedCategoryPath,
                                tokens: tokens,
                                onSelect: _replaceCategory,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: ColoredBox(
                            color: tokens.surfaceBg,
                            child: Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                SettingsPaneScope(
                                  embedded: wide,
                                  showBackButton: _isSecondaryRoute,
                                  onBack: _goBack,
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      pageTransitionsTheme:
                                          settingsPageTransitionsTheme,
                                    ),
                                    child: RouterOutlet(key: _outletKey),
                                  ),
                                ),
                                if (!wide && _location == '/settings')
                                  ColoredBox(
                                    color: tokens.surfaceBg,
                                    child: Column(
                                      children: <Widget>[
                                        _buildTopHeader(tokens),
                                        Expanded(
                                          child: _CustomSettingsSidebar(
                                            selectedPath: '',
                                            tokens: tokens,
                                            onSelect: _pushCategory,
                                          ),
                                        ),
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopHeader(LiquidGlassTokens tokens) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: tokens.surfaceBg,
        border: Border(
          bottom: BorderSide(color: tokens.hairlineBorder, width: 1.0),
        ),
      ),
      child: Row(
        children: <Widget>[
          LiquidDroplet(
            hoverScaleX: 1.04,
            hoverScaleY: 1.05,
            onTap: _exitSettings,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: tokens.quietSurface,
                border: Border.all(color: tokens.hairlineBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.arrow_back_rounded,
                    size: 16,
                    color: tokens.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '设置',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Text(
            'Kazumi 偏好设置与数据同步',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 12.5,
            ),
          ),
          const Spacer(),
          LiquidDroplet(
            hoverScaleX: 1.06,
            hoverScaleY: 1.08,
            onTap: _exitSettings,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.quietSurface,
              ),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomSettingsSidebar extends StatelessWidget {
  const _CustomSettingsSidebar({
    required this.selectedPath,
    required this.tokens,
    required this.onSelect,
  });

  final String selectedPath;
  final LiquidGlassTokens tokens;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
        children: <Widget>[
          for (int g = 0; g < _customSettingsGroups.length; g++) ...<Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(12, g == 0 ? 4 : 18, 12, 6),
              child: Text(
                _customSettingsGroups[g].title,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            for (final category in _customSettingsGroups[g].categories)
              _SidebarDestinationPill(
                category: category,
                selected: selectedPath == category.path,
                tokens: tokens,
                onTap: () => onSelect(category.path),
              ),
          ],
        ],
      ),
    );
  }
}

class _SidebarDestinationPill extends StatefulWidget {
  const _SidebarDestinationPill({
    required this.category,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final _CustomSettingsCategory category;
  final bool selected;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;

  @override
  State<_SidebarDestinationPill> createState() =>
      _SidebarDestinationPillState();
}

class _SidebarDestinationPillState extends State<_SidebarDestinationPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final selectedFg = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    final foreground = widget.selected
        ? selectedFg
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

    final bgColor = widget.selected
        ? tokens.accentPrimary
        : (_hovered
            ? (tokens.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.045))
            : Colors.transparent);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: LiquidDroplet(
        hoverScaleX: 1.016,
        hoverScaleY: 1.024,
        pressScale: 0.965,
        onHoverChanged: (hover) => setState(() => _hovered = hover),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: bgColor,
          ),
          child: Row(
            children: <Widget>[
              Icon(widget.category.icon, size: 19, color: foreground),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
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
