import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/custom/features/danmaku/custom_danmaku_source_config.dart';
import 'package:kazumi/custom/pages/custom_danmaku_source_page.dart';
import 'package:kazumi/modules/danmaku/danmaku_episode_response.dart';
import 'package:kazumi/modules/danmaku/danmaku_module.dart';
import 'package:kazumi/modules/danmaku/danmaku_search_response.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);
  final Directory root;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

void main() {
  group('CustomDanmakuSourceConfig URL & credential validation', () {
    test('normalizeBaseUrl trims slashes and trailing /api/v2', () {
      expect(CustomDanmakuSourceConfig.normalizeBaseUrl(''), '');
      expect(CustomDanmakuSourceConfig.normalizeBaseUrl('   '), '');
      expect(
        CustomDanmakuSourceConfig.normalizeBaseUrl(
          ' https://danmu.example.com/token/ ',
        ),
        'https://danmu.example.com/token',
      );
      expect(
        CustomDanmakuSourceConfig.normalizeBaseUrl(
          'https://danmu.example.com/token/api/v2/',
        ),
        'https://danmu.example.com/token',
      );
      expect(
        CustomDanmakuSourceConfig.normalizeBaseUrl(
          'https://danmu.example.com/API/V2///',
        ),
        'https://danmu.example.com',
      );
    });

    test('validateBaseUrl accepts empty or http/https and rejects invalid', () {
      expect(CustomDanmakuSourceConfig.validateBaseUrl(''), isNull);
      expect(
        CustomDanmakuSourceConfig.validateBaseUrl('http://127.0.0.1:9321'),
        isNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateBaseUrl(
          'https://danmu.example.com/token/api/v2',
        ),
        isNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateBaseUrl('ftp://danmu.example.com'),
        isNotNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateBaseUrl('not-a-url'),
        isNotNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateBaseUrl('https://'),
        isNotNull,
      );
    });

    test('validateCredentials requires both empty or both provided', () {
      expect(
        CustomDanmakuSourceConfig.validateCredentials(
          appId: '',
          appSecret: '',
        ),
        isNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateCredentials(
          appId: 'id123',
          appSecret: 'secret456',
        ),
        isNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateCredentials(
          appId: 'id123',
          appSecret: '',
        ),
        isNotNull,
      );
      expect(
        CustomDanmakuSourceConfig.validateCredentials(
          appId: '',
          appSecret: 'secret456',
        ),
        isNotNull,
      );
    });
  });

  group('CustomDanmakuSourceConfig.buildAuthHeadersFor', () {
    test('official domain uses built-in creds when custom creds empty', () {
      final headers = CustomDanmakuSourceConfig.buildAuthHeadersFor(
        baseUrl: '',
        appId: '',
        appSecret: '',
        path: '/api/v2/search/episodes',
        timestamp: 1700000000,
        builtInAppId: 'builtin-id',
        builtInAppSecret: 'builtin-secret',
      );
      expect(headers['X-Auth'], 1);
      expect(headers['X-AppId'], 'builtin-id');
      expect(headers['X-Timestamp'], 1700000000);
      expect(
        headers['X-Signature'],
        CustomDanmakuSourceConfig.computeDandanSignature(
          appId: 'builtin-id',
          appSecret: 'builtin-secret',
          path: '/api/v2/search/episodes',
          timestamp: 1700000000,
        ),
      );
    });

    test('official domain prefers custom creds over built-in creds', () {
      final headers = CustomDanmakuSourceConfig.buildAuthHeadersFor(
        baseUrl: '',
        appId: 'custom-id',
        appSecret: 'custom-secret',
        path: '/api/v2/comment/1001',
        timestamp: 1700000123,
        builtInAppId: 'builtin-id',
        builtInAppSecret: 'builtin-secret',
      );
      expect(headers['X-AppId'], 'custom-id');
      expect(
        headers['X-Signature'],
        CustomDanmakuSourceConfig.computeDandanSignature(
          appId: 'custom-id',
          appSecret: 'custom-secret',
          path: '/api/v2/comment/1001',
          timestamp: 1700000123,
        ),
      );
    });

    test('official domain without any creds throws missing exception', () {
      expect(
        () => CustomDanmakuSourceConfig.buildAuthHeadersFor(
          baseUrl: '',
          appId: '',
          appSecret: '',
          path: '/api/v2/search/episodes',
          timestamp: 1700000000,
        ),
        throwsA(isA<DanmakuCredentialsMissingException>()),
      );
    });

    test('custom server without creds returns empty headers map', () {
      final headers = CustomDanmakuSourceConfig.buildAuthHeadersFor(
        baseUrl: 'https://danmu.example.com/token/api/v2/',
        appId: '',
        appSecret: '',
        path: '/token/api/v2/search/episodes',
        timestamp: 1700000000,
        builtInAppId: 'builtin-id',
        builtInAppSecret: 'builtin-secret',
      );
      expect(headers, isEmpty);
    });

    test('custom server with custom creds emits signed headers', () {
      final headers = CustomDanmakuSourceConfig.buildAuthHeadersFor(
        baseUrl: 'https://danmu.example.com',
        appId: 'my-id',
        appSecret: 'my-secret',
        path: '/api/v2/search/episodes',
        timestamp: 1700000500,
      );
      expect(headers['X-Auth'], 1);
      expect(headers['X-AppId'], 'my-id');
      expect(headers['X-Timestamp'], 1700000500);
      expect(
        headers['X-Signature'],
        CustomDanmakuSourceConfig.computeDandanSignature(
          appId: 'my-id',
          appSecret: 'my-secret',
          path: '/api/v2/search/episodes',
          timestamp: 1700000500,
        ),
      );
    });
  });

  group('CustomDanmakuSourceConfig state persistence', () {
    test('save and reset persist values and notify listeners', () async {
      final store = <String, dynamic>{};
      var notifications = 0;
      final config = CustomDanmakuSourceConfig.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async {
          if (v == null) {
            store.remove(k);
          } else {
            store[k] = v;
          }
        },
      )..addListener(() => notifications++);

      expect(config.isOfficialMissingCredentials, isTrue);
      expect(config.effectiveBaseUrl, ApiEndpoints.dandanAPIDomain);

      await config.save(
        baseUrl: 'https://danmu.example.com/token/api/v2/',
        appId: ' id-1 ',
        appSecret: ' sec-1 ',
      );
      expect(notifications, 1);
      expect(config.customBaseUrl, 'https://danmu.example.com/token');
      expect(config.effectiveBaseUrl, 'https://danmu.example.com/token');
      expect(config.hasCustomServer, isTrue);
      expect(config.hasCustomCredentials, isTrue);
      expect(config.isOfficialMissingCredentials, isFalse);
      expect(config.statusSummary, contains('已启用签名'));

      await config.reset();
      expect(notifications, 2);
      expect(config.hasCustomServer, isFalse);
      expect(config.hasCustomCredentials, isFalse);
      expect(config.isOfficialMissingCredentials, isTrue);
      expect(store, isEmpty);
    });
  });

  group('CustomDanmakuSourceConfig JSON normalization', () {
    test('normalizeEpisodeResponseJson handles stringified JSON and nulls', () {
      final raw = jsonEncode({
        'bangumi': {
          'animeId': '18421',
          'episodes': [
            {'episodeId': '184210001', 'episodeTitle': '第1话'},
            {'episodeTitle': 'missing id skipped'},
          ],
        },
        'errorMessage': null,
      });
      final normalized =
          CustomDanmakuSourceConfig.normalizeEpisodeResponseJson(raw);
      final response = DanmakuEpisodeResponse.fromJson(normalized);
      expect(response.bangumiId, 18421);
      expect(response.episodes.length, 1);
      expect(response.episodes.first.episodeId, 184210001);
      expect(response.episodes.first.episodeTitle, '第1话');
      expect(response.errorMessage, '');
    });

    test('normalizeSearchResponseJson fills defaults and skips malformed', () {
      final normalized = CustomDanmakuSourceConfig.normalizeSearchResponseJson({
        'animes': [
          {'animeId': '99', 'animeTitle': '葬送的芙莉莲'},
          {'animeTitle': 'no id'},
        ],
      });
      final response = DanmakuSearchResponse.fromJson(normalized);
      expect(response.hasMore, isFalse);
      expect(response.animes.length, 1);
      expect(response.animes.first.animeId, 99);
      expect(response.animes.first.typeDescription, '');
    });

    test('normalizeCommentsJson appends source for 3-part p and handles null', () {
      expect(
        CustomDanmakuSourceConfig.normalizeCommentsJson({'comments': null}),
        isEmpty,
      );
      final normalized = CustomDanmakuSourceConfig.normalizeCommentsJson({
        'comments': [
          {'m': '三条参数弹幕', 'p': '12.5,1,16777215'},
          {'m': '完整参数弹幕', 'p': '20.0,5,16711680,BiliBili'},
          {'m': '', 'p': '1.0,1,16777215'},
          {'m': 'bad params', 'p': 'not-a-time,1,16777215'},
          {'m': 'too short', 'p': '1.0,1'},
        ],
      });
      expect(normalized.length, 2);
      final first = DanmakuEntry.fromJson(normalized[0]);
      final second = DanmakuEntry.fromJson(normalized[1]);
      expect(first.message, '三条参数弹幕');
      expect(first.source, 'DanDan');
      expect(second.source, 'BiliBili');
    });
  });

  group('CustomDanmakuSourcePage widget', () {
    late Directory root;
    final original = PathProviderPlatform.instance;

    setUpAll(() async {
      root = await Directory.systemTemp.createTemp('kazumi_danmaku_src_test_');
      PathProviderPlatform.instance = _TestPaths(root);
      Hive.init(root.path);
      await GStorage.init();
    });

    tearDownAll(() async {
      await Hive.close();
      PathProviderPlatform.instance = original;
      await root.delete(recursive: true);
    });

    testWidgets('validates invalid URL and saves valid custom server URL', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = <String, dynamic>{};
      final config = CustomDanmakuSourceConfig.forTest(
        readStore: (k) => store[k],
        writeStore: (k, v) async {
          if (v == null) {
            store.remove(k);
          } else {
            store[k] = v;
          }
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CustomDanmakuSourcePage(config: config),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('当前弹幕接口状态'), findsOneWidget);
      expect(find.text('未配置凭证'), findsOneWidget);

      final urlField = find.byType(TextField).first;
      await tester.enterText(urlField, 'invalid-url');
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();

      expect(find.text('请输入有效的 http:// 或 https:// 服务器地址'), findsOneWidget);
      expect(config.hasCustomServer, isFalse);

      await tester.enterText(
        urlField,
        'https://danmu.example.com/token/api/v2/',
      );
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();

      expect(config.customBaseUrl, 'https://danmu.example.com/token');
      expect(find.text('自定义服务器'), findsOneWidget);
      expect(find.text('无签名直连'), findsOneWidget);
      expect(find.text('已保存弹幕接口配置，后续播放与搜索立即生效。'), findsOneWidget);
    });
  });
}
