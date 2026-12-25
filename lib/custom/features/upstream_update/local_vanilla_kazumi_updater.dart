import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:kazumi/custom/custom_app_identity.dart';
import 'package:kazumi/custom/custom_update_config.dart';
import 'package:kazumi/custom/features/update_notifier/windows_toast_service.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/update/auto_updater.dart';
import 'package:kazumi/services/update/update_download_source.dart';
import 'package:kazumi/services/update/update_downloader.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Installation format of a locally detected vanilla Kazumi application.
enum VanillaKazumiInstallKind {
  portable,
  msix,
}

/// Metadata describing a locally installed vanilla Kazumi application.
@immutable
class LocalVanillaKazumiApp {
  const LocalVanillaKazumiApp({
    required this.kind,
    required this.installDir,
    required this.executablePath,
    required this.displayLabel,
    this.installedVersion,
  });

  final VanillaKazumiInstallKind kind;
  final String installDir;
  final String executablePath;
  final String? installedVersion;
  final String displayLabel;

  bool get isPortable => kind == VanillaKazumiInstallKind.portable;
  bool get isMsix => kind == VanillaKazumiInstallKind.msix;

  LocalVanillaKazumiApp copyWith({
    VanillaKazumiInstallKind? kind,
    String? installDir,
    String? executablePath,
    String? installedVersion,
    String? displayLabel,
  }) {
    return LocalVanillaKazumiApp(
      kind: kind ?? this.kind,
      installDir: installDir ?? this.installDir,
      executablePath: executablePath ?? this.executablePath,
      installedVersion: installedVersion ?? this.installedVersion,
      displayLabel: displayLabel ?? this.displayLabel,
    );
  }
}

/// Typed exception thrown when updating the local vanilla Kazumi app fails.
class VanillaKazumiUpdateException implements Exception {
  const VanillaKazumiUpdateException(
    this.message, {
    this.isRunningProcess = false,
  });

  final String message;
  final bool isRunningProcess;

  @override
  String toString() => message;
}

/// Discovers local vanilla Kazumi Windows installations (Portable & MSIX)
/// while strictly excluding Kazumi Studio's own installation directory.
class LocalVanillaKazumiDiscovery {
  LocalVanillaKazumiDiscovery._();

  static const String _vanillaExeName = 'kazumi.exe';
  static const Duration _psTimeout = Duration(seconds: 8);

  /// Normalizes a version read from Windows PE `VersionInfo` or Appx metadata
  /// (e.g. `2.5.0.0` -> `2.5.0`, `v2.5.0+1` -> `2.5.0`).
  @visibleForTesting
  static String? normalizeVersionString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final segments = parseVersionSegments(raw);
    if (segments.every((s) => s == 0)) return null;
    final trimmed = List<int>.from(segments);
    while (trimmed.length > 3 && trimmed.last == 0) {
      trimmed.removeLast();
    }
    return trimmed.join('.');
  }

  /// Validates [dirPath] as a standalone vanilla Kazumi Portable directory.
  ///
  /// Rejects Kazumi Studio's own executable directory, any directory containing
  /// `kazumi_studio.exe`, and directories lacking `kazumi.exe` + Flutter runtime.
  static Future<LocalVanillaKazumiApp?> validatePortableDir(
    String dirPath, {
    String? selfExeDirOverride,
    Future<String?> Function(String exePath)? readVersionOverride,
  }) async {
    final trimmed = dirPath.trim();
    if (trimmed.isEmpty) return null;

    var normalized = p.normalize(trimmed);
    if (File(normalized).existsSync() &&
        p.basename(normalized).toLowerCase() == _vanillaExeName) {
      normalized = p.dirname(normalized);
    }

    final selfDir = _normalizePathKey(
      selfExeDirOverride ?? p.dirname(Platform.resolvedExecutable),
    );
    final candidateKey = _normalizePathKey(normalized);
    if (candidateKey == null || candidateKey == selfDir) {
      return null;
    }

    final studioExe = File(p.join(normalized, CustomAppIdentity.windowsExeName));
    if (await studioExe.exists()) {
      return null;
    }

    final vanillaExe = File(p.join(normalized, _vanillaExeName));
    if (!await vanillaExe.exists()) {
      return null;
    }

    final flutterDll = File(p.join(normalized, 'flutter_windows.dll'));
    final appSo = File(p.join(normalized, 'data', 'app.so'));
    if (!await flutterDll.exists() && !await appSo.exists()) {
      return null;
    }

    final version = readVersionOverride != null
        ? normalizeVersionString(await readVersionOverride(vanillaExe.path))
        : await readExeVersion(vanillaExe.path);

    return LocalVanillaKazumiApp(
      kind: VanillaKazumiInstallKind.portable,
      installDir: normalized,
      executablePath: vanillaExe.path,
      installedVersion: version,
      displayLabel: '原版 Kazumi (便携版)',
    );
  }

  /// Scans Windows shortcuts, running processes, sibling folders, and MSIX
  /// Appx packages for vanilla Kazumi installations.
  static Future<List<LocalVanillaKazumiApp>> scan({
    String? selfExeDirOverride,
    List<String>? extraCandidateDirs,
  }) async {
    if (!Platform.isWindows &&
        (extraCandidateDirs == null || extraCandidateDirs.isEmpty)) {
      return const <LocalVanillaKazumiApp>[];
    }

    final results = <LocalVanillaKazumiApp>[];
    final seenDirs = <String>{};
    final portableCandidates = <String>[
      ...?extraCandidateDirs,
    ];

    final selfDir =
        selfExeDirOverride ?? p.dirname(Platform.resolvedExecutable);
    final selfParent = Directory(p.dirname(selfDir));
    if (await selfParent.exists()) {
      try {
        await for (final entity in selfParent.list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = p.basename(entity.path).toLowerCase();
          if (name.contains('kazumi')) {
            portableCandidates.add(entity.path);
          }
        }
      } catch (_) {}
    }

    if (Platform.isWindows) {
      final psResult = await _queryWindowsInstalls();
      portableCandidates.addAll(psResult.portableDirs);
      for (final msix in psResult.msixInstalls) {
        final key = _normalizePathKey(msix.installDir);
        if (key != null && seenDirs.add(key)) {
          results.add(msix);
        }
      }
    }

    for (final candidate in portableCandidates) {
      final key = _normalizePathKey(candidate);
      if (key == null || seenDirs.contains(key)) continue;
      final validated = await validatePortableDir(
        candidate,
        selfExeDirOverride: selfExeDirOverride,
      );
      if (validated != null && seenDirs.add(_normalizePathKey(validated.installDir)!)) {
        results.add(validated);
      }
    }

    return results;
  }

  /// Reads the file/product version embedded in [exePath] via PowerShell.
  static Future<String?> readExeVersion(String exePath) async {
    if (!Platform.isWindows) return null;
    try {
      final escaped = exePath.replaceAll("'", "''");
      final script = '''
\$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new(\$false)
\$v = (Get-Item -LiteralPath '$escaped').VersionInfo
if (\$v.ProductVersion) { \$v.ProductVersion } elseif (\$v.FileVersion) { \$v.FileVersion }
''';
      final result = await _runPowerShell(script);
      if (result.exitCode != 0) return null;
      return normalizeVersionString(result.stdout.toString());
    } catch (_) {
      return null;
    }
  }

  static Future<
      ({
        List<String> portableDirs,
        List<LocalVanillaKazumiApp> msixInstalls,
      })> _queryWindowsInstalls() async {
    try {
      const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$portable = New-Object System.Collections.Generic.List[string]
$shell = New-Object -ComObject WScript.Shell
$shortcutRoots = @(
  [Environment]::GetFolderPath('Desktop'),
  [Environment]::GetFolderPath('CommonDesktopDirectory'),
  [Environment]::GetFolderPath('Programs'),
  [Environment]::GetFolderPath('CommonPrograms')
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

foreach ($root in $shortcutRoots) {
  Get-ChildItem -LiteralPath $root -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      $target = $shell.CreateShortcut($_.FullName).TargetPath
      if ($target -and $target.ToLowerInvariant().EndsWith('\kazumi.exe') -and (Test-Path -LiteralPath $target)) {
        $portable.Add([System.IO.Path]::GetDirectoryName($target))
      }
    } catch {}
  }
}

Get-Process -Name 'kazumi' -ErrorAction SilentlyContinue | ForEach-Object {
  try {
    if ($_.Path) {
      $portable.Add([System.IO.Path]::GetDirectoryName($_.Path))
    }
  } catch {}
}

$msix = @(Get-AppxPackage | Where-Object {
  ($_.Name -match 'kazumi' -or $_.PackageFamilyName -match 'kazumi') -and
  ($_.Name -notmatch 'studio' -and $_.PackageFamilyName -notmatch 'studio') -and
  $_.InstallLocation
} | ForEach-Object {
  [pscustomobject]@{
    installLocation = $_.InstallLocation
    version = $_.Version
    name = $_.Name
  }
})

[pscustomobject]@{
  portableDirs = @($portable | Select-Object -Unique)
  msixInstalls = $msix
} | ConvertTo-Json -Depth 4 -Compress
''';
      final result = await _runPowerShell(script);
      if (result.exitCode != 0) {
        return (
          portableDirs: const <String>[],
          msixInstalls: const <LocalVanillaKazumiApp>[],
        );
      }
      final raw = result.stdout.toString().trim();
      if (raw.isEmpty) {
        return (
          portableDirs: const <String>[],
          msixInstalls: const <LocalVanillaKazumiApp>[],
        );
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return (
          portableDirs: const <String>[],
          msixInstalls: const <LocalVanillaKazumiApp>[],
        );
      }

      final portableDirs = <String>[];
      final rawPortable = decoded['portableDirs'];
      if (rawPortable is List) {
        for (final item in rawPortable) {
          if (item is String && item.trim().isNotEmpty) {
            portableDirs.add(item.trim());
          }
        }
      } else if (rawPortable is String && rawPortable.trim().isNotEmpty) {
        portableDirs.add(rawPortable.trim());
      }

      final msixInstalls = <LocalVanillaKazumiApp>[];
      final rawMsix = decoded['msixInstalls'];
      final msixList = rawMsix is List
          ? rawMsix
          : (rawMsix is Map ? <dynamic>[rawMsix] : const <dynamic>[]);
      for (final entry in msixList) {
        if (entry is! Map) continue;
        final loc = (entry['installLocation'] as String?)?.trim() ?? '';
        if (loc.isEmpty) continue;
        final normalizedLoc = p.normalize(loc);
        final exePath = p.join(normalizedLoc, _vanillaExeName);
        final ver = normalizeVersionString(entry['version'] as String?);
        msixInstalls.add(
          LocalVanillaKazumiApp(
            kind: VanillaKazumiInstallKind.msix,
            installDir: normalizedLoc,
            executablePath: exePath,
            installedVersion: ver,
            displayLabel: '原版 Kazumi (MSIX 商店版)',
          ),
        );
      }

      return (portableDirs: portableDirs, msixInstalls: msixInstalls);
    } catch (e) {
      KazumiLogger().w('LocalVanillaKazumiDiscovery: scan failed', error: e);
      return (
        portableDirs: const <String>[],
        msixInstalls: const <LocalVanillaKazumiApp>[],
      );
    }
  }

  static Future<ProcessResult> _runPowerShell(String script) {
    final encoded = WindowsToastService.encodePowerShellCommand(script);
    return Process.run(
      'powershell.exe',
      <String>[
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-EncodedCommand',
        encoded,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(_psTimeout);
  }

  static String? _normalizePathKey(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) return null;
    var norm = p.normalize(rawPath.trim());
    while (norm.length > 3 && (norm.endsWith(r'\') || norm.endsWith('/'))) {
      norm = norm.substring(0, norm.length - 1);
    }
    return Platform.isWindows ? norm.toLowerCase() : norm;
  }
}

/// Downloads, verifies, and applies official `Predidit/Kazumi` updates to a
/// linked local vanilla Kazumi installation on Windows.
class VanillaKazumiAppUpdater {
  VanillaKazumiAppUpdater._();

  static const String _vanillaExeName = 'kazumi.exe';

  /// Returns `true` if `kazumi.exe` is currently running from [installDir].
  static Future<bool> isPortableRunning(String installDir) async {
    if (!Platform.isWindows) return false;
    final targetExe =
        p.normalize(p.join(installDir, _vanillaExeName)).toLowerCase();
    final escaped = targetExe.replaceAll("'", "''");
    final script = '''
\$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new(\$false)
\$hit = Get-Process -Name 'kazumi' | Where-Object {
  \$_.Path -and (\$_.Path.ToLowerInvariant() -eq '$escaped')
}
if (\$hit) { 'RUNNING' } else { 'IDLE' }
''';
    try {
      final res = await LocalVanillaKazumiDiscovery._runPowerShell(script);
      return res.stdout.toString().contains('RUNNING');
    } catch (_) {
      return false;
    }
  }

  /// Requests a graceful close of `kazumi.exe` running in [installDir] and
  /// waits up to 5 seconds for it to exit.
  static Future<bool> closePortableApp(String installDir) async {
    if (!Platform.isWindows) return true;
    final targetExe =
        p.normalize(p.join(installDir, _vanillaExeName)).toLowerCase();
    final escaped = targetExe.replaceAll("'", "''");
    final script = '''
\$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new(\$false)
\$procs = @(Get-Process -Name 'kazumi' | Where-Object {
  \$_.Path -and (\$_.Path.ToLowerInvariant() -eq '$escaped')
})
foreach (\$proc in \$procs) {
  [void]\$proc.CloseMainWindow()
}
\$deadline = [DateTime]::UtcNow.AddSeconds(5)
while ([DateTime]::UtcNow -lt \$deadline) {
  \$alive = @(Get-Process -Name 'kazumi' | Where-Object {
    \$_.Path -and (\$_.Path.ToLowerInvariant() -eq '$escaped') -and -not \$_.HasExited
  })
  if (\$alive.Count -eq 0) {
    'CLOSED'
    exit 0
  }
  Start-Sleep -Milliseconds 200
}
'STILL_RUNNING'
''';
    try {
      final res = await LocalVanillaKazumiDiscovery._runPowerShell(script);
      return res.stdout.toString().contains('CLOSED');
    } catch (_) {
      return false;
    }
  }

  /// Atomically replaces a vanilla Kazumi Portable installation directory at
  /// [targetAppDir] with the verified contents of [zipPath]. Returns the
  /// recovery directory when old files cannot be safely copied or discarded.
  static Future<String?> applyPortableZipToDir({
    required String zipPath,
    required String targetAppDir,
    String? selfExeDirOverride,
    Future<bool> Function(String dir)? isRunningCheck,
    Future<Directory> Function(Directory source, String destination)?
    renameDirectoryOverride,
  }) async {
    final renameDirectory =
        renameDirectoryOverride ??
        ((Directory source, String destination) => source.rename(destination));
    final target = p.normalize(targetAppDir);
    final parent = p.dirname(target);
    if (p.equals(parent, target)) {
      throw const VanillaKazumiUpdateException('无法更新磁盘根目录中的程序。');
    }

    final selfDir = LocalVanillaKazumiDiscovery._normalizePathKey(
      selfExeDirOverride ?? p.dirname(Platform.resolvedExecutable),
    );
    if (LocalVanillaKazumiDiscovery._normalizePathKey(target) == selfDir ||
        await File(p.join(target, CustomAppIdentity.windowsExeName)).exists()) {
      throw const VanillaKazumiUpdateException(
        '目标目录属于 Kazumi Studio 本体，已中止以防覆盖当前应用。',
      );
    }

    if (!await File(p.join(target, _vanillaExeName)).exists()) {
      throw const VanillaKazumiUpdateException(
        '目标目录中未找到 kazumi.exe，请重新关联原版 Kazumi 目录。',
      );
    }

    final running = await (isRunningCheck ?? isPortableRunning)(target);
    if (running) {
      throw const VanillaKazumiUpdateException(
        '检测到原版 Kazumi 正在运行，请先关闭原版 Kazumi 后再更新。',
        isRunningProcess: true,
      );
    }

    final prefix = '.${p.basename(target)}.studio-sync-';
    // Only clean up directories created by this attempt. Prior recovery
    // directories may contain files that never made it to the live install.
    final staging = await Directory(parent).createTemp('${prefix}staging-');
    try {
      await Isolate.run(() => _extractPortableZip(zipPath, staging.path));

      final payloadDir = await _resolveExtractedPayloadDir(staging);
      if (payloadDir == null) {
        throw const VanillaKazumiUpdateException(
          '更新包结构不完整（缺少 kazumi.exe、flutter_windows.dll 或 data/app.so）。',
        );
      }

      // Prepare the merged installation before moving the original. A failed
      // copy cannot leave the live installation half-migrated.
      final bool hasConflicts;
      try {
        hasConflicts = await _carryOverUserFiles(Directory(target), payloadDir);
      } catch (e) {
        throw VanillaKazumiUpdateException(
          '旧文件迁移失败，原目录未被替换：$target。历史备份已保留：$e',
        );
      }

      if (await (isRunningCheck ?? isPortableRunning)(target)) {
        throw const VanillaKazumiUpdateException(
          '检测到原版 Kazumi 正在运行，请先关闭原版 Kazumi 后再更新。',
          isRunningProcess: true,
        );
      }

      final attemptId = p
          .basename(staging.path)
          .substring('${prefix}staging-'.length);
      final oldBackupPath = p.join(parent, '${prefix}old-$attemptId');
      if (await FileSystemEntity.type(oldBackupPath, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw VanillaKazumiUpdateException('恢复备份路径已存在，已中止：$oldBackupPath');
      }
      final targetDir = Directory(target);
      try {
        await renameDirectory(targetDir, oldBackupPath);
      } catch (e) {
        throw VanillaKazumiUpdateException('无法替换原版 Kazumi 目录，请检查文件是否被占用：$e');
      }

      try {
        await renameDirectory(payloadDir, target);
      } catch (e) {
        try {
          if (await FileSystemEntity.type(target, followLinks: false) !=
              FileSystemEntityType.notFound) {
            throw FileSystemException('恢复目标已存在', target);
          }
          await renameDirectory(Directory(oldBackupPath), target);
        } catch (restoreError) {
          throw VanillaKazumiUpdateException(
            '写入新版原版 Kazumi 失败，原目录恢复失败。'
            '旧目录仍保留在：$oldBackupPath。更新错误：$e；恢复错误：$restoreError',
          );
        }
        throw VanillaKazumiUpdateException('写入新版原版 Kazumi 失败，已恢复原目录：$e');
      }

      if (payloadDir.path != staging.path) {
        await _deleteEntity(staging);
      }

      if (!hasConflicts) {
        await _deleteEntity(Directory(oldBackupPath));
      } else {
        KazumiLogger().w(
          'Vanilla Kazumi recovery backup retained: $oldBackupPath',
        );
      }
      await _deleteEntity(File(zipPath));
      return hasConflicts ? oldBackupPath : null;
    } catch (e) {
      await _deleteEntity(staging);
      if (e is VanillaKazumiUpdateException) rethrow;
      throw VanillaKazumiUpdateException('更新原版 Kazumi 失败：$e');
    }
  }

  /// Downloads, verifies SHA-256, and applies [upstreamRelease] to [app].
  static Future<String> updateLocalApp({
    required LocalVanillaKazumiApp app,
    required UpdateInfo upstreamRelease,
    required UpdateDownloadSource source,
    required CancelToken cancelToken,
    required void Function(double progress) onProgress,
    required void Function(String stage) onStageChanged,
    bool closeIfRunning = false,
  }) async {
    final installType = app.isPortable
        ? InstallationType.windowsPortable
        : InstallationType.windowsMsix;
    final asset = getUpdateAssetForType(upstreamRelease.assets, installType);
    final downloadUrl = resolveCustomDownloadUrl(asset, source);
    if (asset == null || downloadUrl.isEmpty) {
      throw VanillaKazumiUpdateException(
        '未在原版发布中找到 ${installType.label} 安装包。',
      );
    }

    final expectedHash = getUpdateFileHashFromAsset(asset);
    final tempDir = await getTemporaryDirectory();
    final assetName = (asset['name'] as String?)?.trim();
    final fileName = (assetName != null && assetName.isNotEmpty)
        ? assetName
        : 'Kazumi-upstream-${upstreamRelease.version}.${app.isPortable ? 'zip' : 'msix'}';
    final filePath = p.join(tempDir.path, fileName);

    onStageChanged('正在下载原版 Kazumi ${upstreamRelease.version}…');
    onProgress(0.0);

    final downloadedPath = await downloadUpdateFile(
      url: downloadUrl,
      filePath: filePath,
      expectedHash: expectedHash,
      cancelToken: cancelToken,
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );

    String? retainedBackupPath;
    if (app.isPortable) {
      if (closeIfRunning && await isPortableRunning(app.installDir)) {
        onStageChanged('正在关闭运行中的原版 Kazumi…');
        final closed = await closePortableApp(app.installDir);
        if (!closed) {
          throw const VanillaKazumiUpdateException(
            '无法自动关闭原版 Kazumi，请手动关闭后重试。',
            isRunningProcess: true,
          );
        }
      }
      onStageChanged('正在解压并覆盖原版 Kazumi…');
      retainedBackupPath = await applyPortableZipToDir(
        zipPath: downloadedPath,
        targetAppDir: app.installDir,
      );
    } else {
      onStageChanged('正在启动原版 Kazumi MSIX 安装器…');
      final uri = Uri.file(downloadedPath);
      if (!await launchUrl(uri)) {
        throw const VanillaKazumiUpdateException('无法打开原版 Kazumi MSIX 安装包。');
      }
    }

    onProgress(1.0);
    onStageChanged(
      '原版 Kazumi 已更新至 ${upstreamRelease.version}'
      '${retainedBackupPath == null ? '' : '；部分旧文件保留在备份：$retainedBackupPath'}',
    );
    return upstreamRelease.version;
  }

  static Future<Directory?> _resolveExtractedPayloadDir(
    Directory staging,
  ) async {
    if (await _hasRequiredPortableFiles(staging.path)) {
      return staging;
    }
    final children = await staging.list(followLinks: false).toList();
    final subdirs = children.whereType<Directory>().toList();
    if (subdirs.length == 1 &&
        await _hasRequiredPortableFiles(subdirs.first.path)) {
      return subdirs.first;
    }
    return null;
  }

  static Future<bool> _hasRequiredPortableFiles(String dirPath) async {
    return await File(p.join(dirPath, _vanillaExeName)).exists() &&
        await File(p.join(dirPath, 'flutter_windows.dll')).exists() &&
        await File(p.join(dirPath, 'data', 'app.so')).exists();
  }

  static void _extractPortableZip(String zipPath, String target) {
    final input = InputFileStream(zipPath);
    try {
      for (final entry in ZipDecoder().decodeStream(input)) {
        final outPath = p.normalize(p.join(target, entry.name));
        if (entry.isSymbolicLink || !p.isWithin(target, outPath)) {
          throw FormatException('Unexpected ZIP entry', entry.name);
        }
        if (entry.isDirectory) {
          Directory(outPath).createSync(recursive: true);
          continue;
        }
        Directory(p.dirname(outPath)).createSync(recursive: true);
        final output = OutputFileStream(outPath);
        try {
          entry.writeContent(output);
        } finally {
          output.closeSync();
        }
      }
    } finally {
      input.closeSync();
    }
  }

  /// Merges non-runtime files recursively without overwriting the new package.
  /// Returns true when a conflicting file or obsolete binary must be backed up.
  static Future<bool> _carryOverUserFiles(
    Directory oldDir,
    Directory newDir,
  ) async {
    var hasConflicts = false;
    await for (final entity in oldDir.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final destPath = p.join(newDir.path, name);
      final destType = await FileSystemEntity.type(
        destPath,
        followLinks: false,
      );

      if (entity is Directory) {
        if (destType == FileSystemEntityType.notFound) {
          await Directory(destPath).create();
        } else if (destType != FileSystemEntityType.directory) {
          throw FileSystemException('旧目录与新版文件冲突', destPath);
        }
        if (await _carryOverUserFiles(entity, Directory(destPath))) {
          hasConflicts = true;
        }
      } else if (entity is File) {
        final ext = p.extension(name).toLowerCase();
        if (ext == '.exe' || ext == '.dll' || ext == '.so') {
          // Never reintroduce obsolete runtime binaries. Keep a backup if
          // the old binary has no replacement in the official payload.
          if (destType != FileSystemEntityType.file) hasConflicts = true;
          continue;
        }
        if (destType == FileSystemEntityType.notFound) {
          await entity.copy(destPath);
        } else if (destType == FileSystemEntityType.file) {
          // The official payload wins, but never discard different old data.
          if (!await _sameFileContents(entity, File(destPath))) {
            hasConflicts = true;
          }
        } else {
          throw FileSystemException('旧文件与新版目录冲突', destPath);
        }
      } else {
        // Do not follow links or silently discard an unsupported entry.
        throw FileSystemException('无法安全迁移此文件类型', entity.path);
      }
    }
    return hasConflicts;
  }

  static Future<bool> _sameFileContents(File oldFile, File newFile) async {
    if (await oldFile.length() != await newFile.length()) return false;
    final oldReader = await oldFile.open();
    try {
      final newReader = await newFile.open();
      try {
        while (true) {
          final oldBytes = await oldReader.read(64 * 1024);
          final newBytes = await newReader.read(64 * 1024);
          if (!listEquals(oldBytes, newBytes)) return false;
          if (oldBytes.isEmpty) return true;
        }
      } finally {
        await newReader.close();
      }
    } finally {
      await oldReader.close();
    }
  }

  static Future<void> _deleteEntity(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) {
        await entity.delete(recursive: true);
      }
    } on FileSystemException catch (_) {}
  }
}
