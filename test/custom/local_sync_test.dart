import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_discovery.dart';
import 'package:kazumi/custom/features/local_sync/local_kazumi_sync_service.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/download/download_module.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/search/search_history_module.dart';
import 'package:kazumi/services/storage/settings_keys.dart';
import 'package:path/path.dart' as p;

BangumiItem _makeAnime(int id, {String name = 'Anime'}) {
  return BangumiItem(
    id: id,
    type: 2,
    name: name,
    nameCn: name,
    summary: '',
    airDate: '2026-04-01',
    airWeekday: 1,
    rank: 0,
    images: const {},
    tags: const [],
    alias: const [],
    ratingScore: 8.5,
    votes: 100,
    votesCount: const [],
    info: '',
  );
}

void main() {
  group('LocalKazumiSyncMerge settings allow/exclude filter', () {
    test('excludes ALL theme, interface, custom_*, and device-local keys', () {
      for (final key in SettingsKeys.byGroup(SettingGroup.theme)) {
        expect(
          LocalKazumiSyncMerge.isSyncableSettingKey(key.name),
          isFalse,
          reason: 'Theme key ${key.name} must not sync',
        );
      }
      for (final key in SettingsKeys.byGroup(SettingGroup.interface)) {
        expect(
          LocalKazumiSyncMerge.isSyncableSettingKey(key.name),
          isFalse,
          reason: 'Interface key ${key.name} must not sync',
        );
      }
      expect(LocalKazumiSyncMerge.isSyncableSettingKey('custom_ui_enabled'), isFalse);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey('onboardingCompleted'), isFalse);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey('historySyncDeviceId'), isFalse);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey('danmakuShieldSyncState'), isFalse);
    });

    test('includes player, danmaku, proxy, webdav, bangumi, download keys', () {
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.hardwareDecoder.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.defaultPlaySpeed.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.danmakuOpacity.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.proxyEnable.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.proxyUrl.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.webDavEnable.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.bangumiAccessToken.name), isTrue);
      expect(LocalKazumiSyncMerge.isSyncableSettingKey(SettingsKeys.downloadDirectory.name), isTrue);
    });

    test('3-way settings merge imports peer on first sync and propagates edits cleanly', () {
      // First sync (empty baseline): peer non-UI values win, UI keys ignored.
      final first = LocalKazumiSyncMerge.mergeSettings(
        local: {
          'defaultPlaySpeed': 1.0,
          'themeMode': 'light',
          'custom_bg': 'solid',
        },
        peer: {
          'defaultPlaySpeed': 1.5,
          'proxyUrl': 'http://127.0.0.1:7890',
          'themeMode': 'dark',
        },
        lastSynced: const {},
        peerIsNewer: false,
      );
      expect(first['defaultPlaySpeed'], 1.5);
      expect(first['proxyUrl'], 'http://127.0.0.1:7890');
      expect(first.containsKey('themeMode'), isFalse);
      expect(first.containsKey('custom_bg'), isFalse);

      // Subsequent sync: local edited defaultPlaySpeed, peer edited proxyUrl.
      final second = LocalKazumiSyncMerge.mergeSettings(
        local: {
          'defaultPlaySpeed': 2.0,
          'proxyUrl': 'http://127.0.0.1:7890',
        },
        peer: {
          'defaultPlaySpeed': 1.5,
          'proxyUrl': 'http://127.0.0.1:10809',
        },
        lastSynced: first,
        peerIsNewer: false,
      );
      expect(second['defaultPlaySpeed'], 2.0);
      expect(second['proxyUrl'], 'http://127.0.0.1:10809');
    });
  });

  group('LocalKazumiSyncMerge histories', () {
    test('merges per-episode progress by newest timestamp and latest header', () {
      final anime = _makeAnime(42, name: 'Frieren');
      final local = History(
        anime,
        3,
        'RuleA',
        DateTime(2026, 4, 10, 10),
        'https://example.com/a',
        '第3集',
      );
      local.progresses[2] = Progress(2, 0, 50000, updatedAtMs: 2000);
      local.progresses[3] = Progress(3, 0, 12000, updatedAtMs: 5000);

      final peer = History(
        anime,
        4,
        'RuleA',
        DateTime(2026, 4, 11, 10),
        'https://example.com/a',
        '第4集',
      );
      peer.progresses[2] = Progress(2, 0, 90000, updatedAtMs: 3000);
      peer.progresses[4] = Progress(4, 0, 30000, updatedAtMs: 6000);

      final merged = LocalKazumiSyncMerge.mergeHistories(
        local: [local],
        peer: [peer],
      );
      expect(merged.length, 1);
      final item = merged.values.first;
      expect(item.lastWatchEpisode, 4);
      expect(item.progresses[2]?.progress.inMilliseconds, 90000);
      expect(item.progresses[3]?.progress.inMilliseconds, 12000);
      expect(item.progresses[4]?.progress.inMilliseconds, 30000);
    });
  });

  group('LocalKazumiSyncMerge plugins JSON 3-way merge', () {
    test('keeps higher versions and propagates deletions after baseline', () {
      final merged = LocalKazumiSyncMerge.mergePluginsJson(
        local: [
          {'name': 'RuleA', 'version': '1.2'},
          {'name': 'RuleLocalOnly', 'version': '1.0'},
        ],
        peer: [
          {'name': 'RuleA', 'version': '1.5'},
          {'name': 'RuleDeletedLocally', 'version': '1.0'},
          {'name': 'RuleNewOnPeer', 'version': '1.0'},
        ],
        lastSyncedNames: {'rulea', 'ruledeletedlocally'},
        peerIsNewer: false,
      );

      final byName = {for (final p in merged) p['name']: p['version']};
      expect(byName['RuleA'], '1.5');
      expect(byName['RuleLocalOnly'], '1.0');
      expect(byName['RuleNewOnPeer'], '1.0');
      expect(byName.containsKey('RuleDeletedLocally'), isFalse);
    });
  });

  group('LocalKazumiSyncMerge downloads, shield, and search history', () {
    test('prefers completed episodes and merges distinct episodes', () {
      final localRec = DownloadRecord(
        10,
        'AnimeX',
        'cover.jpg',
        'RuleA',
        {
          1: DownloadEpisode(
            1,
            'Ep1',
            0,
            DownloadStatus.paused,
            0.5,
            100,
            50,
            r'C:\dl\ep1.m3u8',
            r'C:\dl',
            'https://a/1.m3u8',
            null,
            '',
            500,
            '',
          ),
        },
        DateTime(2026, 4, 1),
      );
      final peerRec = DownloadRecord(
        10,
        'AnimeX',
        'cover.jpg',
        'RuleA',
        {
          1: DownloadEpisode(
            1,
            'Ep1',
            0,
            DownloadStatus.completed,
            1.0,
            100,
            100,
            r'C:\dl\ep1.m3u8',
            r'C:\dl',
            'https://a/1.m3u8',
            DateTime(2026, 4, 2),
            '',
            1000,
            '',
          ),
          2: DownloadEpisode(
            2,
            'Ep2',
            0,
            DownloadStatus.completed,
            1.0,
            80,
            80,
            r'C:\dl\ep2.m3u8',
            r'C:\dl',
            'https://a/2.m3u8',
            DateTime(2026, 4, 3),
            '',
            900,
            '',
          ),
        },
        DateTime(2026, 4, 2),
      );

      final merged = LocalKazumiSyncMerge.mergeDownloads(
        local: [localRec],
        peer: [peerRec],
      );
      expect(merged.length, 1);
      final rec = merged.values.first;
      expect(rec.episodes.length, 2);
      expect(rec.episodes[1]?.status, DownloadStatus.completed);
      expect(rec.episodes[2]?.status, DownloadStatus.completed);
    });

    test('merges shield keywords and search history cleanly', () {
      final shields = LocalKazumiSyncMerge.mergeStringSet(
        local: ['spoiler', 'newLocal'],
        peer: ['spoiler', 'removedLocally', 'newPeer'],
        lastSynced: {'spoiler', 'removedLocally'},
      );
      expect(shields, ['newLocal', 'newPeer', 'spoiler']);

      final searches = LocalKazumiSyncMerge.mergeSearchHistories(
        local: [SearchHistory('Frieren', 100), SearchHistory('A', 50)],
        peer: [SearchHistory('Frieren', 200), SearchHistory('B', 150)],
        maxItems: 2,
      );
      expect(searches.map((e) => e.keyword).toList(), ['Frieren', 'B']);
      expect(searches.first.timestamp, 200);
    });
  });

  group('LocalKazumiDiscovery.normalizeCandidateDir', () {
    test('normalizes hive subfolder and excludes self directory', () async {
      final tempRoot = await Directory.systemTemp.createTemp('kazumi_sync_test_');
      try {
        final peerRoot = Directory(p.join(tempRoot.path, 'kazumi'));
        final peerHive = Directory(p.join(peerRoot.path, 'hive'));
        await peerHive.create(recursive: true);

        final selfRoot = Directory(p.join(tempRoot.path, 'kazumi_custom'));
        await Directory(p.join(selfRoot.path, 'hive')).create(recursive: true);

        final fromRoot = await LocalKazumiDiscovery.normalizeCandidateDir(
          peerRoot.path,
          selfDataDirOverride: selfRoot.path,
        );
        expect(fromRoot, p.normalize(peerRoot.path));

        final fromHive = await LocalKazumiDiscovery.normalizeCandidateDir(
          peerHive.path,
          selfDataDirOverride: selfRoot.path,
        );
        expect(fromHive, p.normalize(peerRoot.path));

        final rejectedSelf = await LocalKazumiDiscovery.normalizeCandidateDir(
          selfRoot.path,
          selfDataDirOverride: selfRoot.path,
        );
        expect(rejectedSelf, isNull);
      } finally {
        await tempRoot.delete(recursive: true);
      }
    });
  });
}
