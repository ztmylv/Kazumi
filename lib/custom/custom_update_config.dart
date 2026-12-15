import 'package:kazumi/services/update/update_download_source.dart';

/// Custom release repository (`<owner>/<repo>`) for in-app auto-updates.
const String customReleaseRepo = 'ztmylv/Kazumi';

/// GitHub Releases API endpoint for fetching the latest custom build.
const String customLatestReleaseApi =
    'https://api.github.com/repos/$customReleaseRepo/releases/latest';

/// Human-readable GitHub Releases page for browser fallbacks.
const String customReleasesPageUrl =
    'https://github.com/$customReleaseRepo/releases';

/// Optional build-time version override (e.g. `2.5.0.1`) injected via
/// `--dart-define=CUSTOM_APP_VERSION=2.5.0.1` so `pubspec.yaml` stays
/// untouched for conflict-free upstream merges.
const String customVersionOverride =
    String.fromEnvironment('CUSTOM_APP_VERSION');

const String _customMirrorPrefix = 'https://cdn.gh-proxy.org/';

/// Resolves the download URL for a GitHub Release asset.
///
/// For [UpdateDownloadSource.github], returns `browser_download_url`.
/// For [UpdateDownloadSource.mirror], returns `mirror_download_url` when
/// present and non-empty; otherwise synthesizes a `cdn.gh-proxy.org` mirror
/// URL from `browser_download_url` so raw GitHub Releases API responses
/// support both direct and mirrored downloads.
String resolveCustomDownloadUrl(
  Map<String, dynamic>? asset,
  UpdateDownloadSource source,
) {
  final browserUrl = _readTrimmedUrl(asset?['browser_download_url']);
  return switch (source) {
    UpdateDownloadSource.github => browserUrl,
    UpdateDownloadSource.mirror => _resolveMirrorUrl(asset, browserUrl),
  };
}

String _resolveMirrorUrl(Map<String, dynamic>? asset, String browserUrl) {
  final mirrorUrl = _readTrimmedUrl(asset?['mirror_download_url']);
  if (mirrorUrl.isNotEmpty) {
    return mirrorUrl;
  }
  return browserUrl.isEmpty ? '' : '$_customMirrorPrefix$browserUrl';
}

String _readTrimmedUrl(Object? value) {
  return value is String ? value.trim() : '';
}
