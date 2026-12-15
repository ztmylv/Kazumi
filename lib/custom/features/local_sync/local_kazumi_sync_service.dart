import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/modules/collect/collect_change_module.dart';
import 'package:kazumi/modules/collect/collect_module.dart';
import 'package:kazumi/modules/download/download_module.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/search/search_history_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/my/my_controller.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/repositories/danmaku_shield_repository.dart';
import 'package:kazumi/repositories/download_repository.dart';
import 'package:kazumi/repositories/history_repository.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/version.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const String _customBoxName = 'custom_ui_box';

const String _keyPeerDir = 'local_sync_peer_dir';
const String _keyEnabled = 'local_sync_enabled';
const String _keyLastTime = 'local_sync_last_time';
const String _keyLastSummary = 'local_sync_last_summary';
const String _keyLastSettingsMap = 'last_synced_settings_map';
const String _keyLastPluginNames = 'last_synced_plugin_names';
const String _keyLastShieldSet = 'last_synced_shield_set';

/// Result snapshot returned by [LocalKazumiSyncService.syncNow].
class LocalSyncResult {
  const LocalSyncResult({
    required this.success,
    required this.peerLocked,
    required this.summary,
    required this.syncedHistories,
    required this.syncedCollects,
    required this.syncedPlugins,
    required this.syncedDownloads,
    required this.syncedSettings,
    required this.timestamp,
  });

  final bool success;
  final bool peerLocked;
  final String summary;
  final int syncedHistories;
  final int syncedCollects;
  final int syncedPlugins;
  final int syncedDownloads;
  final int syncedSettings;
  final DateTime timestamp;
}

/// Pure-Dart merge helpers exposed for unit testing and reuse by
/// [LocalKazumiSyncService].
class LocalKazumiSyncMerge {
  LocalKazumiSyncMerge._();

  /// Local/device-specific keys that must NEVER be synced between installs.
  static const Set<String> _excludedSettingNames = <String>{
    // Theme & UI appearance (double-guarded alongside SettingGroup.theme/interface)
    'themeMode',
    'themeColor',
    'oledEnhance',
    'showWindowButton',
    'useDynamicColor',
    'useSystemFont',
    'displayMode',
    'defaultStartupPage',
    'exitBehavior',
    'showRating',
    'defaultCollectLayout',
    // Device-local onboarding, window, and sync cursors
    'onboardingCompleted',
    'shortcutDialogShown',
    'alwaysOntop',
    'historySyncDeviceId',
    'historySyncSequence',
    'historySyncSnapshotInitialized',
    'danmakuShieldSyncDeviceId',
    'danmakuShieldSyncState',
    'danmakuShieldSyncCorruptState',
    'downloadDirectoryBookmark',
  };

  /// Allowlist of all non-UI `SettingsKeys` eligible for bidirectional sync.
  static final Set<String> syncableSettingNames = <String>{
    for (final key in SettingsKeys.all)
      if (key.group != SettingGroup.theme &&
          key.group != SettingGroup.interface &&
          !_excludedSettingNames.contains(key.name) &&
          !key.name.startsWith('custom_'))
        key.name,
  };

  /// Returns `true` iff [keyName] is a non-UI Kazumi setting safe to sync.
  static bool isSyncableSettingKey(String keyName) {
    if (keyName.startsWith('custom_') ||
        _excludedSettingNames.contains(keyName)) {
      return false;
    }
    return syncableSettingNames.contains(keyName);
  }

  /// 3-way bidirectional merge for non-UI settings.
  ///
  /// - On first sync (`lastSynced` empty), peer values take priority so an
  ///   existing vanilla Kazumi configuration imports cleanly into fresh Custom.
  /// - On subsequent syncs, diffs against [lastSynced] propagate edits from
  ///   whichever side changed; if both changed, [peerIsNewer] breaks ties.
  static Map<String, dynamic> mergeSettings({
    required Map<String, dynamic> local,
    required Map<String, dynamic> peer,
    required Map<String, dynamic> lastSynced,
    required bool peerIsNewer,
  }) {
    final isFirstSync = lastSynced.isEmpty;
    final allKeys = <String>{
      ...local.keys,
      ...peer.keys,
      ...lastSynced.keys,
    }.where(isSyncableSettingKey);

    final merged = <String, dynamic>{};
    for (final key in allKeys) {
      final hasLocal = local.containsKey(key);
      final hasPeer = peer.containsKey(key);
      final hasBase = lastSynced.containsKey(key);
      final localVal = local[key];
      final peerVal = peer[key];
      final baseVal = lastSynced[key];

      if (hasLocal && hasPeer && _deepEquals(localVal, peerVal)) {
        merged[key] = localVal;
        continue;
      }

      if (isFirstSync) {
        if (hasPeer) {
          merged[key] = peerVal;
        } else if (hasLocal) {
          merged[key] = localVal;
        }
        continue;
      }

      final localChanged = hasLocal != hasBase || !_deepEquals(localVal, baseVal);
      final peerChanged = hasPeer != hasBase || !_deepEquals(peerVal, baseVal);

      if (localChanged && !peerChanged) {
        if (hasLocal) merged[key] = localVal;
      } else if (peerChanged && !localChanged) {
        if (hasPeer) merged[key] = peerVal;
      } else if (localChanged && peerChanged) {
        if (peerIsNewer) {
          if (hasPeer) {
            merged[key] = peerVal;
          } else if (hasLocal) {
            merged[key] = localVal;
          }
        } else {
          if (hasLocal) {
            merged[key] = localVal;
          } else if (hasPeer) {
            merged[key] = peerVal;
          }
        }
      } else {
        if (hasLocal) {
          merged[key] = localVal;
        } else if (hasPeer) {
          merged[key] = peerVal;
        }
      }
    }
    return merged;
  }

  /// Merges watch histories from both installs by normalized `History.key`,
  /// keeping per-episode [Progress] with the newest effective timestamp and
  /// the newest `lastWatchTime` / `lastWatchEpisode`.
  static Map<String, History> mergeHistories({
    required Iterable<History> local,
    required Iterable<History> peer,
  }) {
    final result = <String, History>{};

    void absorb(History incoming) {
      final normalizedKind = HistoryEntryKind.normalize(incoming.entryKind);
      final key = History.scopedKey(
        incoming.adapterName,
        incoming.bangumiItem,
        normalizedKind,
      );
      final copy = _cloneHistory(incoming, normalizedKind);
      final existing = result[key];
      if (existing == null) {
        result[key] = copy;
        return;
      }

      final mergedProgresses = <int, Progress>{...existing.progresses};
      for (final entry in copy.progresses.entries) {
        final prev = mergedProgresses[entry.key];
        if (prev == null) {
          mergedProgresses[entry.key] = _cloneProgress(entry.value);
        } else {
          final prevTs = prev.effectiveUpdatedAtMs(existing.lastWatchTime);
          final nextTs = entry.value.effectiveUpdatedAtMs(copy.lastWatchTime);
          if (nextTs >= prevTs) {
            mergedProgresses[entry.key] = _cloneProgress(entry.value);
          }
        }
      }

      final pickIncomingHeader =
          copy.lastWatchTime.isAfter(existing.lastWatchTime);
      final winner = pickIncomingHeader ? copy : existing;
      final merged = _cloneHistory(winner, normalizedKind)
        ..progresses = mergedProgresses;
      result[key] = merged;
    }

    for (final h in local) {
      absorb(h);
    }
    for (final h in peer) {
      absorb(h);
    }
    return result;
  }

  /// 3-way merge for `plugins/v2/plugins.json` arrays keyed by lowercase name.
  ///
  /// - Additions on either side are kept.
  /// - Explicit deletions since [lastSyncedNames] propagate cleanly.
  /// - Version conflicts pick the newer semantic version via [needUpdate],
  ///   breaking ties with [peerIsNewer].
  static List<Map<String, dynamic>> mergePluginsJson({
    required List<Map<String, dynamic>> local,
    required List<Map<String, dynamic>> peer,
    required Set<String> lastSyncedNames,
    required bool peerIsNewer,
  }) {
    final localByKey = <String, Map<String, dynamic>>{};
    for (final item in local) {
      final name = (item['name'] as String? ?? '').trim();
      if (name.isNotEmpty) {
        localByKey[pluginNameKey(name)] = Map<String, dynamic>.from(item);
      }
    }
    final peerByKey = <String, Map<String, dynamic>>{};
    for (final item in peer) {
      final name = (item['name'] as String? ?? '').trim();
      if (name.isNotEmpty) {
        peerByKey[pluginNameKey(name)] = Map<String, dynamic>.from(item);
      }
    }

    final isFirstSync = lastSyncedNames.isEmpty;
    final allKeys = <String>{...localByKey.keys, ...peerByKey.keys};
    final mergedByKey = <String, Map<String, dynamic>>{};

    for (final key in allKeys) {
      final localPlugin = localByKey[key];
      final peerPlugin = peerByKey[key];
      final wasSynced = lastSyncedNames.contains(key);

      if (localPlugin != null && peerPlugin != null) {
        final localVer = localPlugin['version']?.toString() ?? '0';
        final peerVer = peerPlugin['version']?.toString() ?? '0';
        if (_isVersionNewer(localVer, peerVer)) {
          mergedByKey[key] = peerPlugin;
        } else if (_isVersionNewer(peerVer, localVer)) {
          mergedByKey[key] = localPlugin;
        } else {
          mergedByKey[key] = peerIsNewer ? peerPlugin : localPlugin;
        }
      } else if (localPlugin != null) {
        if (isFirstSync || !wasSynced) {
          mergedByKey[key] = localPlugin;
        }
      } else if (peerPlugin != null) {
        if (isFirstSync || !wasSynced) {
          mergedByKey[key] = peerPlugin;
        }
      }
    }

    // Preserve local ordering first, then append newly imported peer plugins.
    final ordered = <Map<String, dynamic>>[];
    final emitted = <String>{};
    for (final item in local) {
      final name = (item['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      final key = pluginNameKey(name);
      final resolved = mergedByKey[key];
      if (resolved != null && emitted.add(key)) {
        ordered.add(resolved);
      }
    }
    for (final item in peer) {
      final name = (item['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      final key = pluginNameKey(name);
      final resolved = mergedByKey[key];
      if (resolved != null && emitted.add(key)) {
        ordered.add(resolved);
      }
    }
    return ordered;
  }

  /// Merges [DownloadRecord]s by `record.key` and per-episode `episodeNumber`,
  /// preferring completed downloads, then higher segment count / newer time.
  static Map<String, DownloadRecord> mergeDownloads({
    required Iterable<DownloadRecord> local,
    required Iterable<DownloadRecord> peer,
  }) {
    final result = <String, DownloadRecord>{};

    void absorb(DownloadRecord incoming) {
      final key = incoming.key;
      final existing = result[key];
      if (existing == null) {
        result[key] = _cloneDownloadRecord(incoming);
        return;
      }

      final mergedEpisodes = <int, DownloadEpisode>{
        for (final entry in existing.episodes.entries)
          entry.key: _cloneDownloadEpisode(entry.value),
      };
      for (final entry in incoming.episodes.entries) {
        final prev = mergedEpisodes[entry.key];
        if (prev == null || _shouldPreferEpisode(entry.value, prev)) {
          mergedEpisodes[entry.key] = _cloneDownloadEpisode(entry.value);
        }
      }

      final createdAt = incoming.createdAt.isBefore(existing.createdAt)
          ? incoming.createdAt
          : existing.createdAt;
      result[key] = DownloadRecord(
        existing.bangumiId,
        existing.bangumiName.isNotEmpty
            ? existing.bangumiName
            : incoming.bangumiName,
        existing.bangumiCover.isNotEmpty
            ? existing.bangumiCover
            : incoming.bangumiCover,
        existing.pluginName,
        mergedEpisodes,
        createdAt,
      );
    }

    for (final r in local) {
      absorb(r);
    }
    for (final r in peer) {
      absorb(r);
    }
    return result;
  }

  /// 3-way set merge for danmaku shield keywords.
  static List<String> mergeStringSet({
    required Iterable<String> local,
    required Iterable<String> peer,
    required Set<String> lastSynced,
  }) {
    final localSet = local.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final peerSet = peer.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final isFirstSync = lastSynced.isEmpty;

    if (isFirstSync) {
      return <String>{...localSet, ...peerSet}.toList()..sort();
    }

    final merged = <String>{};
    for (final item in <String>{...localSet, ...peerSet}) {
      final inLocal = localSet.contains(item);
      final inPeer = peerSet.contains(item);
      final wasSynced = lastSynced.contains(item);
      if (inLocal && inPeer) {
        merged.add(item);
      } else if (inLocal && !wasSynced) {
        merged.add(item);
      } else if (inPeer && !wasSynced) {
        merged.add(item);
      }
    }
    return merged.toList()..sort();
  }

  /// Deduplicated merge for search history keeping newest timestamps (max 10).
  static List<SearchHistory> mergeSearchHistories({
    required Iterable<SearchHistory> local,
    required Iterable<SearchHistory> peer,
    int maxItems = 10,
  }) {
    final byKeyword = <String, SearchHistory>{};
    for (final item in <SearchHistory>[...local, ...peer]) {
      final keyword = item.keyword.trim();
      if (keyword.isEmpty) continue;
      final prev = byKeyword[keyword];
      if (prev == null || item.timestamp > prev.timestamp) {
        byKeyword[keyword] = SearchHistory(keyword, item.timestamp);
      }
    }
    final list = byKeyword.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list.length <= maxItems ? list : list.sublist(0, maxItems);
  }

  static bool _shouldPreferEpisode(
    DownloadEpisode candidate,
    DownloadEpisode current,
  ) {
    final candDone = candidate.status == DownloadStatus.completed;
    final currDone = current.status == DownloadStatus.completed;
    if (candDone != currDone) return candDone;
    if (candidate.downloadedSegments != current.downloadedSegments) {
      return candidate.downloadedSegments > current.downloadedSegments;
    }
    if (candidate.completedAt != null && current.completedAt != null) {
      return candidate.completedAt!.isAfter(current.completedAt!);
    }
    return candidate.completedAt != null && current.completedAt == null;
  }

  static bool _isVersionNewer(String base, String candidate) {
    try {
      return needUpdate(base, candidate);
    } catch (_) {
      return false;
    }
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) {
          return false;
        }
      }
      return true;
    }
    return a == b;
  }

  static History _cloneHistory(History source, String normalizedKind) {
    final copy = History(
      source.bangumiItem,
      source.lastWatchEpisode,
      source.adapterName,
      source.lastWatchTime,
      source.lastSrc,
      source.lastWatchEpisodeName,
      entryKind: normalizedKind,
      episodePageUrl: source.episodePageUrl,
    );
    copy.progresses = <int, Progress>{
      for (final entry in source.progresses.entries)
        entry.key: _cloneProgress(entry.value),
    };
    return copy;
  }

  static Progress _cloneProgress(Progress source) {
    return Progress(
      source.episode,
      source.road,
      source.progress.inMilliseconds,
      updatedAtMs: source.updatedAtMs,
    );
  }

  static DownloadRecord _cloneDownloadRecord(DownloadRecord source) {
    return DownloadRecord(
      source.bangumiId,
      source.bangumiName,
      source.bangumiCover,
      source.pluginName,
      <int, DownloadEpisode>{
        for (final entry in source.episodes.entries)
          entry.key: _cloneDownloadEpisode(entry.value),
      },
      source.createdAt,
    );
  }

  static DownloadEpisode _cloneDownloadEpisode(DownloadEpisode source) {
    return DownloadEpisode(
      source.episodeNumber,
      source.episodeName,
      source.road,
      source.status,
      source.progressPercent,
      source.totalSegments,
      source.downloadedSegments,
      source.localM3u8Path,
      source.downloadDirectory,
      source.networkM3u8Url,
      source.completedAt,
      source.errorMessage,
      source.totalBytes,
      source.episodePageUrl,
      danmakuData: source.danmakuData,
      danDanBangumiID: source.danDanBangumiID,
    );
  }
}

/// Lock-safe bidirectional synchronization coordinator between standalone
/// Kazumi Custom (`kazumi_custom`) and a local vanilla Kazumi installation.
class LocalKazumiSyncService extends ChangeNotifier {
  LocalKazumiSyncService._();

  static final LocalKazumiSyncService instance = LocalKazumiSyncService._();

  static const Duration _debounceDelay = Duration(seconds: 5);
  static const Duration _periodicInterval = Duration(minutes: 5);

  bool _isSyncing = false;
  bool _autoSyncStarted = false;
  bool _peerLockedOnLastSync = false;
  LocalSyncResult? _lastResult;

  Timer? _debounceTimer;
  Timer? _periodicTimer;
  final List<StreamSubscription<void>> _subscriptions = [];

  Box<dynamic>? get _customBox =>
      Hive.isBoxOpen(_customBoxName) ? Hive.box<dynamic>(_customBoxName) : null;

  bool get isSyncing => _isSyncing;
  bool get peerLockedOnLastSync => _peerLockedOnLastSync;
  LocalSyncResult? get lastResult => _lastResult;

  String? get peerDataDir {
    final raw = _customBox?.get(_keyPeerDir);
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  bool get isEnabled {
    final raw = _customBox?.get(_keyEnabled);
    return raw is bool ? raw : false;
  }

  DateTime? get lastSyncTime {
    final raw = _customBox?.get(_keyLastTime);
    if (raw is int && raw > 0) {
      return DateTime.fromMillisecondsSinceEpoch(raw);
    }
    return _lastResult?.timestamp;
  }

  String get lastSummary {
    final raw = _customBox?.get(_keyLastSummary);
    if (raw is String && raw.isNotEmpty) {
      return raw;
    }
    return _lastResult?.summary ?? '尚未同步';
  }

  Future<void> configure({
    required String peerDir,
    bool enabled = true,
  }) async {
    final normalized = p.normalize(peerDir.trim());
    final box = _customBox;
    if (box != null) {
      final previousPeer = peerDataDir;
      await box.put(_keyPeerDir, normalized);
      await box.put(_keyEnabled, enabled);
      // Reset 3-way baselines when switching to a brand-new peer directory.
      if (previousPeer != null &&
          previousPeer.toLowerCase() != normalized.toLowerCase()) {
        await box.delete(_keyLastSettingsMap);
        await box.delete(_keyLastPluginNames);
        await box.delete(_keyLastShieldSet);
      }
    }
    notifyListeners();
    if (enabled) {
      startAutoSync();
    } else {
      stopAutoSync();
    }
  }

  Future<void> setEnabled(bool value) async {
    await _customBox?.put(_keyEnabled, value);
    notifyListeners();
    if (value && peerDataDir != null) {
      startAutoSync();
      scheduleDebouncedSync();
    } else {
      stopAutoSync();
    }
  }

  Future<void> unlinkPeer() async {
    stopAutoSync();
    final box = _customBox;
    if (box != null) {
      await box.delete(_keyPeerDir);
      await box.put(_keyEnabled, false);
      await box.delete(_keyLastSettingsMap);
      await box.delete(_keyLastPluginNames);
      await box.delete(_keyLastShieldSet);
    }
    _peerLockedOnLastSync = false;
    notifyListeners();
  }

  /// Attaches debounced repository/settings listeners and periodic 5-min sync.
  void startAutoSync() {
    if (!Platform.isWindows) return;
    if (!isEnabled || peerDataDir == null) return;
    if (_autoSyncStarted) return;
    _autoSyncStarted = true;

    try {
      _subscriptions.add(
        inject<IHistoryRepository>()
            .changes
            .listen((_) => scheduleDebouncedSync()),
      );
    } catch (_) {}
    try {
      _subscriptions.add(
        inject<IDownloadRepository>()
            .changes
            .listen((_) => scheduleDebouncedSync()),
      );
    } catch (_) {}
    try {
      _subscriptions.add(
        inject<IDanmakuShieldRepository>()
            .changes
            .listen((_) => scheduleDebouncedSync()),
      );
    } catch (_) {}
    try {
      final nonUiKeys = SettingsKeys.all
          .where((k) => LocalKazumiSyncMerge.isSyncableSettingKey(k.name))
          .toList();
      _subscriptions.add(
        GStorage.watchSettings(nonUiKeys).listen((_) => scheduleDebouncedSync()),
      );
    } catch (_) {}
    try {
      _subscriptions.add(
        GStorage.collectibles.watch().listen((_) => scheduleDebouncedSync()),
      );
    } catch (_) {}

    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_periodicInterval, (_) {
      if (isEnabled && peerDataDir != null) {
        unawaited(syncNow());
      }
    });

    // Run a non-blocking startup sync shortly after app boot.
    scheduleDebouncedSync();
  }

  void stopAutoSync() {
    _autoSyncStarted = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
  }

  /// Called when the app returns to foreground (`AppLifecycleState.resumed`).
  void onAppResumed() {
    if (!Platform.isWindows || !isEnabled || peerDataDir == null) return;
    if (!_autoSyncStarted) {
      startAutoSync();
    } else {
      scheduleDebouncedSync();
    }
  }

  /// Debounces frequent local writes (5s window) before triggering [syncNow].
  void scheduleDebouncedSync() {
    if (_isSyncing || !Platform.isWindows || !isEnabled || peerDataDir == null) {
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDelay, () {
      if (!_isSyncing && isEnabled && peerDataDir != null) {
        unawaited(syncNow());
      }
    });
  }

  /// Executes a full lock-safe bidirectional sync between Kazumi Custom and the
  /// configured peer vanilla Kazumi data directory.
  Future<LocalSyncResult> syncNow({String? overridePeerDir}) async {
    final now = DateTime.now();
    final targetPeer = overridePeerDir ?? peerDataDir;
    if (targetPeer == null || targetPeer.isEmpty) {
      return LocalSyncResult(
        success: false,
        peerLocked: false,
        summary: '未配置本机 Kazumi 数据目录',
        syncedHistories: 0,
        syncedCollects: 0,
        syncedPlugins: 0,
        syncedDownloads: 0,
        syncedSettings: 0,
        timestamp: now,
      );
    }

    if (_isSyncing) {
      return _lastResult ??
          LocalSyncResult(
            success: false,
            peerLocked: _peerLockedOnLastSync,
            summary: '同步正在进行中…',
            syncedHistories: 0,
            syncedCollects: 0,
            syncedPlugins: 0,
            syncedDownloads: 0,
            syncedSettings: 0,
            timestamp: now,
          );
    }

    _isSyncing = true;
    notifyListeners();

    final peerHiveDir = p.join(targetPeer, 'hive');
    if (!await Directory(peerHiveDir).exists()) {
      _isSyncing = false;
      final res = LocalSyncResult(
        success: false,
        peerLocked: false,
        summary: '目标目录中未找到 hive 数据文件夹',
        syncedHistories: 0,
        syncedCollects: 0,
        syncedPlugins: 0,
        syncedDownloads: 0,
        syncedSettings: 0,
        timestamp: now,
      );
      _lastResult = res;
      notifyListeners();
      return res;
    }

    Directory? stagingDir;
    try {
      final mySupportDir = (await getApplicationSupportDirectory()).path;
      final myHiveDir = p.join(mySupportDir, 'hive');
      stagingDir = await Directory(p.join(mySupportDir, 'local_sync_staging'))
          .create(recursive: true);

      // Determine whether peer is currently running / holding Hive locks.
      final peerLocked = await _isPeerHiveLocked(peerHiveDir);
      _peerLockedOnLastSync = peerLocked;

      // 1. Non-UI settings (`setting.hive`).
      final syncedSettings = await _syncSettings(
        myHiveDir: myHiveDir,
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // 2. Histories (`histories.hive`).
      final syncedHistories = await _syncHistories(
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // 3. Collectibles + CollectChanges (`collectibles.hive`, `collectchanges.hive`).
      final syncedCollects = await _syncCollectibles(
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // 4. Plugins (`plugins/v2/plugins.json`).
      final syncedPlugins = await _syncPlugins(
        mySupportDir: mySupportDir,
        peerDataDir: targetPeer,
        canWritePeer: !peerLocked,
      );

      // 5. Downloads (`downloads.hive`).
      final syncedDownloads = await _syncDownloads(
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // 6. Danmaku shield list (`shieldlist.hive`).
      await _syncShieldList(
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // 7. Search history (`searchhistory.hive`).
      await _syncSearchHistory(
        peerHiveDir: peerHiveDir,
        stagingDir: stagingDir,
        canWritePeer: !peerLocked,
      );

      // Reload live in-memory controllers cleanly.
      await _reloadControllers();

      final summary = peerLocked
          ? '已拉取原版数据（原版 Kazumi 运行中，回写将在其关闭后自动重试）：'
              '追番 $syncedCollects · 历史 $syncedHistories · 规则 $syncedPlugins · 缓存 $syncedDownloads · 设置 $syncedSettings'
          : '双向同步完成：追番 $syncedCollects · 历史 $syncedHistories · 规则 $syncedPlugins · 缓存 $syncedDownloads · 设置 $syncedSettings';

      final result = LocalSyncResult(
        success: true,
        peerLocked: peerLocked,
        summary: summary,
        syncedHistories: syncedHistories,
        syncedCollects: syncedCollects,
        syncedPlugins: syncedPlugins,
        syncedDownloads: syncedDownloads,
        syncedSettings: syncedSettings,
        timestamp: now,
      );
      _lastResult = result;
      await _customBox?.put(_keyLastTime, now.millisecondsSinceEpoch);
      await _customBox?.put(_keyLastSummary, summary);
      return result;
    } catch (e, st) {
      KazumiLogger().e(
        'LocalKazumiSyncService: bidirectional sync failed',
        error: e,
        stackTrace: st,
      );
      final result = LocalSyncResult(
        success: false,
        peerLocked: _peerLockedOnLastSync,
        summary: '同步失败：$e',
        syncedHistories: 0,
        syncedCollects: 0,
        syncedPlugins: 0,
        syncedDownloads: 0,
        syncedSettings: 0,
        timestamp: now,
      );
      _lastResult = result;
      return result;
    } finally {
      if (stagingDir != null) {
        try {
          await stagingDir.delete(recursive: true);
        } catch (_) {}
      }
      _debounceTimer?.cancel();
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<bool> _isPeerHiveLocked(String peerHiveDir) async {
    for (final lockName in const <String>[
      'setting.lock',
      'histories.lock',
      'collectibles.lock',
    ]) {
      final lockFile = File(p.join(peerHiveDir, lockName));
      if (!await lockFile.exists()) continue;
      RandomAccessFile? raf;
      try {
        raf = await lockFile.open(mode: FileMode.append);
        await raf.lock(FileLock.exclusive);
        await raf.unlock();
      } catch (_) {
        return true;
      } finally {
        try {
          await raf?.close();
        } catch (_) {}
      }
    }
    return false;
  }

  Future<Map<dynamic, T>> _readPeerBoxSnapshot<T>(
    String peerHivePath,
    String label,
  ) async {
    final file = File(peerHivePath);
    if (!await file.exists()) {
      return <dynamic, T>{};
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return <dynamic, T>{};
    }
    final tempName =
        'temp_local_sync_${label}_${DateTime.now().microsecondsSinceEpoch}';
    final box = await Hive.openBox<T>(tempName, bytes: bytes);
    try {
      return Map<dynamic, T>.from(box.toMap());
    } finally {
      await box.close();
    }
  }

  Future<void> _writePeerBoxAtomic<T>({
    required String peerHivePath,
    required Directory stagingDir,
    required String label,
    required Map<dynamic, T> entries,
  }) async {
    final uniqueName =
        'export_${label}_${DateTime.now().microsecondsSinceEpoch}';
    final stagedBox = await Hive.openBox<T>(uniqueName, path: stagingDir.path);
    try {
      for (final entry in entries.entries) {
        await stagedBox.put(entry.key, entry.value);
      }
      await stagedBox.compact();
      await stagedBox.flush();
    } finally {
      await stagedBox.close();
    }

    final stagedFile = File(p.join(stagingDir.path, '$uniqueName.hive'));
    if (!await stagedFile.exists()) {
      return;
    }

    final targetFile = File(peerHivePath);
    final backupFile = File('$peerHivePath.bak');
    final tempTarget = File('$peerHivePath.synctmp');

    if (await targetFile.exists()) {
      await targetFile.copy(backupFile.path);
    }
    await stagedFile.copy(tempTarget.path);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await tempTarget.rename(targetFile.path);
  }

  Future<int> _syncSettings({
    required String myHiveDir,
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final localSettingBox = Hive.box<dynamic>('setting');
    final localAll = <String, dynamic>{
      for (final entry in localSettingBox.toMap().entries)
        entry.key.toString(): entry.value,
    };

    final peerSettingPath = p.join(peerHiveDir, 'setting.hive');
    final peerRaw = await _readPeerBoxSnapshot<dynamic>(
      peerSettingPath,
      'setting',
    );
    final peerAll = <String, dynamic>{
      for (final entry in peerRaw.entries) entry.key.toString(): entry.value,
    };

    final localSyncable = <String, dynamic>{
      for (final e in localAll.entries)
        if (LocalKazumiSyncMerge.isSyncableSettingKey(e.key)) e.key: e.value,
    };
    final peerSyncable = <String, dynamic>{
      for (final e in peerAll.entries)
        if (LocalKazumiSyncMerge.isSyncableSettingKey(e.key)) e.key: e.value,
    };

    final lastSynced = _readDynamicMap(_keyLastSettingsMap);
    final peerIsNewer = await _isPeerFileNewer(
      p.join(myHiveDir, 'setting.hive'),
      peerSettingPath,
    );

    final merged = LocalKazumiSyncMerge.mergeSettings(
      local: localSyncable,
      peer: peerSyncable,
      lastSynced: lastSynced,
      peerIsNewer: peerIsNewer,
    );

    // Apply merged non-UI settings locally (preserving ALL local UI keys).
    for (final entry in merged.entries) {
      if (localSettingBox.get(entry.key) != entry.value) {
        await localSettingBox.put(entry.key, entry.value);
      }
    }
    await localSettingBox.flush();

    // Push back to peer while strictly preserving peer's own UI settings.
    if (canWritePeer) {
      final nextPeerAll = <dynamic, dynamic>{...peerAll};
      for (final entry in merged.entries) {
        nextPeerAll[entry.key] = entry.value;
      }
      await _writePeerBoxAtomic<dynamic>(
        peerHivePath: peerSettingPath,
        stagingDir: stagingDir,
        label: 'setting',
        entries: nextPeerAll,
      );
      await _customBox?.put(_keyLastSettingsMap, merged);
    }

    return merged.length;
  }

  Future<int> _syncHistories({
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final peerPath = p.join(peerHiveDir, 'histories.hive');
    final peerMap = await _readPeerBoxSnapshot<History>(peerPath, 'histories');

    final merged = LocalKazumiSyncMerge.mergeHistories(
      local: GStorage.histories.values,
      peer: peerMap.values,
    );

    await GStorage.histories.clear();
    for (final entry in merged.entries) {
      await GStorage.histories.put(entry.key, entry.value);
    }
    await GStorage.histories.flush();

    if (canWritePeer) {
      await _writePeerBoxAtomic<History>(
        peerHivePath: peerPath,
        stagingDir: stagingDir,
        label: 'histories',
        entries: merged,
      );
    }
    return merged.length;
  }

  Future<int> _syncCollectibles({
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final peerCollectPath = p.join(peerHiveDir, 'collectibles.hive');
    final peerChangesPath = p.join(peerHiveDir, 'collectchanges.hive');

    final peerCollectsMap = await _readPeerBoxSnapshot<CollectedBangumi>(
      peerCollectPath,
      'collectibles',
    );
    final peerChangesMap = await _readPeerBoxSnapshot<CollectedBangumiChange>(
      peerChangesPath,
      'collectchanges',
    );

    if (peerCollectsMap.isNotEmpty || peerChangesMap.isNotEmpty) {
      await GStorage.patchCollectibles(
        peerCollectsMap.values.toList(),
        peerChangesMap.values.toList(),
      );
    }

    final mergedCollects = <dynamic, CollectedBangumi>{
      for (final item in GStorage.collectibles.values)
        item.bangumiItem.id: item,
    };
    final mergedChanges = <dynamic, CollectedBangumiChange>{
      for (final change in GStorage.collectChanges.values) change.id: change,
    };

    if (canWritePeer) {
      await _writePeerBoxAtomic<CollectedBangumi>(
        peerHivePath: peerCollectPath,
        stagingDir: stagingDir,
        label: 'collectibles',
        entries: mergedCollects,
      );
      await _writePeerBoxAtomic<CollectedBangumiChange>(
        peerHivePath: peerChangesPath,
        stagingDir: stagingDir,
        label: 'collectchanges',
        entries: mergedChanges,
      );
    }
    return mergedCollects.length;
  }

  Future<int> _syncPlugins({
    required String mySupportDir,
    required String peerDataDir,
    required bool canWritePeer,
  }) async {
    final myPluginsFile =
        File(p.join(mySupportDir, 'plugins', 'v2', 'plugins.json'));
    final peerPluginsFile =
        File(p.join(peerDataDir, 'plugins', 'v2', 'plugins.json'));

    final localList = await _readPluginsJson(myPluginsFile);
    final peerList = await _readPluginsJson(peerPluginsFile);
    final lastNames = _readStringSet(_keyLastPluginNames);
    final peerIsNewer =
        await _isPeerFileNewer(myPluginsFile.path, peerPluginsFile.path);

    final merged = LocalKazumiSyncMerge.mergePluginsJson(
      local: localList,
      peer: peerList,
      lastSyncedNames: lastNames,
      peerIsNewer: peerIsNewer,
    );

    final encoded = jsonEncode(merged);
    await myPluginsFile.parent.create(recursive: true);
    await myPluginsFile.writeAsString(encoded, flush: true);

    if (canWritePeer) {
      await peerPluginsFile.parent.create(recursive: true);
      final tempPeer = File('${peerPluginsFile.path}.synctmp');
      await tempPeer.writeAsString(encoded, flush: true);
      if (await peerPluginsFile.exists()) {
        await peerPluginsFile.delete();
      }
      await tempPeer.rename(peerPluginsFile.path);

      final syncedNames = <String>[
        for (final item in merged)
          if ((item['name'] as String? ?? '').trim().isNotEmpty)
            pluginNameKey((item['name'] as String).trim()),
      ];
      await _customBox?.put(_keyLastPluginNames, syncedNames);
    }
    return merged.length;
  }

  Future<int> _syncDownloads({
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final peerPath = p.join(peerHiveDir, 'downloads.hive');
    final peerMap =
        await _readPeerBoxSnapshot<DownloadRecord>(peerPath, 'downloads');

    final merged = LocalKazumiSyncMerge.mergeDownloads(
      local: GStorage.downloads.values,
      peer: peerMap.values,
    );

    await GStorage.downloads.clear();
    for (final entry in merged.entries) {
      await GStorage.downloads.put(entry.key, entry.value);
    }
    await GStorage.downloads.flush();

    if (canWritePeer) {
      await _writePeerBoxAtomic<DownloadRecord>(
        peerHivePath: peerPath,
        stagingDir: stagingDir,
        label: 'downloads',
        entries: merged,
      );
    }
    return merged.length;
  }

  Future<void> _syncShieldList({
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final peerPath = p.join(peerHiveDir, 'shieldlist.hive');
    final peerMap =
        await _readPeerBoxSnapshot<String>(peerPath, 'shieldlist');

    final merged = LocalKazumiSyncMerge.mergeStringSet(
      local: GStorage.shieldList.values,
      peer: peerMap.values,
      lastSynced: _readStringSet(_keyLastShieldSet),
    );

    await GStorage.shieldList.clear();
    for (final keyword in merged) {
      await GStorage.shieldList.add(keyword);
    }
    await GStorage.shieldList.flush();

    if (canWritePeer) {
      final peerEntries = <dynamic, String>{
        for (var i = 0; i < merged.length; i++) i: merged[i],
      };
      await _writePeerBoxAtomic<String>(
        peerHivePath: peerPath,
        stagingDir: stagingDir,
        label: 'shieldlist',
        entries: peerEntries,
      );
      await _customBox?.put(_keyLastShieldSet, merged);
    }
  }

  Future<void> _syncSearchHistory({
    required String peerHiveDir,
    required Directory stagingDir,
    required bool canWritePeer,
  }) async {
    final peerPath = p.join(peerHiveDir, 'searchhistory.hive');
    final peerMap = await _readPeerBoxSnapshot<SearchHistory>(
      peerPath,
      'searchhistory',
    );

    final merged = LocalKazumiSyncMerge.mergeSearchHistories(
      local: GStorage.searchHistory.values,
      peer: peerMap.values,
    );

    await GStorage.searchHistory.clear();
    for (final item in merged) {
      await GStorage.searchHistory.put(item.key, item);
    }
    await GStorage.searchHistory.flush();

    if (canWritePeer) {
      final peerEntries = <dynamic, SearchHistory>{
        for (final item in merged) item.key: item,
      };
      await _writePeerBoxAtomic<SearchHistory>(
        peerHivePath: peerPath,
        stagingDir: stagingDir,
        label: 'searchhistory',
        entries: peerEntries,
      );
    }
  }

  Future<void> _reloadControllers() async {
    try {
      inject<HistoryController>().init();
    } catch (_) {}
    try {
      inject<CollectController>().loadCollectibles();
    } catch (_) {}
    try {
      await inject<PluginsController>().init();
    } catch (_) {}
    try {
      await inject<MyController>().loadShieldList();
    } catch (_) {}
    try {
      await inject<DownloadController>().init();
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _readPluginsJson(File file) async {
    if (!await file.exists()) return const <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (e) {
      KazumiLogger().w(
        'LocalKazumiSyncService: failed to parse ${file.path}',
        error: e,
      );
    }
    return const <Map<String, dynamic>>[];
  }

  Future<bool> _isPeerFileNewer(String localPath, String peerPath) async {
    final localFile = File(localPath);
    final peerFile = File(peerPath);
    final localExists = await localFile.exists();
    final peerExists = await peerFile.exists();
    if (!peerExists) return false;
    if (!localExists) return true;
    try {
      final localStat = await localFile.stat();
      final peerStat = await peerFile.stat();
      return peerStat.modified.isAfter(localStat.modified);
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _readDynamicMap(String key) {
    final raw = _customBox?.get(key);
    if (raw is Map) {
      return <String, dynamic>{
        for (final entry in raw.entries) entry.key.toString(): entry.value,
      };
    }
    return <String, dynamic>{};
  }

  Set<String> _readStringSet(String key) {
    final raw = _customBox?.get(key);
    if (raw is List) {
      return raw.whereType<String>().toSet();
    }
    return <String>{};
  }
}
