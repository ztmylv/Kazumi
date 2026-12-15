import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/bean/settings/settings_detail_scaffold.dart';
import 'package:kazumi/custom/custom_update_config.dart';
import 'package:kazumi/custom/features/upstream_update/local_vanilla_kazumi_updater.dart';
import 'package:kazumi/custom/features/upstream_update/upstream_kazumi_update_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/services/update/auto_updater.dart';
import 'package:kazumi/services/update/update_download_source.dart';
import 'package:kazumi/utils/date_time.dart';
import 'package:url_launcher/url_launcher.dart';

/// Porcelain & Ink update settings page (`/settings/update`) supporting:
/// - Startup auto-update & rule update preferences
/// - Real-time upstream `Predidit/Kazumi` kernel release tracking
/// - Synchronized one-click updates for Kazumi Studio and local vanilla Kazumi
class CustomUpdateSettingsPage extends StatefulWidget {
  const CustomUpdateSettingsPage({
    super.key,
    this.service,
    this.autoCheckOnMount = true,
  });

  final UpstreamKazumiUpdateService? service;
  final bool autoCheckOnMount;

  @override
  State<CustomUpdateSettingsPage> createState() =>
      _CustomUpdateSettingsPageState();
}

class _CustomUpdateSettingsPageState extends State<CustomUpdateSettingsPage> {
  late final UpstreamKazumiUpdateService _service =
      widget.service ?? UpstreamKazumiUpdateService.instance;

  bool _autoUpdate = GStorage.getSetting(SettingsKeys.autoUpdate);
  bool _pluginUpdate =
      GStorage.getSetting(SettingsKeys.checkPluginUpdateOnStartup);
  UpdateDownloadSource _source = UpdateDownloadSource.mirror;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _service.markUpdatesSeen();
    if (widget.autoCheckOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_service.checkNow(notifyOnNew: false));
      });
    }
  }

  Future<void> _handleCheckAll() async {
    setState(() {
      _statusMessage = null;
      _statusIsError = false;
    });
    final ok = await _service.checkNow(notifyOnNew: false);
    if (!mounted) return;
    setState(() {
      if (!ok && _service.lastError != null) {
        _statusMessage = _service.lastError;
        _statusIsError = true;
      } else {
        _statusMessage = '已获取最新原版 Kazumi 与 Kazumi Studio 版本信息。';
        _statusIsError = false;
      }
    });
  }

  Future<void> _handlePickManualDir() async {
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择原版 Kazumi 程序目录（包含 kazumi.exe）',
    );
    if (picked == null || picked.trim().isEmpty || !mounted) return;

    final validated = await LocalVanillaKazumiDiscovery.validatePortableDir(
      picked,
    );
    if (!mounted) return;
    if (validated == null) {
      setState(() {
        _statusMessage =
            '所选目录不是有效的原版 Kazumi 便携版目录（需包含 kazumi.exe 且不能为 Kazumi Studio 目录）。';
        _statusIsError = true;
      });
      return;
    }

    await _service.linkVanillaApp(validated);
    if (!mounted) return;
    setState(() {
      _statusMessage = '已关联原版 Kazumi：${validated.installDir}';
      _statusIsError = false;
    });
  }

  Future<void> _handleUpdateVanillaOnly({bool closeIfRunning = false}) async {
    setState(() {
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await _service.updateLinkedVanillaApp(
        source: _source,
        closeIfRunning: closeIfRunning,
      );
      if (!mounted) return;
      setState(() {
        _statusMessage =
            '本机原版 Kazumi 已更新至 ${_service.latestUpstreamRelease?.version ?? '最新版本'}。';
        _statusIsError = false;
      });
    } on VanillaKazumiUpdateException catch (e) {
      if (!mounted) return;
      if (e.isRunningProcess && !closeIfRunning) {
        final shouldClose = await _confirmCloseRunningVanilla();
        if (shouldClose && mounted) {
          await _handleUpdateVanillaOnly(closeIfRunning: true);
        }
        return;
      }
      setState(() {
        _statusMessage = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '更新本机原版 Kazumi 失败：$e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _handleSyncUpdateAll({bool closeIfRunning = false}) async {
    setState(() {
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      final result = await _service.syncUpdateAll(
        source: _source,
        closeVanillaIfRunning: closeIfRunning,
      );
      if (!mounted) return;
      if (!result.vanillaUpdated && !result.studioTriggered) {
        setState(() {
          _statusMessage = 'Studio 与已关联的原版 Kazumi 均为最新版本。';
          _statusIsError = false;
        });
      } else if (result.vanillaUpdated && !result.studioTriggered) {
        setState(() {
          _statusMessage =
              '本机原版 Kazumi 已同步更新至 ${_service.latestUpstreamRelease?.version ?? '最新版本'}。';
          _statusIsError = false;
        });
      } else if (result.studioTriggered) {
        setState(() {
          _statusMessage = '已启动 Kazumi Studio 更新流程。';
          _statusIsError = false;
        });
      }
    } on VanillaKazumiUpdateException catch (e) {
      if (!mounted) return;
      if (e.isRunningProcess && !closeIfRunning) {
        final shouldClose = await _confirmCloseRunningVanilla();
        if (shouldClose && mounted) {
          await _handleSyncUpdateAll(closeIfRunning: true);
        }
        return;
      }
      setState(() {
        _statusMessage = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '同步更新失败：$e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _handleUpdateStudioOnly() async {
    final studio = _service.latestStudioRelease;
    if (studio == null) return;
    await AutoUpdater().startUpdateWithChoice(
      studio,
      studio.recommendedInstallationType,
      _source,
    );
  }

  Future<bool> _confirmCloseRunningVanilla() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('原版 Kazumi 正在运行'),
        content: const Text(
          '检测到本机原版 Kazumi 当前正在运行，文件被占用时无法替换更新。是否自动关闭原版 Kazumi 并继续更新？',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('关闭原版并继续更新'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  static String _formatCheckedAt(DateTime? time) {
    if (time == null) return '尚未检查';
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return SettingsDetailScaffold(
      title: const Text('更新设置'),
      body: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final upstream = _service.latestUpstreamRelease;
          final studio = _service.latestStudioRelease;
          final linked = _service.linkedVanillaApp;
          final busy = _service.isChecking || _service.isUpdatingVanilla;
          final canSyncAll = !busy &&
              (_service.hasNewerStudioRelease ||
                  (_service.syncVanillaAppEnabled &&
                      _service.hasNewerVanillaAppUpdate));

          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
            children: <Widget>[
              // 1. Upstream Kernel & Companion Sync Card
              StaggeredReveal(
                index: 0,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: tokens.quietSurface,
                              border: Border.all(color: tokens.hairlineBorder),
                            ),
                            child: Icon(
                              Icons.system_update_alt_rounded,
                              size: 20,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '原版 Kazumi 内核实时追踪与同步更新',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '实时监控上游 Predidit/Kazumi 发布；可一键同步更新 Studio 本体与本机原版 Kazumi。',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: tokens.quietSurface,
                          border: Border.all(color: tokens.hairlineBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _VersionSummaryRow(
                              label: '当前 Studio / 内核',
                              value:
                                  '${_service.currentStudioVersion}（内核 ${_service.currentKernelVersion}）',
                              tokens: tokens,
                            ),
                            const SizedBox(height: 8),
                            _VersionSummaryRow(
                              label: '最新 Studio 发布',
                              value: studio == null
                                  ? '未检测'
                                  : (_service.hasNewerStudioRelease
                                      ? '${studio.version}（可更新）'
                                      : '${studio.version}（已是最新）'),
                              highlight: _service.hasNewerStudioRelease,
                              tokens: tokens,
                            ),
                            const SizedBox(height: 8),
                            _VersionSummaryRow(
                              label: '上游原版 Kazumi',
                              value: upstream == null
                                  ? '未检测'
                                  : '${upstream.version}'
                                      '${upstream.publishedAt.isNotEmpty ? ' · ${formatDate(upstream.publishedAt)}' : ''}'
                                      '${_service.hasNewerUpstreamKernel ? '（有新内核）' : '（内核已同步）'}',
                              highlight: _service.hasNewerUpstreamKernel,
                              tokens: tokens,
                            ),
                            const SizedBox(height: 8),
                            _VersionSummaryRow(
                              label: '本机原版应用程序',
                              value: linked == null
                                  ? '尚未关联（可在下方扫描或手动选取）'
                                  : '${linked.installedVersion ?? '未知版本'} · ${linked.installDir}'
                                      '${_service.hasNewerVanillaAppUpdate ? '（可更新）' : ''}',
                              highlight: _service.hasNewerVanillaAppUpdate,
                              tokens: tokens,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '上次检查：${_formatCheckedAt(_service.lastCheckedAt)}',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_service.hasNewerUpstreamKernel &&
                          !_service.studioReleaseIncludesLatestKernel) ...<Widget>[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: tokens.warning.withValues(alpha: 0.10),
                            border: Border.all(
                              color: tokens.warning.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.sync_rounded,
                                size: 17,
                                color: tokens.warning,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '上游已发布 ${upstream?.version} 新内核；GitHub Actions 将自动拉取上游并打包新 Studio 版本，本机原版可先直接同步更新。',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _SwitchRow(
                        title: '实时接收原版 Kazumi 更新通知',
                        subtitle: '后台周期检测上游新版本并弹出应用内及系统通知',
                        value: _service.upstreamWatchEnabled,
                        tokens: tokens,
                        onChanged: (val) =>
                            unawaited(_service.setUpstreamWatchEnabled(val)),
                      ),
                      Divider(
                        height: 16,
                        thickness: 1,
                        color: tokens.hairlineBorder,
                      ),
                      _SwitchRow(
                        title: '在 Studio 更新时同步更新本机原版 Kazumi',
                        subtitle: '一键同步更新时自动下载校验官方原版并更新本机原版程序',
                        value: _service.syncVanillaAppEnabled,
                        tokens: tokens,
                        onChanged: (val) =>
                            unawaited(_service.setSyncVanillaAppEnabled(val)),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Text(
                            '下载源',
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          for (final src in UpdateDownloadSource.values) ...<Widget>[
                            _SourceChip(
                              label: src.label,
                              selected: _source == src,
                              tokens: tokens,
                              onPrimary: onPrimary,
                              onTap: () => setState(() => _source = src),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                      if (_service.isUpdatingVanilla) ...<Widget>[
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: _service.vanillaUpdateProgress > 0
                                ? _service.vanillaUpdateProgress
                                : null,
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _service.vanillaUpdateStage.isNotEmpty
                              ? _service.vanillaUpdateStage
                              : '正在更新本机原版 Kazumi…',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (_statusMessage != null) ...<Widget>[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: (_statusIsError
                                    ? tokens.accentEditorial
                                    : tokens.success)
                                .withValues(alpha: 0.10),
                            border: Border.all(
                              color: (_statusIsError
                                      ? tokens.accentEditorial
                                      : tokens.success)
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              color: _statusIsError
                                  ? tokens.accentEditorial
                                  : tokens.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _ActionPill(
                            icon: Icons.refresh_rounded,
                            label: _service.isChecking ? '检查中…' : '立即检查全部更新',
                            enabled: !busy,
                            primary: !canSyncAll,
                            loading: _service.isChecking,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: _handleCheckAll,
                          ),
                          if (canSyncAll)
                            _ActionPill(
                              icon: Icons.sync_rounded,
                              label: '一键同步更新（Studio + 原版）',
                              enabled: !busy,
                              primary: true,
                              tokens: tokens,
                              onPrimary: onPrimary,
                              onTap: _handleSyncUpdateAll,
                            ),
                          if (linked != null && upstream != null)
                            _ActionPill(
                              icon: Icons.system_update_rounded,
                              label: '更新本机原版 Kazumi',
                              enabled: !busy,
                              primary: false,
                              tokens: tokens,
                              onPrimary: onPrimary,
                              onTap: _handleUpdateVanillaOnly,
                            ),
                          if (_service.hasNewerStudioRelease)
                            _ActionPill(
                              icon: Icons.download_rounded,
                              label: '仅更新 Studio 本体',
                              enabled: !busy,
                              primary: false,
                              tokens: tokens,
                              onPrimary: onPrimary,
                              onTap: _handleUpdateStudioOnly,
                            ),
                          _ActionPill(
                            icon: Icons.open_in_new_rounded,
                            label: '查看原版更新日志',
                            enabled: true,
                            primary: false,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: () {
                              final url = upstream?.releaseNotes.isNotEmpty == true
                                  ? upstream!.releaseNotes
                                  : upstreamReleasesPageUrl;
                              unawaited(
                                launchUrl(
                                  Uri.parse(url),
                                  mode: LaunchMode.externalApplication,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Discovered Local Vanilla Kazumi Installations Card
              StaggeredReveal(
                index: 1,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '本机原版 Kazumi 应用程序',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _ActionPill(
                            icon: Icons.radar_rounded,
                            label: '重新扫描',
                            enabled: !busy,
                            primary: false,
                            compact: true,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: () => unawaited(
                              _service.scanLocalVanillaApps(autoLinkFirst: false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _ActionPill(
                            icon: Icons.folder_open_rounded,
                            label: '手动选择原版程序目录（含 kazumi.exe）',
                            enabled: !busy,
                            primary: false,
                            compact: true,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: _handlePickManualDir,
                          ),
                          if (linked != null)
                            _ActionPill(
                              icon: Icons.link_off_rounded,
                              label: '取消关联',
                              enabled: !busy,
                              primary: false,
                              compact: true,
                              tokens: tokens,
                              onPrimary: onPrimary,
                              onTap: () => unawaited(_service.unlinkVanillaApp()),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_service.detectedVanillaApps.isEmpty && linked == null)
                        Text(
                          '暂未自动检测到本机原版 Kazumi 程序，可点击上方「手动选择原版程序目录（含 kazumi.exe）」。',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 12.5,
                          ),
                        )
                      else
                        Column(
                          children: <Widget>[
                            for (final app in <LocalVanillaKazumiApp>[
                              ..._service.detectedVanillaApps,
                              if (linked != null &&
                                  !_service.detectedVanillaApps.any(
                                    (a) =>
                                        a.installDir.toLowerCase() ==
                                        linked.installDir.toLowerCase(),
                                  ))
                                linked,
                            ]) ...<Widget>[
                              _DetectedAppRow(
                                app: app,
                                isLinked: linked != null &&
                                    linked.installDir.toLowerCase() ==
                                        app.installDir.toLowerCase(),
                                busy: busy,
                                tokens: tokens,
                                onPrimary: onPrimary,
                                onLink: () =>
                                    unawaited(_service.linkVanillaApp(app)),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 3. Startup Checks Card (mirrors upstream UpdateSettingsPage)
              StaggeredReveal(
                index: 2,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '启动时检查更新',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SwitchRow(
                        title: '应用更新',
                        subtitle: '启动时自动检查 Kazumi Studio 新版本',
                        value: _autoUpdate,
                        tokens: tokens,
                        onChanged: (value) {
                          setState(() => _autoUpdate = value);
                          GStorage.putSetting(SettingsKeys.autoUpdate, value);
                        },
                      ),
                      Divider(
                        height: 16,
                        thickness: 1,
                        color: tokens.hairlineBorder,
                      ),
                      _SwitchRow(
                        title: '规则更新',
                        subtitle: '启动时自动检查番剧解析规则更新',
                        value: _pluginUpdate,
                        tokens: tokens,
                        onChanged: (value) {
                          setState(() => _pluginUpdate = value);
                          GStorage.putSetting(
                            SettingsKeys.checkPluginUpdateOnStartup,
                            value,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VersionSummaryRow extends StatelessWidget {
  const _VersionSummaryRow({
    required this.label,
    required this.value,
    required this.tokens,
    this.highlight = false,
  });

  final String label;
  final String value;
  final LiquidGlassTokens tokens;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: highlight ? tokens.accentEditorial : tokens.textPrimary,
              fontSize: 12.5,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.tokens,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final LiquidGlassTokens tokens;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onPrimary,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final LiquidGlassTokens tokens;
  final Color onPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidDroplet(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected ? tokens.accentPrimary : tokens.quietSurface,
          border: selected ? null : Border.all(color: tokens.hairlineBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? onPrimary : tokens.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.primary,
    required this.tokens,
    required this.onPrimary,
    required this.onTap,
    this.loading = false,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final bool primary;
  final LiquidGlassTokens tokens;
  final Color onPrimary;
  final VoidCallback onTap;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fg = primary
        ? (enabled ? onPrimary : tokens.textMuted)
        : (enabled ? tokens.textPrimary : tokens.textMuted);
    final bg = primary
        ? (enabled ? tokens.accentPrimary : tokens.quietSurface)
        : tokens.quietSurface;

    return LiquidDroplet(
      enabled: enabled,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: compact ? 7 : 10,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: bg,
          border: primary ? null : Border.all(color: tokens.hairlineBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (loading)
              DawnOrbitLoader(size: 14, color: fg)
            else
              Icon(icon, size: compact ? 14 : 16, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: compact ? 12 : 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectedAppRow extends StatelessWidget {
  const _DetectedAppRow({
    required this.app,
    required this.isLinked,
    required this.busy,
    required this.tokens,
    required this.onPrimary,
    required this.onLink,
  });

  final LocalVanillaKazumiApp app;
  final bool isLinked;
  final bool busy;
  final LiquidGlassTokens tokens;
  final Color onPrimary;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tokens.quietSurface,
        border: Border.all(
          color: isLinked ? tokens.accentPrimary : tokens.hairlineBorder,
          width: isLinked ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      app.displayLabel,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: tokens.success.withValues(alpha: 0.12),
                      ),
                      child: Text(
                        app.installedVersion != null
                            ? 'v${app.installedVersion}'
                            : '版本未知',
                        style: TextStyle(
                          color: tokens.success,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  app.installDir,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          LiquidDroplet(
            enabled: !busy && !isLinked,
            onTap: onLink,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: isLinked ? tokens.elevatedSurface : tokens.accentPrimary,
                border:
                    isLinked ? Border.all(color: tokens.hairlineBorder) : null,
              ),
              child: Text(
                isLinked ? '已关联' : '关联',
                style: TextStyle(
                  color: isLinked ? tokens.textPrimary : onPrimary,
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
