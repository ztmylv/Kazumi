import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

/// Popover/dialog allowing users to customize appearance, background mode,
/// local wallpaper, update check cadence, Windows Toast notifications, and
/// switch back to the classic Kazumi UI.
class CustomThemeStudioPopover extends StatefulWidget {
  const CustomThemeStudioPopover({
    super.key,
    this.onClose,
    this.onSwitchToClassicUi,
  });

  final VoidCallback? onClose;
  final VoidCallback? onSwitchToClassicUi;

  /// Presents [CustomThemeStudioPopover] as a frosted floating dialog.
  static Future<void> show(
    BuildContext context, {
    VoidCallback? onSwitchToClassicUi,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '外观与背景工坊',
      barrierColor: Colors.black.withValues(alpha: 0.36),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogContext, _, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              type: MaterialType.transparency,
              child: CustomThemeStudioPopover(
                onClose: () => Navigator.of(dialogContext).maybePop(),
                onSwitchToClassicUi: () {
                  Navigator.of(dialogContext).maybePop();
                  onSwitchToClassicUi?.call();
                },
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

  @override
  State<CustomThemeStudioPopover> createState() =>
      _CustomThemeStudioPopoverState();
}

class _CustomThemeStudioPopoverState extends State<CustomThemeStudioPopover> {
  static const List<_ColorSwatchOption> _darkSwatches = <_ColorSwatchOption>[
    _ColorSwatchOption('曜石黑', 0xFF0B0D12),
    _ColorSwatchOption('深海蓝', 0xFF0C1424),
    _ColorSwatchOption('夜幕紫', 0xFF141020),
    _ColorSwatchOption('松墨绿', 0xFF0B1615),
    _ColorSwatchOption('石墨灰', 0xFF16181F),
  ];

  static const List<_ColorSwatchOption> _lightSwatches = <_ColorSwatchOption>[
    _ColorSwatchOption('晴空雾', 0xFFF3F6FB),
    _ColorSwatchOption('暖纸白', 0xFFF8F5EF),
    _ColorSwatchOption('冰川青', 0xFFEDF6F9),
    _ColorSwatchOption('浅薰紫', 0xFFF4F1FA),
    _ColorSwatchOption('素瓷灰', 0xFFF1F3F6),
  ];

  static const List<Color> _ambientSeeds = <Color>[
    Color(0xFF38BDF8),
    Color(0xFF5EEAD4),
    Color(0xFFA78BFA),
    Color(0xFFF472B6),
    Color(0xFFFB923C),
    Color(0xFF34D399),
  ];

  bool _pickingWallpaper = false;

  Future<void> _selectDarkMode(bool dark) async {
    final storage = CustomStorage.instance;
    await storage.setDarkMode(dark);
    final currentColor = Color(storage.solidColorValue);
    final lum = currentColor.computeLuminance();
    if (dark && lum > 0.55) {
      await storage.setSolidColorValue(CustomStorage.defaultDarkSolidColor);
    } else if (!dark && lum < 0.35) {
      await storage.setSolidColorValue(CustomStorage.defaultLightSolidColor);
    }
  }

  Future<void> _pickWallpaper() async {
    if (_pickingWallpaper) return;
    setState(() => _pickingWallpaper = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      final selectedPath = result?.files.single.path;
      if (selectedPath != null && selectedPath.isNotEmpty) {
        await CustomStorage.instance.setWallpaperPath(selectedPath);
        await CustomStorage.instance.setBgMode(CustomBgMode.wallpaper);
      }
    } finally {
      if (mounted) {
        setState(() => _pickingWallpaper = false);
      }
    }
  }

  Future<void> _switchToClassicUi() async {
    await CustomStorage.instance.setCustomUiEnabled(false);
    widget.onSwitchToClassicUi?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CustomStorage.instance,
      builder: (context, _) {
        final storage = CustomStorage.instance;
        final tokens = LiquidGlassTokens.fromStorage(storage);
        final swatches = storage.isDarkMode ? _darkSwatches : _lightSwatches;

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 468, maxHeight: 680),
          child: LiquidGlassSurface(
            strong: true,
            blur: 28,
            borderRadius: const BorderRadius.all(Radius.circular(28)),
            padding: const EdgeInsets.all(24),
            tokens: tokens,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeader(tokens),
                  const SizedBox(height: 20),
                  _SectionLabel(label: '明暗主题', tokens: tokens),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _ChoicePill(
                          label: '深色模式',
                          icon: Icons.dark_mode_rounded,
                          selected: storage.isDarkMode,
                          tokens: tokens,
                          onTap: () => _selectDarkMode(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ChoicePill(
                          label: '浅色模式',
                          icon: Icons.light_mode_rounded,
                          selected: !storage.isDarkMode,
                          tokens: tokens,
                          onTap: () => _selectDarkMode(false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _SectionLabel(label: '背景模式', tokens: tokens),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _ChoicePill(
                          label: '纯色',
                          icon: Icons.circle_rounded,
                          selected: storage.bgMode == CustomBgMode.solid,
                          tokens: tokens,
                          onTap: () => storage.setBgMode(CustomBgMode.solid),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ChoicePill(
                          label: '流光氛围',
                          icon: Icons.auto_awesome_rounded,
                          selected: storage.bgMode == CustomBgMode.ambient,
                          tokens: tokens,
                          onTap: () => storage.setBgMode(CustomBgMode.ambient),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ChoicePill(
                          label: '本地壁纸',
                          icon: Icons.wallpaper_rounded,
                          selected: storage.bgMode == CustomBgMode.wallpaper,
                          tokens: tokens,
                          onTap: () =>
                              storage.setBgMode(CustomBgMode.wallpaper),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (storage.bgMode == CustomBgMode.solid)
                    _buildSolidPalette(storage, swatches, tokens),
                  if (storage.bgMode == CustomBgMode.ambient)
                    _buildAmbientPalette(storage, tokens),
                  if (storage.bgMode == CustomBgMode.wallpaper)
                    _buildWallpaperPicker(storage, tokens),
                  const SizedBox(height: 20),
                  _SectionLabel(label: '追番更新检测频率', tokens: tokens),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      for (int i = 0;
                          i < CustomStorage.allowedUpdateIntervals.length;
                          i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _ChoicePill(
                            label:
                                '${CustomStorage.allowedUpdateIntervals[i]} 分钟',
                            selected: storage.updateCheckIntervalMinutes ==
                                CustomStorage.allowedUpdateIntervals[i],
                            tokens: tokens,
                            onTap: () => storage.setUpdateCheckIntervalMinutes(
                              CustomStorage.allowedUpdateIntervals[i],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  _buildToastToggle(storage, tokens),
                  const SizedBox(height: 20),
                  Divider(color: tokens.borderSubtle, height: 1),
                  const SizedBox(height: 16),
                  LiquidSpringPress(
                    onTap: _switchToClassicUi,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: tokens.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFF0F172A).withValues(alpha: 0.05),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 18,
                            color: tokens.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '切回原版 Kazumi UI',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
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
      },
    );
  }

  Widget _buildHeader(LiquidGlassTokens tokens) {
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
            Icons.palette_rounded,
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
                '外观与背景工坊',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Liquid Glass 定制界面与更新通知设置',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (widget.onClose != null)
          LiquidSpringPress(
            onTap: widget.onClose,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.close_rounded,
                size: 20,
                color: tokens.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSolidPalette(
    CustomStorage storage,
    List<_ColorSwatchOption> swatches,
    LiquidGlassTokens tokens,
  ) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (final swatch in swatches)
          LiquidSpringPress(
            onTap: () => storage.setSolidColorValue(swatch.colorValue),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: storage.solidColorValue == swatch.colorValue
                    ? tokens.accentPrimary.withValues(alpha: 0.16)
                    : (tokens.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFF0F172A).withValues(alpha: 0.04)),
                border: Border.all(
                  color: storage.solidColorValue == swatch.colorValue
                      ? tokens.accentPrimary
                      : tokens.borderSubtle,
                  width: storage.solidColorValue == swatch.colorValue ? 1.4 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(swatch.colorValue),
                      border: Border.all(
                        color: tokens.borderSpecularTop,
                        width: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    swatch.label,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAmbientPalette(CustomStorage storage, LiquidGlassTokens tokens) {
    final activeSeed = storage.effectiveAmbientSeedColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final seed in _ambientSeeds) ...<Widget>[
              LiquidSpringPress(
                onTap: () => storage.setAmbientSeedColor(seed),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 30,
                  height: 30,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: seed,
                    border: Border.all(
                      color: activeSeed.toARGB32() == seed.toARGB32()
                          ? Colors.white
                          : Colors.transparent,
                      width: 2.2,
                    ),
                    boxShadow: activeSeed.toARGB32() == seed.toARGB32()
                        ? <BoxShadow>[
                            BoxShadow(
                              color: seed.withValues(alpha: 0.55),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '流光氛围模式将渲染柔和多层径向光晕，并在浏览番剧时自动响应封面色调。',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }

  Widget _buildWallpaperPicker(
    CustomStorage storage,
    LiquidGlassTokens tokens,
  ) {
    final path = storage.wallpaperPath;
    final hasFile = path != null && path.isNotEmpty && File(path).existsSync();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tokens.isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFF0F172A).withValues(alpha: 0.04),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 56,
              height: 40,
              child: hasFile
                  ? Image.file(File(path), fit: BoxFit.cover)
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: <Color>[
                            tokens.accentPrimary.withValues(alpha: 0.35),
                            tokens.accentSecondary.withValues(alpha: 0.35),
                          ],
                        ),
                      ),
                      child: Icon(
                        Icons.image_rounded,
                        size: 20,
                        color: tokens.textPrimary,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              hasFile ? path : '尚未选择本地壁纸（将显示默认极光渐变）',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (path != null)
            LiquidSpringPress(
              onTap: () => storage.setWallpaperPath(null),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: tokens.textMuted,
                ),
              ),
            ),
          const SizedBox(width: 4),
          LiquidSpringPress(
            onTap: _pickingWallpaper ? null : _pickWallpaper,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: tokens.accentPrimary.withValues(alpha: 0.20),
                border: Border.all(
                  color: tokens.accentPrimary.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                _pickingWallpaper ? '选择中...' : '选择图片',
                style: TextStyle(
                  color: tokens.isDark ? Colors.white : tokens.accentPrimary,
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

  Widget _buildToastToggle(CustomStorage storage, LiquidGlassTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tokens.isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFF0F172A).withValues(alpha: 0.03),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.notifications_active_rounded,
            size: 19,
            color: tokens.accentPrimary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Windows 系统原生更新通知',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '检测到在追番剧更新时推送桌面 Toast 提醒',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: storage.windowsToastEnabled,
            thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
              if (states.contains(WidgetState.selected)) {
                return tokens.accentPrimary;
              }
              return null;
            }),
            trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
              if (states.contains(WidgetState.selected)) {
                return tokens.accentPrimary.withValues(alpha: 0.32);
              }
              return null;
            }),
            onChanged: (value) => storage.setWindowsToastEnabled(value),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.label,
    required this.tokens,
  });

  final String label;
  final LiquidGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: tokens.textSecondary,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final LiquidGlassTokens tokens;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return LiquidSpringPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected
              ? tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.22 : 0.14,
                )
              : (tokens.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : const Color(0xFF0F172A).withValues(alpha: 0.04)),
          border: Border.all(
            color: selected
                ? tokens.accentPrimary.withValues(alpha: 0.65)
                : tokens.borderSubtle,
            width: selected ? 1.3 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(
                icon,
                size: 15,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected
                      ? (tokens.isDark ? Colors.white : tokens.accentPrimary)
                      : tokens.textSecondary,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatchOption {
  const _ColorSwatchOption(this.label, this.colorValue);

  final String label;
  final int colorValue;
}
