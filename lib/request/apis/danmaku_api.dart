import 'package:kazumi/custom/features/danmaku/custom_danmaku_source_config.dart'; // [CUSTOM-UI]
import 'package:kazumi/modules/danmaku/danmaku_ch_convert.dart';
import 'package:kazumi/modules/danmaku/danmaku_episode_response.dart';
import 'package:kazumi/modules/danmaku/danmaku_module.dart';
import 'package:kazumi/modules/danmaku/danmaku_search_response.dart';
import 'package:kazumi/request/clients/danmaku_client.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/dandan_credentials.dart'; // [CUSTOM-UI]

class DanmakuApi {
  static final DanmakuClient _client = DanmakuClient.instance;

  // [CUSTOM-UI] Allow switching to a custom DanDanPlay v2 compatible domain.
  static String get _baseDomain =>
      CustomDanmakuSourceConfig.instance.effectiveBaseUrl;

  static Future<int> getDanDanBangumiIDByBgmBangumiID(int bgmBangumiID) async {
    final path = ApiEndpoints.formatUrl(
      ApiEndpoints.dandanAPIInfoByBgmBangumiId,
      [bgmBangumiID],
    );
    final endPoint = _baseDomain + path;
    final jsonData = await _client.get(endPoint);
    return DanmakuEpisodeResponse.fromJson(
      CustomDanmakuSourceConfig.normalizeEpisodeResponseJson(jsonData),
    ).bangumiId;
  }

  static Future<DanmakuEpisodeResponse> getDanDanEpisodesByDanDanBangumiID(
    int bangumiID,
  ) async {
    final path = ApiEndpoints.dandanAPIInfo + bangumiID.toString();
    final endPoint = _baseDomain + path;
    final jsonData = await _client.get(endPoint);
    return DanmakuEpisodeResponse.fromJson(
      CustomDanmakuSourceConfig.normalizeEpisodeResponseJson(jsonData),
    );
  }

  // v2 episode search avoids the anime search's 25-result cap.
  // Fetch full episode lists separately; search results can truncate them.
  static Future<DanmakuSearchResponse> searchAnimes(String title) async {
    final endPoint = _baseDomain + ApiEndpoints.dandanAPISearchEpisodes;
    final jsonData = await _client.get(
      endPoint,
      queryParameters: {'anime': title, 'v2': 'true'},
    );
    return DanmakuSearchResponse.fromJson(
      CustomDanmakuSourceConfig.normalizeSearchResponseJson(jsonData),
    );
  }

  // [CUSTOM-UI] Verify draft custom danmaku server / credentials before saving.
  static Future<DanmakuSearchResponse> testSearchWithConfig({
    required String baseUrl,
    required String appId,
    required String appSecret,
    String keyword = '葬送的芙莉莲',
  }) async {
    final normalized = CustomDanmakuSourceConfig.normalizeBaseUrl(baseUrl);
    final domain =
        normalized.isNotEmpty ? normalized : ApiEndpoints.dandanAPIDomain;
    final endPoint = domain + ApiEndpoints.dandanAPISearchEpisodes;
    final uri = Uri.parse(endPoint);
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final authHeaders = CustomDanmakuSourceConfig.buildAuthHeadersFor(
      baseUrl: normalized,
      appId: appId,
      appSecret: appSecret,
      path: uri.path,
      timestamp: timestamp,
      builtInAppId: dandanCredentials['id'] ?? '',
      builtInAppSecret: dandanCredentials['value'] ?? '',
    );
    final jsonData = await _client.get(
      endPoint,
      queryParameters: {'anime': keyword, 'v2': 'true'},
      authHeadersOverride: authHeaders,
    );
    return DanmakuSearchResponse.fromJson(
      CustomDanmakuSourceConfig.normalizeSearchResponseJson(jsonData),
    );
  }

  static Future<List<DanmakuEntry>> getDanDanmaku(
    int bangumiID,
    int episode,
  ) async {
    if (bangumiID == 0) {
      return [];
    }
    // Automatic matching relies on an undocumented episode ID convention.
    return _getComments('$bangumiID${episode.toString().padLeft(4, '0')}');
  }

  static Future<List<DanmakuEntry>> getDanDanmakuByEpisodeID(int episodeID) =>
      _getComments(episodeID.toString());

  static Future<List<DanmakuEntry>> _getComments(String episodeID) async {
    final endPoint = '$_baseDomain${ApiEndpoints.dandanAPIComment}$episodeID';
    final conversion = DanmakuChConvert.fromValue(
      GStorage.getSetting(SettingsKeys.danmakuChConvert),
    );
    KazumiLogger().i('Danmaku: final request URL $endPoint');
    final jsonData = await _client.get(
      endPoint,
      queryParameters: {
        'withRelated': 'true',
        'chConvert': conversion.value.toString(),
      },
    );
    final comments = CustomDanmakuSourceConfig.normalizeCommentsJson(jsonData);
    return [for (final comment in comments) DanmakuEntry.fromJson(comment)];
  }
}
