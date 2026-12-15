import 'package:kazumi/services/update/update_download_source.dart';

/// Custom release repository (`<owner>/<repo>`) for in-app auto-updates.
const String customReleaseRepo = 'ztmylv/Kazumi';

/// GitHub Releases API endpoint for fetching the latest custom build.
const String customLatestReleaseApi =
    'https://api.github.com/repos/$customReleaseRepo/releases/latest';

/// Human-readable GitHub Releases page for browser fallbacks.
const String customReleasesPageUrl =
    'https://github.com/$customReleaseRepo/releases';

/// Upstream vanilla Kazumi repository (`<owner>/<repo>`) for real-time kernel
/// & companion app update tracking.
const String upstreamReleaseRepo = 'Predidit/Kazumi';

/// GitHub Releases API endpoint for fetching the latest upstream Kazumi build.
const String upstreamLatestReleaseApi =
    'https://api.github.com/repos/$upstreamReleaseRepo/releases/latest';

/// Human-readable upstream GitHub Releases page.
const String upstreamReleasesPageUrl =
    'https://github.com/$upstreamReleaseRepo/releases';

/// Optional build-time version override (e.g. `2.5.0.1`) injected via
/// `--dart-define=CUSTOM_APP_VERSION=2.5.0.1` so `pubspec.yaml` stays
/// untouched for conflict-free upstream merges.
const String customVersionOverride =
    String.fromEnvironment('CUSTOM_APP_VERSION');

const String _customMirrorPrefix = 'https://cdn.gh-proxy.org/';

/// Extracts normalized numeric version segments (e.g. `v2.5.0.6+1` -> `[2, 5, 0, 6]`).
List<int> parseVersionSegments(String rawVersion) {
  var cleaned = rawVersion.trim();
  if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
    cleaned = cleaned.substring(1);
  }
  final suffixIndex = cleaned.indexOf(RegExp(r'[+\-\s]'));
  if (suffixIndex >= 0) {
    cleaned = cleaned.substring(0, suffixIndex);
  }
  if (cleaned.isEmpty) return const <int>[0];

  final segments = <int>[];
  for (final part in cleaned.split('.')) {
    final parsed = int.tryParse(part.trim());
    if (parsed == null) break;
    segments.add(parsed);
  }
  return segments.isEmpty ? const <int>[0] : segments;
}

/// Extracts the 3-segment upstream Kazumi kernel base version (e.g. `2.5.0.6` -> `2.5.0`).
String extractBaseKernelVersion(String rawVersion) {
  final segments = parseVersionSegments(rawVersion);
  final major = segments.isNotEmpty ? segments[0] : 0;
  final minor = segments.length > 1 ? segments[1] : 0;
  final patch = segments.length > 2 ? segments[2] : 0;
  return '$major.$minor.$patch';
}

/// Compares two dot-separated version strings numerically.
/// Returns `> 0` if [a] > [b], `< 0` if [a] < [b], and `0` if equal.
int compareSemanticVersions(String a, String b) {
  final left = parseVersionSegments(a);
  final right = parseVersionSegments(b);
  final maxLen = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < maxLen; i++) {
    final lv = i < left.length ? left[i] : 0;
    final rv = i < right.length ? right[i] : 0;
    if (lv != rv) return lv.compareTo(rv);
  }
  return 0;
}

/// Returns `true` if [remoteVersion] is strictly newer than [currentVersion].
bool isVersionNewer(String currentVersion, String remoteVersion) {
  return compareSemanticVersions(remoteVersion, currentVersion) > 0;
}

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
