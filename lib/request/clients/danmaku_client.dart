import 'package:dio/dio.dart';
import 'package:kazumi/custom/features/danmaku/custom_danmaku_source_config.dart'; // [CUSTOM-UI]
import 'package:kazumi/request/core/dio_factory.dart';
import 'package:kazumi/request/core/network_error_mapper.dart';
import 'package:kazumi/utils/http_headers.dart';

class DanmakuClient {
  DanmakuClient._();

  static final DanmakuClient instance = DanmakuClient._();

  Future<dynamic> get(
    String url, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic> headers = const {},
    Map<String, dynamic>? authHeadersOverride, // [CUSTOM-UI]
    CancelToken? cancelToken,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final uri = Uri.parse(url);
    // [CUSTOM-UI] Support custom danmaku servers and in-app API credentials.
    final authHeaders = authHeadersOverride ??
        CustomDanmakuSourceConfig.instance.buildAuthHeaders(
          path: uri.path,
          timestamp: timestamp,
        );
    final requestHeaders = <String, dynamic>{
      'user-agent': getRandomUA(),
      'referer': '',
      ...authHeaders,
      ...headers,
    };

    try {
      final response = await DioFactory.apiDio.get(
        url,
        queryParameters: queryParameters,
        options: Options(headers: requestHeaders),
        cancelToken: cancelToken,
      );
      return response.data;
    } on DioException catch (e) {
      throw await NetworkErrorMapper.mapException(e);
    }
  }
}
