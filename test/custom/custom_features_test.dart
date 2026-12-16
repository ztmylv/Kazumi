import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/custom/custom_app_identity.dart';
import 'package:kazumi/custom/custom_update_config.dart';
import 'package:kazumi/custom/features/update_notifier/anime_update_service.dart';
import 'package:kazumi/custom/features/update_notifier/windows_toast_service.dart';
import 'package:kazumi/custom/features/watch_record/watch_record_service.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_module.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/plugins/anti_crawler_config.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/services/update/auto_updater.dart';
import 'package:kazumi/services/update/update_download_source.dart';

BangumiItem _makeBangumi(
  int id, {
  String name = 'Anime',
  String nameCn = '',
  String airDate = '2026-04-01',
}) {
  return BangumiItem(
    id: id,
    type: 2,
    name: name,
    nameCn: nameCn,
    summary: '',
    airDate: airDate,
    airWeekday: 3,
    rank: 0,
    images: const {},
    tags: const [],
    alias: const [],
    ratingScore: 8.0,
    votes: 100,
    votesCount: const [],
    info: '',
  );
}

Plugin _makePlugin(String name, {bool antiCrawlerEnabled = false}) {
  return Plugin.fromTemplate()
    ..name = name
    ..antiCrawlerConfig = AntiCrawlerConfig(
      enabled: antiCrawlerEnabled,
      captchaType: CaptchaType.imageCaptcha,
      captchaImage: '',
      captchaInput: '',
      captchaButton: '',
    );
}

History _makeHistory({
  required BangumiItem bangumi,
  required String adapterName,
  required int episode,
  required DateTime lastWatchTime,
  Duration position = Duration.zero,
  String lastSrc = 'https://example.com/anime/1',
  String episodeName = '第1集',
  String entryKind = HistoryEntryKind.online,
}) {
  final history = History(
    bangumi,
    episode,
    adapterName,
    lastWatchTime,
    lastSrc,
    episodeName,
    entryKind: entryKind,
  );
  history.progresses[episode] = Progress(episode, 0, position.inMilliseconds);
  return history;
}

void main() {
  group('resolveCustomDownloadUrl', () {
    test('returns trimmed browser_download_url for github source', () {
      const asset = {
        'browser_download_url':
            '  https://github.com/ztmylv/Kazumi/releases/download/2.5.0.1/Kazumi_windows_2.5.0.1.zip  ',
      };
      expect(
        resolveCustomDownloadUrl(asset, UpdateDownloadSource.github),
        'https://github.com/ztmylv/Kazumi/releases/download/2.5.0.1/Kazumi_windows_2.5.0.1.zip',
      );
    });

    test('prefers mirror_download_url when non-empty for mirror source', () {
      const asset = {
        'browser_download_url': 'https://github.com/ztmylv/Kazumi/a.zip',
        'mirror_download_url': ' https://mirror.example.com/a.zip ',
      };
      expect(
        resolveCustomDownloadUrl(asset, UpdateDownloadSource.mirror),
        'https://mirror.example.com/a.zip',
      );
    });

    test('synthesizes cdn.gh-proxy.org mirror URL when mirror_download_url missing', () {
      const asset = {
        'browser_download_url':
            'https://github.com/ztmylv/Kazumi/releases/download/2.5.0.1/Kazumi_windows_2.5.0.1.zip',
        'mirror_download_url': '   ',
      };
      expect(
        resolveCustomDownloadUrl(asset, UpdateDownloadSource.mirror),
        'https://cdn.gh-proxy.org/https://github.com/ztmylv/Kazumi/releases/download/2.5.0.1/Kazumi_windows_2.5.0.1.zip',
      );
    });

    test('returns empty string for null or empty asset', () {
      expect(resolveCustomDownloadUrl(null, UpdateDownloadSource.github), '');
      expect(resolveCustomDownloadUrl(null, UpdateDownloadSource.mirror), '');
      expect(
        resolveCustomDownloadUrl(const {}, UpdateDownloadSource.mirror),
        '',
      );
    });
  });

  group('CustomWatchRecordService', () {
    test('aggregates across multiple rules and picks newest lastWatchTime', () {
      final store = <String, dynamic>{};
      final service = CustomWatchRecordService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
      );

      final anime = _makeBangumi(101, name: 'Frieren', nameCn: '葬送的芙莉莲');
      final older = _makeHistory(
        bangumi: anime,
        adapterName: 'RuleA',
        episode: 3,
        lastWatchTime: DateTime(2026, 4, 1, 10),
        position: const Duration(minutes: 5),
      );
      final newer = _makeHistory(
        bangumi: anime,
        adapterName: 'RuleB',
        episode: 4,
        lastWatchTime: DateTime(2026, 4, 2, 12),
        position: const Duration(minutes: 12),
        episodeName: '第4集',
      );

      service.recordPlayback(
        PlaybackHistoryIdentity.online(
          bangumiItem: anime,
          pluginName: 'RuleB',
          episodeNumber: 4,
          episodeTitle: '第4集',
          road: 0,
          onlineBangumiSrc: newer.lastSrc,
          episodePageUrl: '',
        ),
        const Duration(minutes: 12),
        const Duration(minutes: 24),
      );

      final latest = service.getLatestForBangumi(101, [older, newer]);
      expect(latest, isNotNull);
      expect(latest!.pluginName, 'RuleB');
      expect(latest.episodeNumber, 4);
      expect(latest.position, const Duration(minutes: 12));
      expect(latest.duration, const Duration(minutes: 24));
      expect(latest.progressRatio, closeTo(0.5, 0.0001));
    });

    test('clamps progressRatio and throttles small duration changes', () {
      final store = <String, dynamic>{};
      var writeCount = 0;
      final service = CustomWatchRecordService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async {
          writeCount++;
          store[k] = v;
        },
      );

      final anime = _makeBangumi(102, nameCn: '测试番剧');
      final identity = PlaybackHistoryIdentity.online(
        bangumiItem: anime,
        pluginName: 'RuleA',
        episodeNumber: 1,
        episodeTitle: '第1集',
        road: 0,
        onlineBangumiSrc: 'https://example.com/1',
        episodePageUrl: '',
      );

      service.recordPlayback(
        identity,
        const Duration(seconds: 10),
        const Duration(seconds: 100),
      );
      expect(writeCount, 2); // duration + progress

      // Delta < 2s for duration and < 5s for progress -> throttled.
      service.recordPlayback(
        identity,
        const Duration(seconds: 12),
        const Duration(seconds: 101),
      );
      expect(writeCount, 2);

      // Delta >= 2s for duration -> persisted.
      service.recordPlayback(
        identity,
        const Duration(seconds: 12),
        const Duration(seconds: 105),
      );
      expect(writeCount, 3);
      expect(service.getStoredDuration(102, 1), const Duration(seconds: 105));

      // Progress exceeding duration clamps ratio to 1.0.
      final history = _makeHistory(
        bangumi: anime,
        adapterName: 'RuleA',
        episode: 1,
        lastWatchTime: DateTime(2026, 4, 2),
        position: const Duration(seconds: 150),
      );
      final record = service.getLatestForBangumi(102, [history]);
      expect(record?.progressRatio, 1.0);
    });

    test('getContinueWatching deduplicates, sorts descending, and respects limit', () {
      final service = CustomWatchRecordService.forTest();
      final a = _makeBangumi(1, nameCn: 'A');
      final b = _makeBangumi(2, nameCn: 'B');
      final c = _makeBangumi(3, nameCn: 'C');

      final histories = [
        _makeHistory(
          bangumi: a,
          adapterName: 'R1',
          episode: 1,
          lastWatchTime: DateTime(2026, 4, 1),
        ),
        _makeHistory(
          bangumi: a,
          adapterName: 'R2',
          episode: 2,
          lastWatchTime: DateTime(2026, 4, 5),
        ),
        _makeHistory(
          bangumi: b,
          adapterName: 'R1',
          episode: 1,
          lastWatchTime: DateTime(2026, 4, 3),
        ),
        _makeHistory(
          bangumi: c,
          adapterName: 'R1',
          episode: 1,
          lastWatchTime: DateTime(2026, 4, 4),
        ),
      ];

      final list = service.getContinueWatching(histories, limit: 2);
      expect(list.length, 2);
      expect(list[0].bangumiItem.id, 1);
      expect(list[0].pluginName, 'R2');
      expect(list[1].bangumiItem.id, 3);
    });

    test('formatDuration formats mm:ss, hh:mm:ss, and negative durations', () {
      expect(formatDuration(const Duration(seconds: -5)), '00:00');
      expect(formatDuration(const Duration(minutes: 4, seconds: 9)), '04:09');
      expect(
        formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '01:02:03',
      );
    });
  });

  group('WindowsToastService helpers', () {
    test('escapeXml escapes XML control characters', () {
      expect(
        WindowsToastService.escapeXml('A & B <"tag"> \'ok\''),
        'A &amp; B &lt;&quot;tag&quot;&gt; &apos;ok&apos;',
      );
    });

    test('encodePowerShellCommand encodes UTF-16LE base64', () {
      final encoded = WindowsToastService.encodePowerShellCommand('AB');
      expect(base64Decode(encoded), Uint8List.fromList([0x41, 0x00, 0x42, 0x00]));
    });
  });

  group('AnimeUpdateService', () {
    test('prioritizes rule source and deduplicates notified watermarks', () async {
      final store = <String, dynamic>{};
      final toasts = <({String title, String body})>[];
      var currentRuleEps = 5;

      final service = AnimeUpdateService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchRuleRoads: (plugin, src) async => [
          Road(
            name: 'Line1',
            data: List.generate(currentRuleEps, (i) => 'ep${i + 1}'),
            identifier: List.generate(currentRuleEps, (i) => '${i + 1}'),
          ),
        ],
        fetchBangumiAiredCount: (id, now) async => 99,
        showToast: ({required String title, required String body}) async {
          toasts.add((title: title, body: body));
        },
        now: () => DateTime(2026, 4, 10, 12),
      );

      final anime = _makeBangumi(201, nameCn: '药屋少女');
      final watching = [
        CollectedBangumi(anime, DateTime(2026, 4, 1), CollectType.watching.value),
      ];
      final histories = [
        _makeHistory(
          bangumi: anime,
          adapterName: 'RuleOne',
          episode: 4,
          lastWatchTime: DateTime(2026, 4, 9),
        ),
      ];
      final plugins = [_makePlugin('RuleOne')];

      // First check: ep 5 > watched 4 -> detected & toasted.
      final firstNew = await service.checkItems(
        watchingItems: watching,
        histories: histories,
        plugins: plugins,
      );
      expect(firstNew.length, 1);
      expect(firstNew.first.sourceKind, AnimeUpdateSourceKind.ruleSource);
      expect(firstNew.first.latestEpisode, 5);
      expect(firstNew.first.pluginName, 'RuleOne');
      expect(service.unreadCount, 1);
      expect(toasts.length, 1);
      expect(toasts.first.body, contains('药屋少女'));
      expect(toasts.first.body, contains('5'));

      // Mark read and re-check with no new episodes -> 0 newlyDetected, 0 unread, no new toast.
      service.markRead(201);
      expect(service.unreadCount, 0);

      final secondNew = await service.checkItems(
        watchingItems: watching,
        histories: histories,
        plugins: plugins,
      );
      expect(secondNew, isEmpty);
      expect(service.updates.length, 1);
      expect(service.updates.first.isRead, isTrue);
      expect(service.unreadCount, 0);
      expect(toasts.length, 1);

      // New ep 6 drops -> detected again, unread becomes 1, toast fires.
      currentRuleEps = 6;
      final thirdNew = await service.checkItems(
        watchingItems: watching,
        histories: histories,
        plugins: plugins,
      );
      expect(thirdNew.length, 1);
      expect(thirdNew.first.latestEpisode, 6);
      expect(service.unreadCount, 1);
      expect(toasts.length, 2);

      service.markAllRead();
      expect(service.unreadCount, 0);
      expect(service.getUpdateForBangumi(201)?.isRead, isTrue);
    });

    test('falls back to Bangumi when unbound, rule fails, or anti-crawler enabled', () async {
      final store = <String, dynamic>{};
      final animeUnbound = _makeBangumi(301, nameCn: '未绑定番');
      final animeRuleErr = _makeBangumi(302, nameCn: '规则报错番');
      final animeAntiCrawler = _makeBangumi(303, nameCn: '验证码番');
      var antiCrawlerCalled = false;

      final service = AnimeUpdateService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchRuleRoads: (plugin, src) async {
          if (plugin.name == 'CaptchaRule') {
            antiCrawlerCalled = true;
            return [];
          }
          throw Exception('network timeout');
        },
        fetchBangumiAiredCount: (id, now) async => switch (id) {
          301 => 3,
          302 => 7,
          303 => 4,
          _ => 0,
        },
        now: () => DateTime(2026, 4, 10),
      );

      final newly = await service.checkItems(
        watchingItems: [
          CollectedBangumi(animeUnbound, DateTime(2026, 4, 1), CollectType.watching.value),
          CollectedBangumi(animeRuleErr, DateTime(2026, 4, 1), CollectType.watching.value),
          CollectedBangumi(animeAntiCrawler, DateTime(2026, 4, 1), CollectType.watching.value),
        ],
        histories: [
          _makeHistory(
            bangumi: animeRuleErr,
            adapterName: 'BrokenRule',
            episode: 5,
            lastWatchTime: DateTime(2026, 4, 8),
          ),
          _makeHistory(
            bangumi: animeAntiCrawler,
            adapterName: 'CaptchaRule',
            episode: 2,
            lastWatchTime: DateTime(2026, 4, 8),
          ),
        ],
        plugins: [
          _makePlugin('BrokenRule'),
          _makePlugin('CaptchaRule', antiCrawlerEnabled: true),
        ],
        sendWindowsToast: false,
      );

      expect(antiCrawlerCalled, isFalse);
      expect(newly.length, 3);
      expect(
        service.getUpdateForBangumi(301)?.sourceKind,
        AnimeUpdateSourceKind.bangumiFallback,
      );
      expect(service.getUpdateForBangumi(301)?.latestEpisode, 3);
      expect(
        service.getUpdateForBangumi(302)?.sourceKind,
        AnimeUpdateSourceKind.bangumiFallback,
      );
      expect(service.getUpdateForBangumi(302)?.latestEpisode, 7);
      expect(
        service.getUpdateForBangumi(303)?.sourceKind,
        AnimeUpdateSourceKind.bangumiFallback,
      );
      expect(service.getUpdateForBangumi(303)?.latestEpisode, 4);
    });

    test('tracks only current-season calendar anime and ignores old completed anime', () async {
      final store = <String, dynamic>{};
      final checkedBangumiIds = <int>{};
      final currentAnime = _makeBangumi(401, nameCn: '当季新番', airDate: '2026-04-01');
      final twoCourAnime = _makeBangumi(402, nameCn: '跨季连播', airDate: '2026-01-05');
      final oldUnwatched = _makeBangumi(403, nameCn: '已完结老番未看', airDate: '2024-07-01');
      final oldPartiallyWatched = _makeBangumi(404, nameCn: '已完结老番看到一半', airDate: '2025-10-01');

      final service = AnimeUpdateService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchCurrentSeasonIds: () async => {401, 402},
        fetchRuleRoads: (plugin, src) async => [
          Road(
            name: 'Line1',
            data: List.generate(14, (i) => 'ep${i + 1}'),
            identifier: List.generate(14, (i) => '${i + 1}'),
          ),
        ],
        fetchBangumiEpisodeStatus: (id, now) async {
          checkedBangumiIds.add(id);
          return const BangumiEpisodeStatus(
            airedCount: 3,
            totalEpisodes: 12,
            isCompleted: false,
          );
        },
        now: () => DateTime(2026, 4, 10),
      );

      final newly = await service.checkItems(
        watchingItems: [
          CollectedBangumi(currentAnime, DateTime(2026, 4, 1), CollectType.watching.value),
          CollectedBangumi(twoCourAnime, DateTime(2026, 1, 5), CollectType.watching.value),
          CollectedBangumi(oldUnwatched, DateTime(2026, 4, 1), CollectType.watching.value),
          CollectedBangumi(oldPartiallyWatched, DateTime(2026, 1, 1), CollectType.watching.value),
        ],
        histories: [
          _makeHistory(
            bangumi: twoCourAnime,
            adapterName: 'RuleOne',
            episode: 13,
            lastWatchTime: DateTime(2026, 4, 8),
          ),
          _makeHistory(
            bangumi: oldPartiallyWatched,
            adapterName: 'RuleOne',
            episode: 5,
            lastWatchTime: DateTime(2026, 1, 20),
          ),
        ],
        plugins: [_makePlugin('RuleOne')],
        sendWindowsToast: false,
      );

      expect(newly.map((e) => e.bangumiItem.id), unorderedEquals([401, 402]));
      expect(checkedBangumiIds, equals({401}));
      expect(service.getUpdateForBangumi(403), isNull);
      expect(service.getUpdateForBangumi(404), isNull);
    });

    test('falls back to current-season airDate window when calendar is unavailable', () async {
      final store = <String, dynamic>{};
      final earlyPremiere = _makeBangumi(501, nameCn: '三月底提前开播春番', airDate: '2026-03-29');
      final springAnime = _makeBangumi(502, nameCn: '四月春番', airDate: '2026-04-05');
      final winterAnime = _makeBangumi(503, nameCn: '一月冬番', airDate: '2026-01-05');
      final emptyAirDate = _makeBangumi(504, nameCn: '无首播日期', airDate: '');

      final service = AnimeUpdateService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchCurrentSeasonIds: () async => null,
        fetchBangumiEpisodeStatus: (id, now) async => const BangumiEpisodeStatus(
          airedCount: 2,
          totalEpisodes: 12,
          isCompleted: false,
        ),
        now: () => DateTime(2026, 4, 10),
      );

      final newly = await service.checkItems(
        watchingItems: [
          CollectedBangumi(earlyPremiere, DateTime(2026, 4, 1), CollectType.watching.value),
          CollectedBangumi(springAnime, DateTime(2026, 4, 5), CollectType.watching.value),
          CollectedBangumi(winterAnime, DateTime(2026, 1, 5), CollectType.watching.value),
          CollectedBangumi(emptyAirDate, DateTime(2026, 4, 1), CollectType.watching.value),
        ],
        histories: const [],
        plugins: const [],
        sendWindowsToast: false,
      );

      expect(newly.map((e) => e.bangumiItem.id), unorderedEquals([501, 502]));
      expect(service.getUpdateForBangumi(503), isNull);
      expect(service.getUpdateForBangumi(504), isNull);
    });

    test('skips unwatched completed works even if in season, but notifies watched finale', () async {
      final store = <String, dynamic>{};
      final unwatchedBatch = _makeBangumi(601, nameCn: '全集一次性放出未看', airDate: '2026-04-02');
      final watchedFinale = _makeBangumi(602, nameCn: '在追当季番大结局', airDate: '2026-04-01');

      final service = AnimeUpdateService.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchCurrentSeasonIds: () async => {601, 602},
        fetchRuleRoads: (plugin, src) async => [
          Road(
            name: 'Line1',
            data: List.generate(12, (i) => 'ep${i + 1}'),
            identifier: List.generate(12, (i) => '${i + 1}'),
          ),
        ],
        fetchBangumiEpisodeStatus: (id, now) async => const BangumiEpisodeStatus(
          airedCount: 12,
          totalEpisodes: 12,
          isCompleted: true,
        ),
        now: () => DateTime(2026, 6, 20),
      );

      final newly = await service.checkItems(
        watchingItems: [
          CollectedBangumi(unwatchedBatch, DateTime(2026, 4, 2), CollectType.watching.value),
          CollectedBangumi(watchedFinale, DateTime(2026, 4, 1), CollectType.watching.value),
        ],
        histories: [
          // Even if an online history placeholder exists at ep 0 or none exists, unwatched completed is skipped.
          _makeHistory(
            bangumi: watchedFinale,
            adapterName: 'RuleOne',
            episode: 11,
            lastWatchTime: DateTime(2026, 6, 13),
          ),
        ],
        plugins: [_makePlugin('RuleOne')],
        sendWindowsToast: false,
      );

      expect(newly.length, 1);
      expect(newly.first.bangumiItem.id, 602);
      expect(newly.first.latestEpisode, 12);
      expect(service.getUpdateForBangumi(601), isNull);
    });
  });

  group('CustomAppIdentity standalone branding', () {
    test('defines distinct app name, executables, icon assets, and AUMID', () {
      expect(CustomAppIdentity.appName, 'Kazumi Studio');
      expect(CustomAppIdentity.appName, isNot('Kazumi'));
      expect(CustomAppIdentity.windowsExeName, 'kazumi_studio.exe');
      expect(CustomAppIdentity.windowsUpdaterName, 'kazumi_studio_update.exe');
      expect(
        CustomAppIdentity.windowsAppUserModelId,
        'ztmylv.KazumiStudio.Desktop',
      );
      expect(
        CustomAppIdentity.windowsTrayIconAsset,
        'assets/custom/logo/logo_tray.ico',
      );
      expect(
        CustomAppIdentity.roundedLogoAsset,
        'assets/custom/logo/logo_rounded.png',
      );
    });

    test('portable release ZIP matches AutoUpdater windowsPortable asset rule', () {
      const assets = [
        {
          'name': 'KazumiStudio_windows_2.5.0.5.zip',
          'browser_download_url':
              'https://github.com/ztmylv/Kazumi/releases/download/2.5.0.5/KazumiStudio_windows_2.5.0.5.zip',
        },
      ];
      final matched =
          getUpdateAssetForType(assets, InstallationType.windowsPortable);
      expect(matched, isNotNull);
      expect(matched!['name'], 'KazumiStudio_windows_2.5.0.5.zip');
      expect(
        resolveCustomDownloadUrl(matched, UpdateDownloadSource.mirror),
        'https://cdn.gh-proxy.org/https://github.com/ztmylv/Kazumi/releases/download/2.5.0.5/KazumiStudio_windows_2.5.0.5.zip',
      );
    });
  });
}
