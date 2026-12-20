import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/utils/dandan_credentials.dart';

/// Thrown when the official DanDanPlay API is selected without any configured
/// or build-time injected `AppId` / `AppSecret` credentials.
class DanmakuCredentialsMissingException implements Exception {
  const DanmakuCredentialsMissingException([
    this.message = '未配置弹幕接口凭证或自定义弹幕源，请前往「设置 → 弹幕设置 → 弹幕接口源与凭证」配置',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Manages in-app custom DanDanPlay v2 compatible danmaku server URL and
/// optional API credentials stored inside `custom_ui_box`.
class CustomDanmakuSourceConfig extends ChangeNotifier {
  CustomDanmakuSourceConfig._()
      : _readStore = _defaultReadStore,
        _writeStore = _defaultWriteStore,
        _builtInAppId = dandanCredentials['id'] ?? '',
        _builtInAppSecret = dandanCredentials['value'] ?? '';

  /// Injectable constructor for pure Dart unit tests (zero Hive dependency).
  CustomDanmakuSourceConfig.forTest({
    dynamic Function(String key)? readStore,
    Future<void> Function(String key, dynamic value)? writeStore,
    String? builtInAppId,
    String? builtInAppSecret,
  })  : _readStore = readStore ?? _noopReadStore,
        _writeStore = writeStore ?? _noopWriteStore,
        _builtInAppId = builtInAppId ?? '',
        _builtInAppSecret = builtInAppSecret ?? '';

  static final CustomDanmakuSourceConfig instance =
      CustomDanmakuSourceConfig._();

  static const String keyBaseUrl = 'custom_danmaku_base_url';
  static const String keyAppId = 'custom_danmaku_app_id';
  static const String keyAppSecret = 'custom_danmaku_app_secret';

  final dynamic Function(String key) _readStore;
  final Future<void> Function(String key, dynamic value) _writeStore;
  final String _builtInAppId;
  final String _builtInAppSecret;

  static dynamic _defaultReadStore(String key) =>
      CustomStorage.instance.getRaw<dynamic>(key);

  static Future<void> _defaultWriteStore(String key, dynamic value) =>
      CustomStorage.instance.putRaw(key, value);

  static dynamic _noopReadStore(String key) => null;

  static Future<void> _noopWriteStore(String key, dynamic value) async {}

  /// Trims whitespace, strips trailing slashes, and strips an optional
  /// trailing `/api/v2` suffix so endpoints can be appended consistently.
  static String normalizeBaseUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.toLowerCase().endsWith('/api/v2')) {
      value = value.substring(0, value.length - '/api/v2'.length);
      while (value.endsWith('/')) {
        value = value.substring(0, value.length - 1);
      }
    }
    return value;
  }

  /// Validates an optional custom server URL. Empty means official default.
  static String? validateBaseUrl(String raw) {
    final normalized = normalizeBaseUrl(raw);
    if (normalized.isEmpty) return null;
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return '请输入有效的 http:// 或 https:// 服务器地址';
    }
    return null;
  }

  /// Validates that `AppId` and `AppSecret` are either both empty or both set.
  static String? validateCredentials({
    required String appId,
    required String appSecret,
  }) {
    final id = appId.trim();
    final secret = appSecret.trim();
    if (id.isEmpty != secret.isEmpty) {
      return 'AppId 与 AppSecret 需同时填写或同时留空';
    }
    return null;
  }

  /// Computes the DanDanPlay Open Platform SHA-256 + Base64 signature.
  static String computeDandanSignature({
    required String appId,
    required String appSecret,
    required String path,
    required int timestamp,
  }) {
    final data = '$appId$timestamp$path$appSecret';
    final digest = sha256.convert(utf8.encode(data));
    return base64Encode(digest.bytes);
  }

  /// Builds request authentication headers for a given server & credentials.
  ///
  /// Throws [DanmakuCredentialsMissingException] only when targeting the
  /// official DanDanPlay domain without any custom or built-in credentials.
  static Map<String, dynamic> buildAuthHeadersFor({
    required String baseUrl,
    required String appId,
    required String appSecret,
    required String path,
    required int timestamp,
    String builtInAppId = '',
    String builtInAppSecret = '',
  }) {
    final normalizedBase = normalizeBaseUrl(baseUrl);
    final trimmedId = appId.trim();
    final trimmedSecret = appSecret.trim();
    final hasCustomServer = normalizedBase.isNotEmpty;

    final String effectiveId;
    final String effectiveSecret;
    if (trimmedId.isNotEmpty && trimmedSecret.isNotEmpty) {
      effectiveId = trimmedId;
      effectiveSecret = trimmedSecret;
    } else if (!hasCustomServer) {
      effectiveId = builtInAppId.trim();
      effectiveSecret = builtInAppSecret.trim();
    } else {
      effectiveId = '';
      effectiveSecret = '';
    }

    if (effectiveId.isNotEmpty && effectiveSecret.isNotEmpty) {
      return <String, dynamic>{
        'X-Auth': 1,
        'X-AppId': effectiveId,
        'X-Timestamp': timestamp,
        'X-Signature': computeDandanSignature(
          appId: effectiveId,
          appSecret: effectiveSecret,
          path: path,
          timestamp: timestamp,
        ),
      };
    }

    if (!hasCustomServer) {
      throw const DanmakuCredentialsMissingException();
    }

    return const <String, dynamic>{};
  }

  String _readString(String key) {
    final raw = _readStore(key);
    return raw is String ? raw : '';
  }

  String get customBaseUrl => normalizeBaseUrl(_readString(keyBaseUrl));

  String get customAppId => _readString(keyAppId).trim();

  String get customAppSecret => _readString(keyAppSecret).trim();

  bool get hasCustomServer => customBaseUrl.isNotEmpty;

  bool get hasCustomCredentials =>
      customAppId.isNotEmpty && customAppSecret.isNotEmpty;

  bool get hasBuiltInCredentials =>
      _builtInAppId.trim().isNotEmpty && _builtInAppSecret.trim().isNotEmpty;

  bool get isOfficialMissingCredentials =>
      !hasCustomServer && !hasCustomCredentials && !hasBuiltInCredentials;

  String get effectiveBaseUrl =>
      hasCustomServer ? customBaseUrl : ApiEndpoints.dandanAPIDomain;

  String get statusSummary {
    if (hasCustomServer) {
      return '自定义服务器 · $customBaseUrl${hasCustomCredentials ? '（已启用签名）' : ''}';
    }
    if (hasCustomCredentials) {
      return '官方弹弹play · 已配置自定义凭证';
    }
    if (hasBuiltInCredentials) {
      return '官方弹弹play · 内置构建凭证';
    }
    return '未配置弹幕源（点击配置自定义服务器或 API 凭证）';
  }

  Map<String, dynamic> buildAuthHeaders({
    required String path,
    required int timestamp,
  }) {
    return buildAuthHeadersFor(
      baseUrl: customBaseUrl,
      appId: customAppId,
      appSecret: customAppSecret,
      path: path,
      timestamp: timestamp,
      builtInAppId: _builtInAppId,
      builtInAppSecret: _builtInAppSecret,
    );
  }

  /// Validates, normalizes, and persists custom danmaku source preferences.
  Future<void> save({
    required String baseUrl,
    required String appId,
    required String appSecret,
  }) async {
    final urlError = validateBaseUrl(baseUrl);
    if (urlError != null) {
      throw FormatException(urlError);
    }
    final credError = validateCredentials(appId: appId, appSecret: appSecret);
    if (credError != null) {
      throw FormatException(credError);
    }

    final normalizedUrl = normalizeBaseUrl(baseUrl);
    final trimmedId = appId.trim();
    final trimmedSecret = appSecret.trim();

    await _writeStore(keyBaseUrl, normalizedUrl.isEmpty ? null : normalizedUrl);
    await _writeStore(keyAppId, trimmedId.isEmpty ? null : trimmedId);
    await _writeStore(
      keyAppSecret,
      trimmedSecret.isEmpty ? null : trimmedSecret,
    );
    notifyListeners();
  }

  /// Clears all custom danmaku source settings and reverts to defaults.
  Future<void> reset() async {
    await _writeStore(keyBaseUrl, null);
    await _writeStore(keyAppId, null);
    await _writeStore(keyAppSecret, null);
    notifyListeners();
  }

  /// Decodes a JSON response payload that may be a decoded `Map` or a raw JSON
  /// `String` from third-party DanDanPlay v2 servers.
  static Map<String, dynamic> decodeJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    if (raw is String) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    }
    throw const FormatException('弹幕接口返回格式无效');
  }

  static int? _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      return int.tryParse(value.trim());
    }
    return null;
  }

  /// Normalizes `/api/v2/bangumi/{id}` and `/api/v2/bangumi/bgmtv/{id}`
  /// payloads from official or third-party servers.
  static Map<String, dynamic> normalizeEpisodeResponseJson(dynamic raw) {
    final map = decodeJsonMap(raw);
    final rawBangumi = map['bangumi'];
    final bangumiMap = rawBangumi is Map
        ? Map<String, dynamic>.from(rawBangumi)
        : <String, dynamic>{};

    final animeId = _parseInt(bangumiMap['animeId']) ?? 0;
    final rawEpisodes = bangumiMap['episodes'];
    final normalizedEpisodes = <Map<String, dynamic>>[];
    if (rawEpisodes is List) {
      for (final item in rawEpisodes) {
        if (item is! Map) continue;
        final episodeId = _parseInt(item['episodeId']);
        if (episodeId == null) continue;
        normalizedEpisodes.add(<String, dynamic>{
          'episodeId': episodeId,
          'episodeTitle': item['episodeTitle']?.toString() ?? '',
        });
      }
    }

    return <String, dynamic>{
      'bangumi': <String, dynamic>{
        'animeId': animeId,
        'episodes': normalizedEpisodes,
      },
      'errorCode': _parseInt(map['errorCode']) ?? 0,
      'success': map['success'] is bool ? map['success'] : true,
      'errorMessage': map['errorMessage']?.toString() ?? '',
    };
  }

  /// Normalizes `/api/v2/search/episodes` payloads from official or third-party
  /// servers, skipping malformed entries missing a valid `animeId`.
  static Map<String, dynamic> normalizeSearchResponseJson(dynamic raw) {
    final map = decodeJsonMap(raw);
    final rawAnimes = map['animes'];
    final normalizedAnimes = <Map<String, dynamic>>[];
    if (rawAnimes is List) {
      for (final item in rawAnimes) {
        if (item is! Map) continue;
        final animeId = _parseInt(item['animeId']);
        if (animeId == null) continue;
        normalizedAnimes.add(<String, dynamic>{
          'animeId': animeId,
          'animeTitle': item['animeTitle']?.toString() ?? '',
          'typeDescription': item['typeDescription']?.toString() ?? '',
        });
      }
    }

    return <String, dynamic>{
      'animes': normalizedAnimes,
      'hasMore': map['hasMore'] is bool ? map['hasMore'] : false,
    };
  }

  /// Normalizes `/api/v2/comment/{episodeId}` payloads, appending `,DanDan`
  /// when a third-party server omits the 4th source segment of `p`.
  static List<Map<String, dynamic>> normalizeCommentsJson(dynamic raw) {
    final map = decodeJsonMap(raw);
    final rawComments = map['comments'];
    if (rawComments is! List) {
      return const <Map<String, dynamic>>[];
    }

    final normalized = <Map<String, dynamic>>[];
    for (final item in rawComments) {
      if (item is! Map) continue;
      final message = item['m'];
      final paramsRaw = item['p'];
      if (message is! String || message.isEmpty || paramsRaw is! String) {
        continue;
      }
      final parts = paramsRaw.split(',');
      if (parts.length < 3) continue;
      if (double.tryParse(parts[0].trim()) == null ||
          int.tryParse(parts[1].trim()) == null ||
          int.tryParse(parts[2].trim()) == null) {
        continue;
      }
      final safeParams = parts.length == 3
          ? '${parts[0].trim()},${parts[1].trim()},${parts[2].trim()},DanDan'
          : paramsRaw;
      normalized.add(<String, dynamic>{
        'm': message,
        'p': safeParams,
      });
    }
    return normalized;
  }
}
