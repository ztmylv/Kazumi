import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/custom/features/update_notifier/windows_toast_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_module.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/request/apis/bangumi_api.dart';
import 'package:kazumi/request/clients/bangumi_client.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/utils/anime_season.dart';

const String _customBoxName = 'custom_ui_box';
const String _notifiedMapKey = 'update_notified_map';
const String _readMapKey = 'update_read_map';

enum AnimeUpdateSourceKind {
  ruleSource,
  bangumiFallback,
}

typedef RuleRoadsFetcher = Future<List<Road>> Function(
  Plugin plugin,
  String src,
);
typedef BangumiAiredEpisodeCountFetcher = Future<int> Function(
  int bangumiId,
  DateTime now,
);
typedef CurrentSeasonIdsFetcher = Future<Set<int>?> Function();

/// Episode airing & completion snapshot for a Bangumi subject.
class BangumiEpisodeStatus {
  const BangumiEpisodeStatus({
    required this.airedCount,
    required this.totalEpisodes,
    required this.isCompleted,
  });

  final int airedCount;
  final int totalEpisodes;
  final bool isCompleted;
}

typedef BangumiEpisodeStatusFetcher = Future<BangumiEpisodeStatus> Function(
  int bangumiId,
  DateTime now,
);
typedef AnimeToastSender = Future<void> Function({
  required String title,
  required String body,
});

/// Represents a detected new-episode update for a watched anime.
class AnimeUpdateItem {
  const AnimeUpdateItem({
    required this.bangumiItem,
    required this.latestEpisode,
    required this.watchedEpisode,
    required this.sourceKind,
    this.pluginName,
    this.history,
    required this.detectedAt,
    required this.isRead,
  });

  final BangumiItem bangumiItem;
  final int latestEpisode;
  final int watchedEpisode;
  final AnimeUpdateSourceKind sourceKind;
  final String? pluginName;
  final History? history;
  final DateTime detectedAt;
  final bool isRead;

  AnimeUpdateItem copyWith({
    BangumiItem? bangumiItem,
    int? latestEpisode,
    int? watchedEpisode,
    AnimeUpdateSourceKind? sourceKind,
    String? pluginName,
    History? history,
    DateTime? detectedAt,
    bool? isRead,
  }) {
    return AnimeUpdateItem(
      bangumiItem: bangumiItem ?? this.bangumiItem,
      latestEpisode: latestEpisode ?? this.latestEpisode,
      watchedEpisode: watchedEpisode ?? this.watchedEpisode,
      sourceKind: sourceKind ?? this.sourceKind,
      pluginName: pluginName ?? this.pluginName,
      history: history ?? this.history,
      detectedAt: detectedAt ?? this.detectedAt,
      isRead: isRead ?? this.isRead,
    );
  }
}

/// Hybrid dual-source anime update detector for `CollectType.watching` items:
/// 1. Prioritizes the bound video-source rule (`Plugin.queryChapterRoads`) so
///    updates reflect actual playable episodes.
/// 2. Falls back to Bangumi `/v0/episodes` aired main-episode count when no
///    rule is bound, the rule requires anti-crawler verification, or the rule
///    query fails / returns empty.
class AnimeUpdateService extends ChangeNotifier {
  AnimeUpdateService._()
      : _watchRecordService = CustomWatchRecordService.instance,
        _readStore = _defaultReadStore,
        _writeStore = _defaultWriteStore,
        _fetchRuleRoads = _defaultFetchRuleRoads,
        _fetchCurrentSeasonIds = _defaultFetchCurrentSeasonIds,
        _fetchBangumiEpisodeStatus = _defaultFetchBangumiEpisodeStatus,
        _showToast = WindowsToastService.show,
        _now = DateTime.now;

  /// Injectable constructor for pure Dart unit tests (zero network/Hive).
  AnimeUpdateService.forTest({
    CustomWatchRecordService? watchRecordService,
    CustomStoreReader? readStore,
    CustomStoreWriter? writeStore,
    RuleRoadsFetcher? fetchRuleRoads,
    CurrentSeasonIdsFetcher? fetchCurrentSeasonIds,
    BangumiEpisodeStatusFetcher? fetchBangumiEpisodeStatus,
    BangumiAiredEpisodeCountFetcher? fetchBangumiAiredCount,
    AnimeToastSender? showToast,
    DateTime Function()? now,
  })  : _watchRecordService =
            watchRecordService ?? CustomWatchRecordService.forTest(),
        _readStore = readStore ?? _noopReadStore,
        _writeStore = writeStore ?? _noopWriteStore,
        _fetchRuleRoads = fetchRuleRoads ?? _defaultFetchRuleRoads,
        _fetchCurrentSeasonIds = fetchCurrentSeasonIds ?? _noopCurrentSeasonIds,
        _fetchBangumiEpisodeStatus = fetchBangumiEpisodeStatus ??
            (fetchBangumiAiredCount != null
                ? (id, current) async {
                    final count = await fetchBangumiAiredCount(id, current);
                    return BangumiEpisodeStatus(
                      airedCount: count,
                      totalEpisodes: count + 1,
                      isCompleted: false,
                    );
                  }
                : _defaultFetchBangumiEpisodeStatus),
        _showToast = showToast ?? _noopToast,
        _now = now ?? DateTime.now;

  static final AnimeUpdateService instance = AnimeUpdateService._();

  static const int _maxConcurrency = 2;
  static const Duration _perAnimeTimeout = Duration(seconds: 12);
  static const Duration _seasonCacheTtl = Duration(minutes: 30);

  final CustomWatchRecordService _watchRecordService;
  final CustomStoreReader _readStore;
  final CustomStoreWriter _writeStore;
  final RuleRoadsFetcher _fetchRuleRoads;
  final CurrentSeasonIdsFetcher _fetchCurrentSeasonIds;
  final BangumiEpisodeStatusFetcher _fetchBangumiEpisodeStatus;
  final AnimeToastSender _showToast;
  final DateTime Function() _now;

  bool _isChecking = false;
  DateTime? _lastCheckedAt;
  Set<int>? _cachedSeasonIds;
  DateTime? _cachedSeasonFetchedAt;
  final List<AnimeUpdateItem> _updates = [];

  Timer? _pollingTimer;
  CollectController? _pollCollectController;
  HistoryController? _pollHistoryController;
  PluginsController? _pollPluginsController;
  bool Function()? _pollToastEnabled;
  void Function(List<AnimeUpdateItem> newlyDetected)? _pollOnNewUpdates;

  bool get isChecking => _isChecking;

  List<AnimeUpdateItem> get updates => List<AnimeUpdateItem>.unmodifiable(_updates);

  int get unreadCount => _updates.where((item) => !item.isRead).length;

  DateTime? get lastCheckedAt => _lastCheckedAt;

  AnimeUpdateItem? getUpdateForBangumi(int bangumiId) {
    for (final item in _updates) {
      if (item.bangumiItem.id == bangumiId) {
        return item;
      }
    }
    return null;
  }

  /// Starts periodic background polling for watching anime updates.
  void startPolling({
    required CollectController collectController,
    required HistoryController historyController,
    required PluginsController pluginsController,
    required Duration interval,
    bool Function()? isWindowsToastEnabled,
    void Function(List<AnimeUpdateItem> newlyDetected)? onNewUpdates,
  }) {
    _pollCollectController = collectController;
    _pollHistoryController = historyController;
    _pollPluginsController = pluginsController;
    _pollToastEnabled = isWindowsToastEnabled;
    _pollOnNewUpdates = onNewUpdates;
    _schedulePollingTimer(interval);
  }

  /// Updates the active polling timer interval if polling is currently running.
  void updatePollingInterval(Duration interval) {
    if (_pollCollectController == null ||
        _pollHistoryController == null ||
        _pollPluginsController == null) {
      return;
    }
    _schedulePollingTimer(interval);
  }

  /// Stops periodic background polling.
  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _pollCollectController = null;
    _pollHistoryController = null;
    _pollPluginsController = null;
    _pollToastEnabled = null;
    _pollOnNewUpdates = null;
  }

  void _schedulePollingTimer(Duration interval) {
    _pollingTimer?.cancel();
    final safeInterval =
        interval < const Duration(minutes: 1) ? const Duration(minutes: 1) : interval;
    _pollingTimer = Timer.periodic(safeInterval, (_) {
      final collect = _pollCollectController;
      final history = _pollHistoryController;
      final plugins = _pollPluginsController;
      if (collect == null || history == null || plugins == null) {
        return;
      }
      unawaited(
        checkNow(
          collectController: collect,
          historyController: history,
          pluginsController: plugins,
          sendWindowsToast: _pollToastEnabled?.call() ?? true,
          onNewUpdates: _pollOnNewUpdates,
        ),
      );
    });
  }

  /// Runs a full update check across all `CollectType.watching` anime.
  Future<List<AnimeUpdateItem>> checkNow({
    required CollectController collectController,
    required HistoryController historyController,
    required PluginsController pluginsController,
    bool sendWindowsToast = true,
    void Function(List<AnimeUpdateItem> newlyDetected)? onNewUpdates,
  }) {
    final watchingItems = collectController.collectibles
        .where((entry) => entry.type == CollectType.watching.value)
        .toList();
    return checkItems(
      watchingItems: watchingItems,
      histories: historyController.histories.toList(),
      plugins: pluginsController.pluginList.toList(),
      sendWindowsToast: sendWindowsToast,
      onNewUpdates: onNewUpdates,
    );
  }

  /// Core check entry point accepting plain collections (also used by tests).
  Future<List<AnimeUpdateItem>> checkItems({
    required List<CollectedBangumi> watchingItems,
    required List<History> histories,
    required List<Plugin> plugins,
    bool sendWindowsToast = true,
    void Function(List<AnimeUpdateItem> newlyDetected)? onNewUpdates,
  }) async {
    if (_isChecking) {
      return const [];
    }
    _isChecking = true;
    notifyListeners();

    try {
      final now = _now();
      final currentSeasonIds = await _resolveCurrentSeasonIds(now);
      final eligibleItems = watchingItems
          .where(
            (entry) => isCurrentSeasonTarget(
              entry.bangumiItem,
              currentSeasonIds: currentSeasonIds,
              now: now,
            ),
          )
          .toList();
      final notifiedMap = _readIntMap(_notifiedMapKey);
      final readMap = _readIntMap(_readMapKey);

      final pluginsByKey = <String, Plugin>{
        for (final plugin in plugins) pluginNameKey(plugin.name): plugin,
      };

      final detected = <AnimeUpdateItem>[];
      var nextIndex = 0;

      Future<void> worker() async {
        while (true) {
          final index = nextIndex;
          if (index >= eligibleItems.length) {
            return;
          }
          nextIndex = index + 1;
          final entry = eligibleItems[index];
          try {
            final item = await _checkSingleAnime(
              bangumiItem: entry.bangumiItem,
              histories: histories,
              pluginsByKey: pluginsByKey,
              now: now,
              readMap: readMap,
            );
            if (item != null) {
              detected.add(item);
            }
          } catch (e) {
            KazumiLogger().w(
              'AnimeUpdateService: check failed for bangumi ${entry.bangumiItem.id}',
              error: e,
            );
          }
        }
      }

      if (eligibleItems.isNotEmpty) {
        final workerCount = math.min(_maxConcurrency, eligibleItems.length);
        await Future.wait(List.generate(workerCount, (_) => worker()));
      }

      final newlyDetected = <AnimeUpdateItem>[];
      var notifiedDirty = false;
      final normalizedDetected = <AnimeUpdateItem>[];

      for (final item in detected) {
        final key = item.bangumiItem.id.toString();
        final prevNotified = notifiedMap[key] ?? 0;
        if (item.latestEpisode > prevNotified) {
          notifiedMap[key] = item.latestEpisode;
          notifiedDirty = true;
          final unreadItem = item.copyWith(isRead: false);
          newlyDetected.add(unreadItem);
          normalizedDetected.add(unreadItem);
        } else {
          final isRead = (readMap[key] ?? 0) >= item.latestEpisode;
          normalizedDetected.add(item.copyWith(isRead: isRead));
        }
      }

      normalizedDetected.sort((a, b) {
        if (a.isRead != b.isRead) {
          return a.isRead ? 1 : -1;
        }
        return b.detectedAt.compareTo(a.detectedAt);
      });

      _updates
        ..clear()
        ..addAll(normalizedDetected);
      _lastCheckedAt = now;

      if (notifiedDirty) {
        await _writeStore(_notifiedMapKey, notifiedMap);
      }

      if (newlyDetected.isNotEmpty) {
        onNewUpdates?.call(List<AnimeUpdateItem>.unmodifiable(newlyDetected));
        if (sendWindowsToast) {
          await _sendToastSummary(newlyDetected);
        }
      }

      return List<AnimeUpdateItem>.unmodifiable(newlyDetected);
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  /// Marks the update for [bangumiId] as read and persists the read watermark.
  void markRead(int bangumiId) {
    final index = _updates.indexWhere((item) => item.bangumiItem.id == bangumiId);
    if (index == -1) {
      return;
    }
    final current = _updates[index];
    if (current.isRead) {
      return;
    }
    _updates[index] = current.copyWith(isRead: true);
    final readMap = _readIntMap(_readMapKey);
    readMap[bangumiId.toString()] = current.latestEpisode;
    unawaited(_writeStore(_readMapKey, readMap));
    notifyListeners();
  }

  /// Marks all detected updates as read and persists read watermarks.
  void markAllRead() {
    var changed = false;
    final readMap = _readIntMap(_readMapKey);
    for (var i = 0; i < _updates.length; i++) {
      final item = _updates[i];
      readMap[item.bangumiItem.id.toString()] = item.latestEpisode;
      if (!item.isRead) {
        _updates[i] = item.copyWith(isRead: true);
        changed = true;
      }
    }
    if (changed) {
      unawaited(_writeStore(_readMapKey, readMap));
      notifyListeners();
    }
  }

  Future<AnimeUpdateItem?> _checkSingleAnime({
    required BangumiItem bangumiItem,
    required List<History> histories,
    required Map<String, Plugin> pluginsByKey,
    required DateTime now,
    required Map<String, int> readMap,
  }) async {
    final latestAny =
        _watchRecordService.getLatestForBangumi(bangumiItem.id, histories);
    final watchedEpisode = latestAny?.episodeNumber ?? 0;
    final onlineHistory = _findLatestOnlineHistory(bangumiItem.id, histories);

    // 1. Priority: bound online rule source (only when the user has already started watching).
    if (watchedEpisode > 0 &&
        onlineHistory != null &&
        onlineHistory.lastSrc.isNotEmpty) {
      final plugin = pluginsByKey[pluginNameKey(onlineHistory.adapterName)];
      if (plugin != null && !plugin.antiCrawlerConfig.enabled) {
        try {
          final roads = await _fetchRuleRoads(plugin, onlineHistory.lastSrc)
              .timeout(_perAnimeTimeout);
          var maxEp = 0;
          for (final road in roads) {
            if (road.data.length > maxEp) {
              maxEp = road.data.length;
            }
          }
          if (maxEp > 0) {
            if (maxEp > watchedEpisode) {
              final isRead =
                  (readMap[bangumiItem.id.toString()] ?? 0) >= maxEp;
              return AnimeUpdateItem(
                bangumiItem: bangumiItem,
                latestEpisode: maxEp,
                watchedEpisode: watchedEpisode,
                sourceKind: AnimeUpdateSourceKind.ruleSource,
                pluginName: plugin.name,
                history: onlineHistory,
                detectedAt: now,
                isRead: isRead,
              );
            }
            return null;
          }
        } catch (e) {
          KazumiLogger().w(
            'AnimeUpdateService: rule check failed for ${bangumiItem.id} '
            '(${plugin.name}), falling back to Bangumi',
            error: e,
          );
        }
      }
    }

    // 2. Fallback: Bangumi aired main episodes & completion check.
    try {
      final status = await _fetchBangumiEpisodeStatus(bangumiItem.id, now)
          .timeout(_perAnimeTimeout);
      if (watchedEpisode == 0 && status.isCompleted) {
        return null;
      }
      if (status.airedCount > watchedEpisode) {
        final isRead =
            (readMap[bangumiItem.id.toString()] ?? 0) >= status.airedCount;
        return AnimeUpdateItem(
          bangumiItem: bangumiItem,
          latestEpisode: status.airedCount,
          watchedEpisode: watchedEpisode,
          sourceKind: AnimeUpdateSourceKind.bangumiFallback,
          pluginName: onlineHistory?.adapterName,
          history: onlineHistory,
          detectedAt: now,
          isRead: isRead,
        );
      }
    } catch (e) {
      KazumiLogger().w(
        'AnimeUpdateService: Bangumi fallback failed for ${bangumiItem.id}',
        error: e,
      );
    }

    return null;
  }

  /// Returns true if [airDate] falls within the current seasonal airing window
  /// (including up to 14 days prior to the quarter start for early premieres).
  @visibleForTesting
  static bool isAirDateInCurrentSeason(String airDate, DateTime now) {
    final trimmed = airDate.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    var parsed = DateTime.tryParse(trimmed);
    if (parsed == null && trimmed.length == 7) {
      parsed = DateTime.tryParse('$trimmed-01');
    }
    if (parsed == null) {
      return false;
    }
    final seasonIndex = (now.month - 1) ~/ 3;
    final seasonStartMonth = seasonIndex * 3 + 1;
    final seasonStart = DateTime(now.year, seasonStartMonth, 1);
    final seasonEnd = DateTime(now.year, seasonStartMonth + 3, 0, 23, 59, 59);
    final windowStart = seasonStart.subtract(const Duration(days: 14));
    return !parsed.isBefore(windowStart) && !parsed.isAfter(seasonEnd);
  }

  /// Returns true when [item] belongs to the current airing season calendar,
  /// falling back to [isAirDateInCurrentSeason] if the calendar is unavailable.
  @visibleForTesting
  static bool isCurrentSeasonTarget(
    BangumiItem item, {
    required Set<int>? currentSeasonIds,
    required DateTime now,
  }) {
    if (currentSeasonIds != null && currentSeasonIds.isNotEmpty) {
      return currentSeasonIds.contains(item.id);
    }
    return isAirDateInCurrentSeason(item.airDate, now);
  }

  Future<Set<int>?> _resolveCurrentSeasonIds(DateTime now) async {
    final cached = _cachedSeasonIds;
    final fetchedAt = _cachedSeasonFetchedAt;
    if (cached != null &&
        fetchedAt != null &&
        now.difference(fetchedAt).abs() < _seasonCacheTtl &&
        isSameSeason(fetchedAt, now)) {
      return cached;
    }
    try {
      final ids = await _fetchCurrentSeasonIds().timeout(_perAnimeTimeout);
      if (ids != null && ids.isNotEmpty) {
        _cachedSeasonIds = ids;
        _cachedSeasonFetchedAt = now;
        return ids;
      }
    } catch (e) {
      KazumiLogger().w(
        'AnimeUpdateService: failed to load current-season calendar',
        error: e,
      );
    }
    return null;
  }

  History? _findLatestOnlineHistory(int bangumiId, List<History> histories) {
    History? newest;
    for (final history in histories) {
      if (history.bangumiItem.id != bangumiId) {
        continue;
      }
      if (HistoryEntryKind.normalize(history.entryKind) !=
          HistoryEntryKind.online) {
        continue;
      }
      if (newest == null ||
          history.lastWatchTime.isAfter(newest.lastWatchTime)) {
        newest = history;
      }
    }
    return newest;
  }

  Future<void> _sendToastSummary(List<AnimeUpdateItem> newlyDetected) async {
    if (newlyDetected.length == 1) {
      final item = newlyDetected.first;
      final title = _displayTitle(item.bangumiItem);
      await _showToast(
        title: '番剧更新提醒',
        body: '《$title》更新至第 ${item.latestEpisode} 集',
      );
      return;
    }
    final previewTitles = newlyDetected
        .take(3)
        .map((item) => '《${_displayTitle(item.bangumiItem)}》')
        .join('、');
    final suffix = newlyDetected.length > 3 ? ' 等' : '';
    await _showToast(
      title: '发现 ${newlyDetected.length} 部在追番剧更新',
      body: '$previewTitles$suffix',
    );
  }

  String _displayTitle(BangumiItem item) {
    final cn = item.nameCn.trim();
    return cn.isNotEmpty ? cn : item.name.trim();
  }

  Map<String, int> _readIntMap(String key) {
    final raw = _readStore(key);
    final result = <String, int>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final value = entry.value;
        if (value is int) {
          result[entry.key.toString()] = value;
        }
      }
    }
    return result;
  }

  static dynamic _defaultReadStore(String key) {
    if (!Hive.isBoxOpen(_customBoxName)) {
      return null;
    }
    return Hive.box<dynamic>(_customBoxName).get(key);
  }

  static Future<void> _defaultWriteStore(String key, dynamic value) async {
    if (!Hive.isBoxOpen(_customBoxName)) {
      return;
    }
    await Hive.box<dynamic>(_customBoxName).put(key, value);
  }

  static dynamic _noopReadStore(String key) => null;

  static Future<void> _noopWriteStore(String key, dynamic value) async {}

  static Future<void> _noopToast({
    required String title,
    required String body,
  }) async {}

  static Future<List<Road>> _defaultFetchRuleRoads(
    Plugin plugin,
    String src,
  ) {
    return plugin.queryChapterRoads(src);
  }

  static Future<Set<int>?> _defaultFetchCurrentSeasonIds() async {
    final calendar = await BangumiApi.getCalendar();
    final ids = <int>{};
    for (final day in calendar) {
      for (final item in day) {
        ids.add(item.id);
      }
    }
    return ids.isEmpty ? null : ids;
  }

  static Future<Set<int>?> _noopCurrentSeasonIds() async => null;

  static Future<BangumiEpisodeStatus> _defaultFetchBangumiEpisodeStatus(
    int bangumiId,
    DateTime now,
  ) async {
    const limit = 100;
    var offset = 0;
    int? total;
    var seenMainEpisodes = 0;
    var airedCount = 0;
    var hasFutureOrUnscheduled = false;
    DateTime? firstAirDate;
    DateTime? latestAirDate;
    final cutoff = DateTime(now.year, now.month, now.day, 23, 59, 59);

    do {
      final jsonData = await BangumiClient.instance.get(
        ApiEndpoints.bangumiAPIDomain + ApiEndpoints.bangumiEpisodeByID,
        queryParameters: <String, dynamic>{
          'subject_id': bangumiId,
          'type': 0,
          'offset': offset,
          'limit': limit,
        },
      );
      if (jsonData is! Map) {
        break;
      }
      total ??= jsonData['total'] as int?;
      final data = jsonData['data'];
      if (data is! List || data.isEmpty) {
        break;
      }
      for (final rawItem in data) {
        if (rawItem is! Map) {
          continue;
        }
        final type = rawItem['type'];
        if (type is int && type != 0) {
          continue;
        }
        seenMainEpisodes++;
        final airdateRaw = rawItem['airdate'];
        if (airdateRaw is! String || airdateRaw.trim().isEmpty) {
          hasFutureOrUnscheduled = true;
          continue;
        }
        final parsed = DateTime.tryParse(airdateRaw.trim());
        if (parsed == null) {
          hasFutureOrUnscheduled = true;
          continue;
        }
        if (parsed.isAfter(cutoff)) {
          hasFutureOrUnscheduled = true;
          continue;
        }
        airedCount++;
        if (firstAirDate == null || parsed.isBefore(firstAirDate)) {
          firstAirDate = parsed;
        }
        if (latestAirDate == null || parsed.isAfter(latestAirDate)) {
          latestAirDate = parsed;
        }
      }
      offset += data.length;
    } while (total == null || offset < total);

    final totalEpisodes = math.max(seenMainEpisodes, total ?? 0);
    final allAired = totalEpisodes > 0 &&
        airedCount >= totalEpisodes &&
        !hasFutureOrUnscheduled;
    final endedOverTwoWeeksAgo = latestAirDate != null &&
        now.difference(latestAirDate) > const Duration(days: 14);
    final batchDroppedSameDay = totalEpisodes >= 6 &&
        firstAirDate != null &&
        latestAirDate != null &&
        firstAirDate == latestAirDate;
    final isCompleted = allAired &&
        (totalEpisodes >= 10 || endedOverTwoWeeksAgo || batchDroppedSameDay);

    return BangumiEpisodeStatus(
      airedCount: airedCount,
      totalEpisodes: totalEpisodes,
      isCompleted: isCompleted,
    );
  }
}
