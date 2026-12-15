import 'dart:convert';
import 'dart:io';

import 'package:kazumi/custom/features/local_sync/standalone_path_provider.dart';
import 'package:path/path.dart' as p;

/// Metadata describing a discovered local vanilla Kazumi data directory.
class DetectedKazumiInstall {
  const DetectedKazumiInstall({
    required this.dataDir,
    required this.kind,
    required this.displayLabel,
    required this.pluginCount,
    required this.hasHive,
    this.lastModified,
  });

  /// Root Kazumi data directory containing `hive/` (and optionally `plugins/`).
  final String dataDir;

  /// `'msix'`, `'portable'`, or `'custom'`.
  final String kind;

  final String displayLabel;
  final int pluginCount;
  final bool hasHive;
  final DateTime? lastModified;
}

/// Discovers existing local vanilla Kazumi installations (MSIX & Portable) on
/// Windows and normalizes user-picked folders.
class LocalKazumiDiscovery {
  LocalKazumiDiscovery._();

  /// Scans standard Windows locations for vanilla Kazumi data directories:
  /// 1. MSIX: `%LOCALAPPDATA%\Packages\*kazumi*\LocalCache\Roaming\com.example\kazumi`
  /// 2. Portable: `%APPDATA%\com.example\kazumi`
  static Future<List<DetectedKazumiInstall>> scan({
    String? localAppDataOverride,
    String? roamingAppDataOverride,
    String? selfDataDirOverride,
  }) async {
    if (!Platform.isWindows &&
        localAppDataOverride == null &&
        roamingAppDataOverride == null) {
      return const <DetectedKazumiInstall>[];
    }

    final results = <DetectedKazumiInstall>[];
    final seenNormalized = <String>{};
    final selfDir = _normalizePathKey(
      selfDataDirOverride ?? customAppSupportPath,
    );

    final localAppData =
        localAppDataOverride ?? Platform.environment['LOCALAPPDATA'] ?? '';
    final roamingAppData =
        roamingAppDataOverride ?? Platform.environment['APPDATA'] ?? '';

    // 1. Scan MSIX Packages for any Kazumi package family.
    if (localAppData.isNotEmpty) {
      final packagesDir = Directory(p.join(localAppData, 'Packages'));
      if (await packagesDir.exists()) {
        try {
          await for (final entity in packagesDir.list(followLinks: false)) {
            if (entity is! Directory) continue;
            final folderName = p.basename(entity.path).toLowerCase();
            if (!folderName.contains('kazumi')) continue;

            final candidatePath = p.join(
              entity.path,
              'LocalCache',
              'Roaming',
              'com.example',
              'kazumi',
            );
            final key = _normalizePathKey(candidatePath);
            if (key == null || key == selfDir || !seenNormalized.add(key)) {
              continue;
            }
            final detected = await inspectDirectory(
              candidatePath,
              kind: 'msix',
              displayLabel: '原版 Kazumi (MSIX 商店版)',
            );
            if (detected != null) {
              results.add(detected);
            }
          }
        } catch (_) {}
      }
    }

    // 2. Scan Portable default `%APPDATA%\com.example\kazumi`.
    if (roamingAppData.isNotEmpty) {
      final portablePath = p.join(roamingAppData, 'com.example', 'kazumi');
      final key = _normalizePathKey(portablePath);
      if (key != null && key != selfDir && seenNormalized.add(key)) {
        final detected = await inspectDirectory(
          portablePath,
          kind: 'portable',
          displayLabel: '原版 Kazumi (便携版)',
        );
        if (detected != null) {
          results.add(detected);
        }
      }
    }

    // Sort newest activity first.
    results.sort((a, b) {
      final at = a.lastModified ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.lastModified ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
    return results;
  }

  /// Normalizes and validates a manually selected folder path.
  ///
  /// Accepts:
  /// - The Kazumi root data dir (`.../kazumi` containing `hive/`)
  /// - The `hive` directory itself (`.../kazumi/hive` -> parent `.../kazumi`)
  /// - A parent `com.example` directory (`.../com.example` -> `.../com.example/kazumi`)
  ///
  /// Returns the normalized root data directory if valid and distinct from our
  /// own standalone data directory, or `null` otherwise.
  static Future<String?> normalizeCandidateDir(
    String selectedPath, {
    String? selfDataDirOverride,
  }) async {
    final trimmed = selectedPath.trim();
    if (trimmed.isEmpty) return null;

    final selfKey = _normalizePathKey(
      selfDataDirOverride ?? customAppSupportPath,
    );

    final candidates = <String>[
      trimmed,
      if (p.basename(trimmed).toLowerCase() == 'hive') p.dirname(trimmed),
      p.join(trimmed, 'kazumi'),
      p.join(trimmed, 'com.example', 'kazumi'),
      p.join(trimmed, 'LocalCache', 'Roaming', 'com.example', 'kazumi'),
    ];

    for (final candidate in candidates) {
      final normalized = p.normalize(candidate);
      final key = _normalizePathKey(normalized);
      if (key == null || key == selfKey) {
        continue;
      }
      final hiveDir = Directory(p.join(normalized, 'hive'));
      if (await hiveDir.exists()) {
        return normalized;
      }
    }
    return null;
  }

  /// Inspects [dataDir] and returns a [DetectedKazumiInstall] if it contains
  /// a valid `hive/` directory.
  static Future<DetectedKazumiInstall?> inspectDirectory(
    String dataDir, {
    String kind = 'custom',
    String displayLabel = '本地 Kazumi 数据目录',
  }) async {
    final normalized = p.normalize(dataDir);
    final hiveDir = Directory(p.join(normalized, 'hive'));
    if (!await hiveDir.exists()) {
      return null;
    }

    final pluginCount = await _countPlugins(normalized);
    final lastModified = await _resolveLastModified(hiveDir);

    return DetectedKazumiInstall(
      dataDir: normalized,
      kind: kind,
      displayLabel: displayLabel,
      pluginCount: pluginCount,
      hasHive: true,
      lastModified: lastModified,
    );
  }

  static Future<int> _countPlugins(String dataDir) async {
    final v2File = File(p.join(dataDir, 'plugins', 'v2', 'plugins.json'));
    if (await v2File.exists()) {
      try {
        final decoded = jsonDecode(await v2File.readAsString());
        if (decoded is List) {
          return decoded.length;
        }
      } catch (_) {}
    }
    final legacyDir = Directory(p.join(dataDir, 'plugins'));
    if (await legacyDir.exists()) {
      try {
        var count = 0;
        await for (final entity in legacyDir.list(followLinks: false)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
            count++;
          }
        }
        return count;
      } catch (_) {}
    }
    return 0;
  }

  static Future<DateTime?> _resolveLastModified(Directory hiveDir) async {
    DateTime? latest;
    try {
      await for (final entity in hiveDir.list(followLinks: false)) {
        if (entity is! File || !entity.path.toLowerCase().endsWith('.hive')) {
          continue;
        }
        final stat = await entity.stat();
        if (stat.size <= 0) continue;
        if (latest == null || stat.modified.isAfter(latest)) {
          latest = stat.modified;
        }
      }
    } catch (_) {}
    return latest;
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
