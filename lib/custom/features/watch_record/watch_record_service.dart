import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';

const String _customBoxName = 'custom_ui_box';

typedef CustomStoreReader = dynamic Function(String key);
typedef CustomStoreWriter = Future<void> Function(String key, dynamic value);

/// Formats [duration] as `mm:ss` (or `hh:mm:ss` when >= 1 hour).
String formatDuration(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  final hours = safe.inHours;
  final minutes = safe.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
  }
  return '$minutes:$seconds';
}

/// Aggregated cross-rule watch progress snapshot for a single anime.
class AggregatedWatchRecord {
  const AggregatedWatchRecord({
    required this.bangumiItem,
    required this.history,
    required this.episodeNumber,
    required this.episodeName,
    required this.pluginName,
    required this.position,
    required this.duration,
    required this.progressRatio,
    required this.lastWatchTime,
    required this.entryKind,
  });

  final BangumiItem bangumiItem;
  final History history;
  final int episodeNumber;
  final String episodeName;
  final String pluginName;
  final Duration position;
  final Duration? duration;
  final double? progressRatio;
  final DateTime lastWatchTime;
  final String entryKind;
}

/// Aggregates watch history across all video-source rules and stores episode
/// durations in `custom_ui_box` without modifying Kazumi's upstream Hive schema.
class CustomWatchRecordService extends ChangeNotifier {
  CustomWatchRecordService._()
      : _readStore = _defaultReadStore,
        _writeStore = _defaultWriteStore;

  /// Injectable constructor for pure Dart unit tests (no Hive filesystem).
  CustomWatchRecordService.forTest({
    CustomStoreReader? readStore,
    CustomStoreWriter? writeStore,
  })  : _readStore = readStore ?? _noopReadStore,
        _writeStore = writeStore ?? _noopWriteStore;

  static final CustomWatchRecordService instance = CustomWatchRecordService._();

  final CustomStoreReader _readStore;
  final CustomStoreWriter _writeStore;

  final Map<String, int> _lastPersistedDurationSec = {};
  final Map<String, int> _lastPersistedProgressSec = {};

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

  static String durationStorageKey(int bangumiId, int episodeNumber) =>
      'dur_${bangumiId}_$episodeNumber';

  static String progressStorageKey(int bangumiId, int episodeNumber) =>
      'prog_${bangumiId}_$episodeNumber';

  /// Records active playback position & total duration with write throttling.
  ///
  /// Persists duration only when `duration > Duration.zero` and either unseen
  /// or changed by >= 2 seconds; updates stored progress & notifies listeners
  /// at most once per >= 5 seconds of progress delta (or on duration change).
  void recordPlayback(
    PlaybackHistoryIdentity identity,
    Duration progress,
    Duration duration,
  ) {
    if (!identity.canRecord) {
      return;
    }

    final bangumiId = identity.bangumiItem.id;
    final episodeNumber = identity.episodeNumber;
    final key = durationStorageKey(bangumiId, episodeNumber);

    var changed = false;

    if (duration > Duration.zero) {
      final durationSec = duration.inSeconds;
      final prevDurationSec = _lastPersistedDurationSec[key] ??
          getStoredDuration(bangumiId, episodeNumber)?.inSeconds;
      if (prevDurationSec == null || (durationSec - prevDurationSec).abs() >= 2) {
        _lastPersistedDurationSec[key] = durationSec;
        unawaited(_writeStore(key, duration.inMilliseconds));
        changed = true;
      }
    }

    final safeProgress = progress.isNegative ? Duration.zero : progress;
    final progressSec = safeProgress.inSeconds;
    final prevProgressSec = _lastPersistedProgressSec[key];
    if (prevProgressSec == null || (progressSec - prevProgressSec).abs() >= 5) {
      _lastPersistedProgressSec[key] = progressSec;
      unawaited(
        _writeStore(
          progressStorageKey(bangumiId, episodeNumber),
          safeProgress.inMilliseconds,
        ),
      );
      changed = true;
    }

    if (changed) {
      notifyListeners();
    }
  }

  /// Reads the stored total duration for [bangumiId] episode [episodeNumber].
  Duration? getStoredDuration(int bangumiId, int episodeNumber) {
    final raw = _readStore(durationStorageKey(bangumiId, episodeNumber));
    if (raw is int && raw > 0) {
      return Duration(milliseconds: raw);
    }
    return null;
  }

  /// Aggregates across ALL rules (`adapterName`) for [bangumiId] and returns
  /// the newest entry by `lastWatchTime`.
  AggregatedWatchRecord? getLatestForBangumi(
    int bangumiId,
    Iterable<History> histories,
  ) {
    History? newest;
    for (final history in histories) {
      if (history.bangumiItem.id != bangumiId) {
        continue;
      }
      if (newest == null ||
          history.lastWatchTime.isAfter(newest.lastWatchTime)) {
        newest = history;
      }
    }
    if (newest == null) {
      return null;
    }
    return _buildRecord(newest);
  }

  /// Deduplicates [histories] by `bangumiItem.id` (keeping the newest rule
  /// entry per anime), sorts descending by `lastWatchTime`, and returns up to
  /// [limit] records.
  List<AggregatedWatchRecord> getContinueWatching(
    Iterable<History> histories, {
    int limit = 12,
  }) {
    if (limit <= 0) {
      return const [];
    }
    final latestByBangumi = <int, History>{};
    for (final history in histories) {
      final id = history.bangumiItem.id;
      final existing = latestByBangumi[id];
      if (existing == null ||
          history.lastWatchTime.isAfter(existing.lastWatchTime)) {
        latestByBangumi[id] = history;
      }
    }
    final records = latestByBangumi.values.map(_buildRecord).toList()
      ..sort((a, b) => b.lastWatchTime.compareTo(a.lastWatchTime));
    if (records.length <= limit) {
      return records;
    }
    return records.sublist(0, limit);
  }

  /// Formats [duration] as `mm:ss` (or `hh:mm:ss` when >= 1 hour).
  String formatDurationText(Duration duration) => formatDuration(duration);

  AggregatedWatchRecord _buildRecord(History history) {
    final episode = history.lastWatchEpisode;
    final progressEntry = history.progresses[episode];
    final position = progressEntry?.progress ?? Duration.zero;
    final duration = getStoredDuration(history.bangumiItem.id, episode);
    double? ratio;
    if (duration != null && duration.inMilliseconds > 0) {
      ratio = (position.inMilliseconds / duration.inMilliseconds)
          .clamp(0.0, 1.0)
          .toDouble();
    }
    return AggregatedWatchRecord(
      bangumiItem: history.bangumiItem,
      history: history,
      episodeNumber: episode,
      episodeName: history.lastWatchEpisodeName,
      pluginName: history.adapterName,
      position: position,
      duration: duration,
      progressRatio: ratio,
      lastWatchTime: history.lastWatchTime,
      entryKind: HistoryEntryKind.normalize(history.entryKind),
    );
  }
}
