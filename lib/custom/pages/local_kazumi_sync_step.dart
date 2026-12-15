import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_discovery.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_sync_service.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/pages/onboarding/onboarding_step_layout.dart';

/// Porcelain & Ink Onboarding step that discovers local vanilla Kazumi
/// installations (MSIX / Portable) and performs initial bidirectional sync.
class LocalKazumiSyncStep extends StatefulWidget {
  const LocalKazumiSyncStep({super.key});

  @override
  State<LocalKazumiSyncStep> createState() => _LocalKazumiSyncStepState();
}

class _LocalKazumiSyncStepState extends State<LocalKazumiSyncStep> {
  List<DetectedKazumiInstall> _candidates = const <DetectedKazumiInstall>[];
  String? _selectedDir;
  bool _scanning = true;
  bool _syncing = false;
  LocalSyncResult? _syncResult;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    unawaited(_scanInstalls());
  }

  Future<void> _scanInstalls() async {
    setState(() {
      _scanning = true;
      _errorText = null;
    });
    final found = await LocalKazumiDiscovery.scan();
    if (!mounted) return;
    final configured = LocalKazumiSyncService.instance.peerDataDir;
    setState(() {
      _candidates = found;
      _scanning = false;
      if (configured != null && configured.isNotEmpty) {
        _selectedDir = configured;
      } else if (found.isNotEmpty) {
        _selectedDir = found.first.dataDir;
      }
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
        _errorText = '所选目录未包含有效的 Kazumi hive 数据文件夹，或与当前独立数据目录重复。';
      });
      return;
    }

    final inspected = await LocalKazumiDiscovery.inspectDirectory(
      normalized,
      kind: 'custom',
      displayLabel: '手动选择的 Kazumi 目录',
    );
    if (!mounted) return;
    setState(() {
      _errorText = null;
      _selectedDir = normalized;
      if (inspected != null &&
          !_candidates.any(
            (c) => c.dataDir.toLowerCase() == inspected.dataDir.toLowerCase(),
          )) {
        _candidates = <DetectedKazumiInstall>[inspected, ..._candidates];
      }
    });
  }

  Future<void> _syncAndEnable() async {
    final targetDir = _selectedDir;
    if (targetDir == null || targetDir.isEmpty || _syncing) return;

    setState(() {
      _syncing = true;
      _errorText = null;
    });

    await LocalKazumiSyncService.instance.configure(
      peerDir: targetDir,
      enabled: true,
    );
    final result = await LocalKazumiSyncService.instance.syncNow();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _syncResult = result;
      if (!result.success) {
        _errorText = result.summary;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;

    return OnboardingStepLayout(
      leading: const OnboardingStepIcon(icon: Icons.sync_alt_rounded),
      title: '同步本机 Kazumi',
      subtitle:
          '独立存储、互不干扰。自动发现本机原版 Kazumi 并开启持续双向同步（追番、观看历史、规则源、缓存目录与非外观设置；外观与主题保持独立）。',
      child: EditorialCard(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        padding: const EdgeInsets.all(22),
        hoverLift: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  '本机发现的原版 Kazumi',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                LiquidDroplet(
                  enabled: !_scanning && !_syncing,
                  onTap: _scanInstalls,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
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
                          Icons.refresh_rounded,
                          size: 14,
                          color: tokens.textPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '重新扫描',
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
                const SizedBox(width: 8),
                LiquidDroplet(
                  enabled: !_syncing,
                  onTap: _pickManualDirectory,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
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
                          Icons.folder_open_rounded,
                          size: 14,
                          color: tokens.textPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '手动选择目录',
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
            const SizedBox(height: 16),
            if (_scanning)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: DawnOrbitLoader(size: 34)),
              )
            else if (_candidates.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: tokens.quietSurface,
                  border: Border.all(color: tokens.hairlineBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '未自动检测到本机其他 Kazumi 安装',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '如果你在其他目录存放了 Kazumi 数据，可点击右上角「手动选择目录」；或直接点击右下角「继续」跳过，稍后随时可在设置中配置。',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              )
            else
              Column(
                children: <Widget>[
                  for (int i = 0; i < _candidates.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 10),
                    _buildCandidateTile(_candidates[i], tokens),
                  ],
                ],
              ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: tokens.accentEditorial.withValues(alpha: 0.08),
                  border: Border.all(
                    color: tokens.accentEditorial.withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    color: tokens.accentEditorial,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            if (_syncResult != null && _syncResult!.success) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: tokens.success.withValues(alpha: 0.09),
                  border: Border.all(
                    color: tokens.success.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: tokens.success,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _syncResult!.summary,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 12.5,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_selectedDir != null) ...<Widget>[
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  LiquidDroplet(
                    enabled: !_syncing,
                    onTap: _syncAndEnable,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: tokens.accentPrimary,
                      ),
                      child: _syncing
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                DawnOrbitLoader(size: 16, color: onPrimary),
                                const SizedBox(width: 8),
                                Text(
                                  '正在执行首次双向同步…',
                                  style: TextStyle(
                                    color: onPrimary,
                                    fontSize: 13,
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
                                  size: 17,
                                  color: onPrimary,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  _syncResult?.success == true
                                      ? '再次同步'
                                      : '同步并开启持续双向同步',
                                  style: TextStyle(
                                    color: onPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '同步完成后可直接点击右下角「继续」',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCandidateTile(
    DetectedKazumiInstall candidate,
    LiquidGlassTokens tokens,
  ) {
    final selected =
        _selectedDir?.toLowerCase() == candidate.dataDir.toLowerCase();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _syncing
          ? null
          : () => setState(() => _selectedDir = candidate.dataDir),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected ? tokens.elevatedSurface : tokens.quietSurface,
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.hairlineBorder,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 19,
              color: selected ? tokens.accentPrimary : tokens.textMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        candidate.displayLabel,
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
                          '${candidate.pluginCount} 个规则',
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
                    candidate.dataDir,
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
          ],
        ),
      ),
    );
  }
}
