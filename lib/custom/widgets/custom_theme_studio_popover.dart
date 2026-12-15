import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';

/// Anchored Crystal Liquid Glass popover for customizing Porcelain & Ink themes,
/// preset/custom canvas colors, local wallpapers, update intervals, Windows
/// Toast notifications, and switching back to classic Kazumi UI.
class CustomThemeStudioPopover extends StatefulWidget {
  const CustomThemeStudioPopover({
    super.key,
    this.onClose,
    this.onSwitchToClassicUi,
  });

  final VoidCallback? onClose;
  final VoidCallback? onSwitchToClassicUi;

  /// Presents [CustomThemeStudioPopover] using [showLiquidPopover] anchored top-right.
  static Future<void> show(
    BuildContext context, {
    VoidCallback? onSwitchToClassicUi,
  }) {
    return showLiquidPopover<void>(
      context: context,
      alignment: Alignment.topRight,
      builder: (dialogContext) => CustomThemeStudioPopover(
        onClose: () => Navigator.of(dialogContext).maybePop(),
        onSwitchToClassicUi: () {
          Navigator.of(dialogContext).maybePop();
          onSwitchToClassicUi?.call();
        },
      ),
    );
  }

  @override
  State<CustomThemeStudioPopover> createState() =>
      _CustomThemeStudioPopoverState();
}

class _CustomThemeStudioPopoverState extends State<CustomThemeStudioPopover> {
  static const List<_ColorSwatchOption> _presetSwatches = <_ColorSwatchOption>[
    _ColorSwatchOption('纯白默认', 0xFFFFFFFF, false),
    _ColorSwatchOption('暖纸白', 0xFFFAF9F6, false),
    _ColorSwatchOption('雪花石', 0xFFF5F5F7, false),
    _ColorSwatchOption('曜石黑', 0xFF0E0E10, true),
    _ColorSwatchOption('石墨夜', 0xFF16161A, true),
  ];

  static const List<Color> _ambientSeeds = <Color>[
    Color(0xFFE5484D),
    Color(0xFFD97706),
    Color(0xFF16A34A),
    Color(0xFF78716C),
    Color(0xFF3F3F46),
    Color(0xFFE11D48),
  ];

  late final TextEditingController _hexController;
  bool _pickingWallpaper = false;
  String? _hexError;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(
      text: _formatHex(CustomStorage.instance.solidColorValue),
    );
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  static String _formatHex(int argb) {
    final rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Future<void> _selectDarkMode(bool dark) async {
    final storage = CustomStorage.instance;
    await storage.setDarkMode(dark);
    final currentColor = Color(storage.solidColorValue);
    final lum = currentColor.computeLuminance();
    if (dark && lum > 0.55) {
      await storage.setSolidColorValue(CustomStorage.defaultDarkSolidColor);
      _hexController.text = _formatHex(CustomStorage.defaultDarkSolidColor);
    } else if (!dark && lum < 0.35) {
      await storage.setSolidColorValue(CustomStorage.defaultLightSolidColor);
      _hexController.text = _formatHex(CustomStorage.defaultLightSolidColor);
    }
  }

  Future<void> _applyPresetSwatch(_ColorSwatchOption swatch) async {
    final storage = CustomStorage.instance;
    await storage.setDarkMode(swatch.isDark);
    await storage.setSolidColorValue(swatch.colorValue);
    await storage.setBgMode(CustomBgMode.solid);
    _hexController.text = _formatHex(swatch.colorValue);
    if (_hexError != null && mounted) {
      setState(() => _hexError = null);
    }
  }

  Future<void> _applyCustomHex() async {
    final raw = _hexController.text.trim().replaceFirst('#', '');
    if (raw.length != 6) {
      setState(() => _hexError = '请输入 6 位十六进制色值，例如 #FFFFFF');
      return;
    }
    final parsed = int.tryParse('FF$raw', radix: 16);
    if (parsed == null) {
      setState(() => _hexError = '无效的颜色格式');
      return;
    }
    final color = Color(parsed);
    final isDark = color.computeLuminance() < 0.42;
    final storage = CustomStorage.instance;
    await storage.setDarkMode(isDark);
    await storage.setSolidColorValue(parsed);
    await storage.setBgMode(CustomBgMode.solid);
    if (mounted) {
      setState(() => _hexError = null);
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

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448, maxHeight: 680),
          child: LiquidGlassSurface(
            strong: true,
            blur: 24,
            borderRadius: const BorderRadius.all(Radius.circular(26)),
            padding: const EdgeInsets.all(22),
            tokens: tokens,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeader(tokens),
                  const SizedBox(height: 18),
                  _SectionLabel(label: '明暗外观', tokens: tokens),
                  const SizedBox(height: 9),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _ChoicePill(
                          label: '浅色纯白',
                          icon: Icons.light_mode_outlined,
                          selected: !storage.isDarkMode,
                          tokens: tokens,
                          onTap: () => _selectDarkMode(false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ChoicePill(
                          label: '深色曜石',
                          icon: Icons.dark_mode_outlined,
                          selected: storage.isDarkMode,
                          tokens: tokens,
                          onTap: () => _selectDarkMode(true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _SectionLabel(label: '背景画布', tokens: tokens),
                  const SizedBox(height: 9),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _ChoicePill(
                          label: '纯色画布',
                          icon: Icons.crop_square_rounded,
                          selected: storage.bgMode == CustomBgMode.solid,
                          tokens: tokens,
                          onTap: () => storage.setBgMode(CustomBgMode.solid),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ChoicePill(
                          label: '微光氛围',
                          icon: Icons.flare_rounded,
                          selected: storage.bgMode == CustomBgMode.ambient,
                          tokens: tokens,
                          onTap: () => storage.setBgMode(CustomBgMode.ambient),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ChoicePill(
                          label: '本地壁纸',
                          icon: Icons.image_outlined,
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
                    _buildSolidPalette(storage, tokens),
                  if (storage.bgMode == CustomBgMode.ambient)
                    _buildAmbientPalette(storage, tokens),
                  if (storage.bgMode == CustomBgMode.wallpaper)
                    _buildWallpaperPicker(storage, tokens),
                  const SizedBox(height: 18),
                  _SectionLabel(label: '追番更新检测频率', tokens: tokens),
                  const SizedBox(height: 9),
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
                  const SizedBox(height: 16),
                  _buildToastToggle(storage, tokens),
                  const SizedBox(height: 18),
                  Divider(color: tokens.hairlineBorder, height: 1),
                  const SizedBox(height: 14),
                  LiquidDroplet(
                    hoverScaleX: 1.018,
                    hoverScaleY: 1.028,
                    onTap: _switchToClassicUi,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: tokens.quietSurface,
                        border: Border.all(color: tokens.hairlineBorder),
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
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: tokens.quietSurface,
            border: Border.all(color: tokens.hairlineBorder),
          ),
          child: Icon(
            Icons.palette_outlined,
            size: 19,
            color: tokens.textPrimary,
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
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Porcelain & Ink 定制画布与通知偏好',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (widget.onClose != null)
          LiquidDroplet(
            hoverScaleX: 1.06,
            hoverScaleY: 1.08,
            onTap: widget.onClose,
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
    );
  }

  Widget _buildSolidPalette(CustomStorage storage, LiquidGlassTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final swatch in _presetSwatches)
              LiquidDroplet(
                hoverScaleX: 1.03,
                hoverScaleY: 1.04,
                onTap: () => _applyPresetSwatch(swatch),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: storage.solidColorValue == swatch.colorValue
                        ? tokens.accentPrimary
                        : tokens.quietSurface,
                    border: Border.all(
                      color: storage.solidColorValue == swatch.colorValue
                          ? tokens.accentPrimary
                          : tokens.hairlineBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(swatch.colorValue),
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.18),
                            width: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        swatch.label,
                        style: TextStyle(
                          color: storage.solidColorValue == swatch.colorValue
                              ? (tokens.isDark
                                  ? const Color(0xFF111113)
                                  : Colors.white)
                              : tokens.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _hexController,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 12.5,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '自定义颜色 (#FFFFFF)',
                  hintStyle: TextStyle(color: tokens.textMuted, fontSize: 12),
                  filled: true,
                  fillColor: tokens.quietSurface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(color: tokens.hairlineBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(color: tokens.hairlineBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(color: tokens.accentPrimary),
                  ),
                ),
                onSubmitted: (_) => _applyCustomHex(),
              ),
            ),
            const SizedBox(width: 8),
            LiquidDroplet(
              onTap: _applyCustomHex,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9.5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: tokens.accentPrimary,
                ),
                child: Text(
                  '应用',
                  style: TextStyle(
                    color: tokens.isDark
                        ? const Color(0xFF111113)
                        : Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_hexError != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _hexError!,
            style: TextStyle(color: tokens.danger, fontSize: 11.5),
          ),
        ],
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
            for (final seed in _ambientSeeds)
              LiquidDroplet(
                hoverScaleX: 1.08,
                hoverScaleY: 1.10,
                onTap: () => storage.setAmbientSeedColor(seed),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: seed,
                    border: Border.all(
                      color: activeSeed.toARGB32() == seed.toARGB32()
                          ? tokens.textPrimary
                          : Colors.transparent,
                      width: 2.0,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '微光氛围模式在保持纯净画布的同时，在页面角落叠加极克制的画廊级柔光。',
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
        color: tokens.quietSurface,
        border: Border.all(color: tokens.hairlineBorder),
      ),
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 54,
              height: 38,
              child: hasFile
                  ? Image.file(File(path), fit: BoxFit.cover)
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.elevatedSurface,
                        border: Border.all(color: tokens.hairlineBorder),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.image_outlined,
                        size: 18,
                        color: tokens.textMuted,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              hasFile ? path : '尚未选择本地壁纸（默认显示纯净画纸）',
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
            LiquidDroplet(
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
          LiquidDroplet(
            enabled: !_pickingWallpaper,
            onTap: _pickingWallpaper ? null : _pickWallpaper,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: tokens.accentPrimary,
              ),
              child: Text(
                _pickingWallpaper ? '选择中...' : '选择图片',
                style: TextStyle(
                  color: tokens.isDark ? const Color(0xFF111113) : Colors.white,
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
        color: tokens.quietSurface,
        border: Border.all(color: tokens.hairlineBorder),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.notifications_none_rounded,
            size: 19,
            color: tokens.textPrimary,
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
                  '检测到在追番剧更新时推送桌面提醒',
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
                return tokens.isDark ? const Color(0xFF111113) : Colors.white;
              }
              return null;
            }),
            trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
              if (states.contains(WidgetState.selected)) {
                return tokens.accentPrimary;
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
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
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
    final activeFg = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return LiquidDroplet(
      hoverScaleX: 1.022,
      hoverScaleY: 1.032,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          color: selected ? tokens.accentPrimary : tokens.quietSurface,
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.hairlineBorder,
            width: 1.0,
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
                color: selected ? activeFg : tokens.textSecondary,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? activeFg : tokens.textSecondary,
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
  const _ColorSwatchOption(this.label, this.colorValue, this.isDark);

  final String label;
  final int colorValue;
  final bool isDark;
}
