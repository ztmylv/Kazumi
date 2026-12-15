import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/bean/settings/settings_detail_scaffold.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_discovery.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_sync_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';

/// Porcelain & Ink Settings sub-page (`/settings/local-sync`) for managing
/// standalone local bidirectional synchronization with vanilla Kazumi.
class CustomLocalSyncPage extends StatefulWidget {
  const CustomLocalSyncPage({super.key});

  @override
  State<CustomLocalSyncPage> createState() => _CustomLocalSyncPageState();
}

class _CustomLocalSyncPageState extends State<CustomLocalSyncPage> {
  List<DetectedKazumiInstall> _candidates = const <DetectedKazumiInstall>[];
  bool _scanning = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    unawaited(_scanInstalls());
  }

  Future<void> _scanInstalls() async {
    setState(() {
      _scanning = true;
      _statusError = null;
    });
    final found = await LocalKazumiDiscovery.scan();
    if (!mounted) return;
    setState(() {
      _candidates = found;
      _scanning = false;
    });
  }

  Future<void> _pickManualDirectory() async {
    final picked = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择原版 Kazumi 数据目录（包含 hive 文件夹）',
    );
    if (picked == null || picked.trim().isEmpty || !mounted) return;

    final normalized = await LocalKazumiDiscovery.normalizeCandidateDir(picked);
    if (!mounted) return;
    if (normalized == null) {
      setState(() {
        _statusError = '所选目录不包含有效的 hive 数据文件夹，或与当前独立数据目录重复。';
      });
      return;
    }

    setState(() => _statusError = null);
    await LocalKazumiSyncService.instance.configure(
      peerDir: normalized,
      enabled: true,
    );
    await LocalKazumiSyncService.instance.syncNow();
  }

  Future<void> _linkCandidate(DetectedKazumiInstall install) async {
    setState(() => _statusError = null);
    await LocalKazumiSyncService.instance.configure(
      peerDir: install.dataDir,
      enabled: true,
    );
    await LocalKazumiSyncService.instance.syncNow();
  }

  static String _formatTime(DateTime? time) {
    if (time == null) return '尚未同步';
    final y = time.year.toString().padLeft(4, '0');
    final m = time.month.toString().padLeft(2, '0');
    final d = time.day.toString().padLeft(2, '0');
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return SettingsDetailScaffold(
      title: const Text('本机 Kazumi 同步'),
      body: ListenableBuilder(
        listenable: LocalKazumiSyncService.instance,
        builder: (context, _) {
          final service = LocalKazumiSyncService.instance;
          final peerDir = service.peerDataDir;
          final enabled = service.isEnabled;
          final syncing = service.isSyncing;
          final result = service.lastResult;

          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
            children: <Widget>[
              // Status & primary actions card.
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
                              Icons.sync_alt_rounded,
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
                                  '与本机原版 Kazumi 双向同步',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '同步追番、观看历史、规则源、缓存目录、弹幕屏蔽与非外观设置；主题与 UI 配置独立互不覆盖。',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: enabled && peerDir != null,
                            onChanged: peerDir == null
                                ? null
                                : (val) => unawaited(service.setEnabled(val)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: tokens.quietSurface,
                          border: Border.all(color: tokens.hairlineBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '当前关联的原版数据目录',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              peerDir ?? '尚未关联（请在下方选择扫描结果或手动选取目录）',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '上次同步：${_formatTime(service.lastSyncTime)}',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              service.lastSummary,
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (service.peerLockedOnLastSync) ...<Widget>[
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
                                Icons.lock_clock_rounded,
                                size: 17,
                                color: tokens.warning,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '检测到原版 Kazumi 正在运行并占用数据库锁：已安全拉取原版最新数据，回写将在原版 Kazumi 关闭后自动完成。',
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
                      if (result != null && result.success) ...<Widget>[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            _SyncMetricChip(
                              label: '追番 ${result.syncedCollects}',
                              tokens: tokens,
                            ),
                            _SyncMetricChip(
                              label: '历史 ${result.syncedHistories}',
                              tokens: tokens,
                            ),
                            _SyncMetricChip(
                              label: '规则 ${result.syncedPlugins}',
                              tokens: tokens,
                            ),
                            _SyncMetricChip(
                              label: '缓存 ${result.syncedDownloads}',
                              tokens: tokens,
                            ),
                            _SyncMetricChip(
                              label: '非 UI 设置 ${result.syncedSettings}',
                              tokens: tokens,
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          LiquidDroplet(
                            enabled: peerDir != null && !syncing,
                            onTap: () => unawaited(service.syncNow()),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: peerDir == null
                                    ? tokens.quietSurface
                                    : tokens.accentPrimary,
                              ),
                              child: syncing
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        DawnOrbitLoader(
                                          size: 15,
                                          color: onPrimary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '同步中…',
                                          style: TextStyle(
                                            color: onPrimary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Icon(
                                          Icons.sync_rounded,
                                          size: 16,
                                          color: peerDir == null
                                              ? tokens.textMuted
                                              : onPrimary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '立即双向同步',
                                          style: TextStyle(
                                            color: peerDir == null
                                                ? tokens.textMuted
                                                : onPrimary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          LiquidDroplet(
                            enabled: !syncing,
                            onTap: _pickManualDirectory,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: tokens.quietSurface,
                                border: Border.all(color: tokens.hairlineBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.folder_open_rounded,
                                    size: 15,
                                    color: tokens.textPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '手动选择目录',
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (peerDir != null)
                            LiquidDroplet(
                              enabled: !syncing,
                              onTap: () => unawaited(service.unlinkPeer()),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: tokens.quietSurface,
                                  border: Border.all(
                                    color: tokens.hairlineBorder,
                                  ),
                                ),
                                child: Text(
                                  '取消关联',
                                  style: TextStyle(
                                    color: tokens.accentEditorial,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_statusError != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: tokens.accentEditorial.withValues(alpha: 0.08),
                    border: Border.all(
                      color: tokens.accentEditorial.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    _statusError!,
                    style: TextStyle(
                      color: tokens.accentEditorial,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              // Discovered installations section.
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
                          Text(
                            '已发现的本机 Kazumi 安装',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          LiquidDroplet(
                            enabled: !_scanning && !syncing,
                            onTap: _scanInstalls,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: tokens.quietSurface,
                                border: Border.all(color: tokens.hairlineBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.radar_rounded,
                                    size: 14,
                                    color: tokens.textPrimary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '重新扫描本机 Kazumi',
                                    style: TextStyle(
                                      color: tokens.textPrimary,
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
                      const SizedBox(height: 14),
                      if (_scanning)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(child: DawnOrbitLoader(size: 30)),
                        )
                      else if (_candidates.isEmpty)
                        Text(
                          '未在默认 MSIX 或便携版路径下检测到其他 Kazumi 数据目录，可使用上方「手动选择目录」。',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 12.5,
                          ),
                        )
                      else
                        Column(
                          children: <Widget>[
                            for (int i = 0; i < _candidates.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 10),
                              _buildDetectedRow(
                                _candidates[i],
                                linked: peerDir?.toLowerCase() ==
                                    _candidates[i].dataDir.toLowerCase(),
                                syncing: syncing,
                                tokens: tokens,
                                onPrimary: onPrimary,
                              ),
                            ],
                          ],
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

  Widget _buildDetectedRow(
    DetectedKazumiInstall install, {
    required bool linked,
    required bool syncing,
    required LiquidGlassTokens tokens,
    required Color onPrimary,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tokens.quietSurface,
        border: Border.all(
          color: linked ? tokens.accentPrimary : tokens.hairlineBorder,
          width: linked ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      install.displayLabel,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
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
                        '${install.pluginCount} 个规则',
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
                  install.dataDir,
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
            enabled: !syncing,
            onTap: () => unawaited(_linkCandidate(install)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: linked ? tokens.elevatedSurface : tokens.accentPrimary,
                border:
                    linked ? Border.all(color: tokens.hairlineBorder) : null,
              ),
              child: Text(
                linked ? '已关联' : '关联并同步',
                style: TextStyle(
                  color: linked ? tokens.textPrimary : onPrimary,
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

class _SyncMetricChip extends StatelessWidget {
  const _SyncMetricChip({
    required this.label,
    required this.tokens,
  });

  final String label;
  final LiquidGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: tokens.quietSurface,
        border: Border.all(color: tokens.hairlineBorder),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
