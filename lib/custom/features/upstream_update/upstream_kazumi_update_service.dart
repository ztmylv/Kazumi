import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:kazumi/custom/custom_update_config.dart';
import 'package:kazumi/custom/features/update_notifier/windows_toast_service.dart';
import 'package:kazumi/custom/features/upstream_update/local_vanilla_kazumi_updater.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/request/clients/download_http_client.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/platform/windows_package_identity.dart';
import 'package:kazumi/services/update/auto_updater.dart';
import 'package:kazumi/services/update/update_download_source.dart';
import 'package:path/path.dart' as p;

typedef ReleaseFetcher = Future<UpdateInfo?> Function();
typedef VanillaAppsScanner = Future<List<LocalVanillaKazumiApp>> Function();
typedef VanillaAppUpdaterFn = Future<String> Function({
  required LocalVanillaKazumiApp app,
  required UpdateInfo upstreamRelease,
  required UpdateDownloadSource source,
  required CancelToken cancelToken,
  required void Function(double progress) onProgress,
  required void Function(String stage) onStageChanged,
  bool closeIfRunning,
});
typedef StudioUpdaterFn = Future<void> Function(
  UpdateInfo studioRelease,
  UpdateDownloadSource source,
);
typedef UpstreamToastFn = Future<void> Function({
  required String title,
  required String body,
});

/// Real-time coordinator that tracks upstream `Predidit/Kazumi` releases,
/// compares against Studio's built-in kernel and latest `ztmylv/Kazumi`
/// releases, and synchronizes updates to any linked local vanilla Kazumi app.
class UpstreamKazumiUpdateService extends ChangeNotifier {
  UpstreamKazumiUpdateService._({
    ReleaseFetcher? fetchUpstreamRelease,
    ReleaseFetcher? fetchStudioRelease,
    VanillaAppsScanner? scanVanillaApps,
    String Function()? readCurrentStudioVersion,
    dynamic Function(String key)? readStore,
    Future<void> Function(String key, dynamic value)? writeStore,
    VanillaAppUpdaterFn? applyVanillaUpdate,
    StudioUpdaterFn? applyStudioUpdate,
    UpstreamToastFn? showToast,
  })  : _fetchUpstreamRelease =
            fetchUpstreamRelease ?? _defaultFetchUpstreamRelease,
        _fetchStudioRelease =
            fetchStudioRelease ?? _defaultFetchStudioRelease,
        _scanVanillaApps = scanVanillaApps ?? LocalVanillaKazumiDiscovery.scan,
        _readCurrentStudioVersion =
            readCurrentStudioVersion ?? (() => ApiEndpoints.version),
        _readStore = readStore ?? ((k) => CustomStorage.instance.getRaw<dynamic>(k)),
        _writeStore = writeStore ?? CustomStorage.instance.putRaw,
        _applyVanillaUpdate =
            applyVanillaUpdate ?? VanillaKazumiAppUpdater.updateLocalApp,
        _applyStudioUpdate = applyStudioUpdate ?? _defaultApplyStudioUpdate,
        _showToast = showToast ?? WindowsToastService.show;

  static final UpstreamKazumiUpdateService instance =
      UpstreamKazumiUpdateService._();

  @visibleForTesting
  factory UpstreamKazumiUpdateService.forTest({
    ReleaseFetcher? fetchUpstreamRelease,
    ReleaseFetcher? fetchStudioRelease,
    VanillaAppsScanner? scanVanillaApps,
    String Function()? readCurrentStudioVersion,
    dynamic Function(String key)? readStore,
    Future<void> Function(String key, dynamic value)? writeStore,
    VanillaAppUpdaterFn? applyVanillaUpdate,
    StudioUpdaterFn? applyStudioUpdate,
    UpstreamToastFn? showToast,
  }) {
    return UpstreamKazumiUpdateService._(
      fetchUpstreamRelease: fetchUpstreamRelease,
      fetchStudioRelease: fetchStudioRelease,
      scanVanillaApps: scanVanillaApps,
      readCurrentStudioVersion: readCurrentStudioVersion,
      readStore: readStore,
      writeStore: writeStore,
      applyVanillaUpdate: applyVanillaUpdate,
      applyStudioUpdate: applyStudioUpdate,
      showToast: showToast,
    );
  }

  static const String keyUpstreamWatchEnabled = 'custom_upstream_watch_enabled';
  static const String keySyncVanillaAppEnabled =
      'custom_sync_vanilla_app_enabled';
  static const String keyVanillaAppDir = 'custom_vanilla_app_dir';
  static const String keyVanillaAppKind = 'custom_vanilla_app_kind';
  static const String keyLastNotifiedUpstreamTag =
      'custom_last_notified_upstream_tag';
  static const String keyLastVanillaUpdatedVersion =
      'custom_last_vanilla_updated_version';
  static const String keyLastVanillaUpdatedAt =
      'custom_last_vanilla_updated_at';

  final ReleaseFetcher _fetchUpstreamRelease;
  final ReleaseFetcher _fetchStudioRelease;
  final VanillaAppsScanner _scanVanillaApps;
  final String Function() _readCurrentStudioVersion;
  final dynamic Function(String key) _readStore;
  final Future<void> Function(String key, dynamic value) _writeStore;
  final VanillaAppUpdaterFn _applyVanillaUpdate;
  final StudioUpdaterFn _applyStudioUpdate;
  final UpstreamToastFn _showToast;

  bool _hydrated = false;
  bool _upstreamWatchEnabled = true;
  bool _syncVanillaAppEnabled = true;
  String? _savedVanillaDir;
  VanillaKazumiInstallKind? _savedVanillaKind;
  String? _lastNotifiedUpstreamTag;
  String? _lastNotifiedStudioTag;
  String? _lastVanillaUpdatedVersion;
  DateTime? _lastVanillaUpdatedAt;

  bool _isChecking = false;
  bool _isUpdatingVanilla = false;
  double _vanillaUpdateProgress = 0.0;
  String _vanillaUpdateStage = '';
  DateTime? _lastCheckedAt;
  String? _lastError;
  bool _hasUnreadAppUpdate = false;

  UpdateInfo? _latestUpstreamRelease;
  UpdateInfo? _latestStudioRelease;
  List<LocalVanillaKazumiApp> _detectedVanillaApps =
      const <LocalVanillaKazumiApp>[];
  LocalVanillaKazumiApp? _linkedVanillaApp;

  Timer? _pollTimer;
  Timer? _initialCheckTimer;

  bool get upstreamWatchEnabled {
    _ensureHydrated();
    return _upstreamWatchEnabled;
  }

  bool get syncVanillaAppEnabled {
    _ensureHydrated();
    return _syncVanillaAppEnabled;
  }

  bool get isChecking => _isChecking;
  bool get isUpdatingVanilla => _isUpdatingVanilla;
  double get vanillaUpdateProgress => _vanillaUpdateProgress;
  String get vanillaUpdateStage => _vanillaUpdateStage;
  DateTime? get lastCheckedAt => _lastCheckedAt;
  String? get lastError => _lastError;
  bool get hasUnreadAppUpdate => _hasUnreadAppUpdate;

  UpdateInfo? get latestUpstreamRelease => _latestUpstreamRelease;
  UpdateInfo? get latestStudioRelease => _latestStudioRelease;
  List<LocalVanillaKazumiApp> get detectedVanillaApps =>
      List<LocalVanillaKazumiApp>.unmodifiable(_detectedVanillaApps);
  LocalVanillaKazumiApp? get linkedVanillaApp {
    _ensureHydrated();
    return _linkedVanillaApp;
  }

  String? get lastVanillaUpdatedVersion {
    _ensureHydrated();
    return _lastVanillaUpdatedVersion;
  }

  DateTime? get lastVanillaUpdatedAt {
    _ensureHydrated();
    return _lastVanillaUpdatedAt;
  }

  String get currentStudioVersion => _readCurrentStudioVersion();

  String get currentKernelVersion =>
      extractBaseKernelVersion(currentStudioVersion);

  bool get hasNewerUpstreamKernel {
    final upstream = _latestUpstreamRelease;
    if (upstream == null) return false;
    return isVersionNewer(currentKernelVersion, upstream.version);
  }

  bool get hasNewerStudioRelease {
    final studio = _latestStudioRelease;
    if (studio == null) return false;
    return isVersionNewer(currentStudioVersion, studio.version);
  }

  bool get studioReleaseIncludesLatestKernel {
    final studio = _latestStudioRelease;
    final upstream = _latestUpstreamRelease;
    if (studio == null || upstream == null) return false;
    return compareSemanticVersions(
          extractBaseKernelVersion(studio.version),
          extractBaseKernelVersion(upstream.version),
        ) >=
        0;
  }

  bool get hasNewerVanillaAppUpdate {
    final app = _linkedVanillaApp;
    final upstream = _latestUpstreamRelease;
    if (app == null || upstream == null) return false;
    final installed = app.installedVersion;
    if (installed == null || installed.trim().isEmpty) return true;
    return isVersionNewer(installed, upstream.version);
  }

  bool get hasAnyAppUpdate =>
      hasNewerStudioRelease ||
      hasNewerUpstreamKernel ||
      hasNewerVanillaAppUpdate;

  void _ensureHydrated() {
    if (_hydrated && CustomStorage.instance.isInitialized) return;
    final rawWatch = _readStore(keyUpstreamWatchEnabled);
    if (rawWatch is bool) {
      _upstreamWatchEnabled = rawWatch;
    }
    final rawSync = _readStore(keySyncVanillaAppEnabled);
    if (rawSync is bool) {
      _syncVanillaAppEnabled = rawSync;
    }
    final rawDir = _readStore(keyVanillaAppDir);
    if (rawDir is String && rawDir.trim().isNotEmpty) {
      _savedVanillaDir = p.normalize(rawDir.trim());
    }
    final rawKind = _readStore(keyVanillaAppKind);
    if (rawKind is String) {
      _savedVanillaKind = VanillaKazumiInstallKind.values.firstWhere(
        (k) => k.name == rawKind,
        orElse: () => VanillaKazumiInstallKind.portable,
      );
    }
    final rawNotified = _readStore(keyLastNotifiedUpstreamTag);
    if (rawNotified is String && rawNotified.trim().isNotEmpty) {
      _lastNotifiedUpstreamTag = rawNotified.trim();
    }
    final rawUpdatedVer = _readStore(keyLastVanillaUpdatedVersion);
    if (rawUpdatedVer is String && rawUpdatedVer.trim().isNotEmpty) {
      _lastVanillaUpdatedVersion = rawUpdatedVer.trim();
    }
    final rawUpdatedAt = _readStore(keyLastVanillaUpdatedAt);
    if (rawUpdatedAt is String) {
      _lastVanillaUpdatedAt = DateTime.tryParse(rawUpdatedAt);
    }
    if (CustomStorage.instance.isInitialized ||
        rawWatch != null ||
        rawDir != null ||
        rawNotified != null) {
      _hydrated = true;
    }
  }

  Future<void> init() async {
    _ensureHydrated();
    await scanLocalVanillaApps(autoLinkFirst: true);
  }

  void startPolling({
    Duration interval = const Duration(minutes: 30),
    Duration initialDelay = const Duration(seconds: 4),
    bool Function()? isWindowsToastEnabled,
    void Function(String title, String body)? onNewAlert,
  }) {
    _ensureHydrated();
    stopPolling();
    if (!_upstreamWatchEnabled) return;

    _initialCheckTimer = Timer(initialDelay, () {
      if (!_upstreamWatchEnabled) return;
      unawaited(
        checkNow(
          notifyOnNew: true,
          sendWindowsToast: isWindowsToastEnabled?.call() ?? false,
          onNewAlert: onNewAlert,
        ),
      );
    });

    _pollTimer = Timer.periodic(interval, (_) {
      if (!_upstreamWatchEnabled) return;
      unawaited(
        checkNow(
          notifyOnNew: true,
          sendWindowsToast: isWindowsToastEnabled?.call() ?? false,
          onNewAlert: onNewAlert,
        ),
      );
    });
  }

  void updatePollingInterval(
    Duration interval, {
    bool Function()? isWindowsToastEnabled,
    void Function(String title, String body)? onNewAlert,
  }) {
    if (_pollTimer == null && _initialCheckTimer == null) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) {
      if (!_upstreamWatchEnabled) return;
      unawaited(
        checkNow(
          notifyOnNew: true,
          sendWindowsToast: isWindowsToastEnabled?.call() ?? false,
          onNewAlert: onNewAlert,
        ),
      );
    });
  }

  void stopPolling() {
    _initialCheckTimer?.cancel();
    _initialCheckTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> setUpstreamWatchEnabled(bool value) async {
    _ensureHydrated();
    if (_upstreamWatchEnabled == value) return;
    _upstreamWatchEnabled = value;
    await _writeStore(keyUpstreamWatchEnabled, value);
    if (!value) {
      stopPolling();
    }
    notifyListeners();
  }

  Future<void> setSyncVanillaAppEnabled(bool value) async {
    _ensureHydrated();
    if (_syncVanillaAppEnabled == value) return;
    _syncVanillaAppEnabled = value;
    await _writeStore(keySyncVanillaAppEnabled, value);
    notifyListeners();
  }

  Future<void> scanLocalVanillaApps({bool autoLinkFirst = true}) async {
    _ensureHydrated();
    final extraDirs = <String>[
      ?_savedVanillaDir,
    ];
    List<LocalVanillaKazumiApp> scanned = const <LocalVanillaKazumiApp>[];
    try {
      if (_scanVanillaApps == LocalVanillaKazumiDiscovery.scan) {
        scanned = await LocalVanillaKazumiDiscovery.scan(
          extraCandidateDirs: extraDirs.isEmpty ? null : extraDirs,
        );
      } else {
        scanned = await _scanVanillaApps();
      }
    } catch (e) {
      KazumiLogger().w('UpstreamKazumiUpdateService: scan failed', error: e);
    }

    _detectedVanillaApps = scanned;

    if (_savedVanillaDir != null) {
      final savedKey = _normalizePath(_savedVanillaDir!);
      LocalVanillaKazumiApp? matched;
      for (final app in scanned) {
        if (_normalizePath(app.installDir) == savedKey) {
          matched = app;
          break;
        }
      }
      if (matched == null &&
          _savedVanillaKind != VanillaKazumiInstallKind.msix) {
        matched = await LocalVanillaKazumiDiscovery.validatePortableDir(
          _savedVanillaDir!,
        );
      }
      _linkedVanillaApp = matched;
    } else if (autoLinkFirst && scanned.isNotEmpty) {
      await _persistLink(scanned.first);
    } else {
      _linkedVanillaApp = null;
    }

    notifyListeners();
  }

  Future<void> linkVanillaApp(LocalVanillaKazumiApp app) async {
    _ensureHydrated();
    await _persistLink(app);
    if (!_detectedVanillaApps.any(
      (a) => _normalizePath(a.installDir) == _normalizePath(app.installDir),
    )) {
      _detectedVanillaApps = <LocalVanillaKazumiApp>[
        app,
        ..._detectedVanillaApps,
      ];
    }
    notifyListeners();
  }

  Future<void> unlinkVanillaApp() async {
    _ensureHydrated();
    _savedVanillaDir = null;
    _savedVanillaKind = null;
    _linkedVanillaApp = null;
    await _writeStore(keyVanillaAppDir, null);
    await _writeStore(keyVanillaAppKind, null);
    notifyListeners();
  }

  Future<void> _persistLink(LocalVanillaKazumiApp app) async {
    _savedVanillaDir = p.normalize(app.installDir);
    _savedVanillaKind = app.kind;
    _linkedVanillaApp = app;
    await _writeStore(keyVanillaAppDir, _savedVanillaDir);
    await _writeStore(keyVanillaAppKind, app.kind.name);
  }

  void markUpdatesSeen() {
    if (!_hasUnreadAppUpdate) return;
    _hasUnreadAppUpdate = false;
    notifyListeners();
  }

  /// Checks both upstream `Predidit/Kazumi` and `ztmylv/Kazumi` releases as
  /// well as the linked local vanilla Kazumi installation's version.
  Future<bool> checkNow({
    bool notifyOnNew = true,
    bool sendWindowsToast = false,
    void Function(String title, String body)? onNewAlert,
  }) async {
    _ensureHydrated();
    if (_isChecking) return false;
    _isChecking = true;
    _lastError = null;
    notifyListeners();

    String? firstError;
    try {
      final results = await Future.wait<void>(<Future<void>>[
        _fetchUpstreamRelease().then((info) {
          if (info != null) _latestUpstreamRelease = info;
        }).catchError((Object error) {
          firstError ??= '检查原版 Kazumi 更新失败：$error';
          KazumiLogger().w(
            'UpstreamKazumiUpdateService: upstream check failed',
            error: error,
          );
        }),
        _fetchStudioRelease().then((info) {
          if (info != null) _latestStudioRelease = info;
        }).catchError((Object error) {
          firstError ??= '检查 Kazumi Studio 更新失败：$error';
          KazumiLogger().w(
            'UpstreamKazumiUpdateService: studio check failed',
            error: error,
          );
        }),
        scanLocalVanillaApps(autoLinkFirst: true),
      ]);
      // Ignore empty list return value; errors were captured per branch.
      results.length;

      _lastCheckedAt = DateTime.now();
      _lastError = firstError;

      if (notifyOnNew) {
        final alert = await _evaluateNotificationWatermark();
        if (alert != null) {
          _hasUnreadAppUpdate = true;
          onNewAlert?.call(alert.title, alert.body);
          if (sendWindowsToast) {
            unawaited(_showToast(title: alert.title, body: alert.body));
          }
        }
      }
      return firstError == null;
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<({String title, String body})?> _evaluateNotificationWatermark() async {
    final upstream = _latestUpstreamRelease;
    final studio = _latestStudioRelease;
    final upstreamTag = upstream?.version.trim();
    final studioTag = studio?.version.trim();

    if (hasNewerUpstreamKernel &&
        upstreamTag != null &&
        upstreamTag.isNotEmpty &&
        upstreamTag != _lastNotifiedUpstreamTag) {
      _lastNotifiedUpstreamTag = upstreamTag;
      await _writeStore(keyLastNotifiedUpstreamTag, upstreamTag);
      if (hasNewerStudioRelease && studioReleaseIncludesLatestKernel) {
        return (
          title: 'Kazumi 内核已同步至 $upstreamTag',
          body: 'Studio $studioTag 已包含最新内核，点击立即升级${hasNewerVanillaAppUpdate ? '并同步更新本机原版' : ''}。',
        );
      }
      return (
        title: '原版 Kazumi 发布 $upstreamTag',
        body: hasNewerVanillaAppUpdate
            ? '检测到上游新内核，可立即在设置中同步更新本机原版 Kazumi；Studio 将由 CI 自动同步适配。'
            : '检测到上游新内核，CI 将自动同步并打包新的 Studio 版本。',
      );
    }

    if (hasNewerStudioRelease &&
        studioTag != null &&
        studioTag.isNotEmpty &&
        studioTag != _lastNotifiedStudioTag) {
      _lastNotifiedStudioTag = studioTag;
      return (
        title: 'Kazumi Studio $studioTag 已发布',
        body: syncVanillaAppEnabled && hasNewerVanillaAppUpdate
            ? '可一键同步更新 Studio 本体与本机原版 Kazumi。'
            : '点击前往更新设置，一键热更新到最新版本。',
      );
    }

    if (syncVanillaAppEnabled &&
        hasNewerVanillaAppUpdate &&
        upstreamTag != null &&
        upstreamTag.isNotEmpty &&
        upstreamTag != _lastNotifiedUpstreamTag) {
      _lastNotifiedUpstreamTag = upstreamTag;
      await _writeStore(keyLastNotifiedUpstreamTag, upstreamTag);
      final localVer = _linkedVanillaApp?.installedVersion ?? '旧版本';
      return (
        title: '本机原版 Kazumi 可更新至 $upstreamTag',
        body: '当前本机版本 $localVer，可在应用内同步更新至最新版。',
      );
    }

    return null;
  }

  /// Downloads and installs the latest upstream `Predidit/Kazumi` release onto
  /// [linkedVanillaApp] without exiting Kazumi Studio.
  Future<void> updateLinkedVanillaApp({
    required UpdateDownloadSource source,
    bool closeIfRunning = false,
    CancelToken? cancelToken,
  }) async {
    _ensureHydrated();
    final app = _linkedVanillaApp;
    final upstream = _latestUpstreamRelease;
    if (app == null) {
      throw const VanillaKazumiUpdateException('尚未关联本机原版 Kazumi 应用程序目录。');
    }
    if (upstream == null) {
      throw const VanillaKazumiUpdateException('尚未获取到原版 Kazumi 最新版本信息，请先检查更新。');
    }
    if (_isUpdatingVanilla) return;

    _isUpdatingVanilla = true;
    _vanillaUpdateProgress = 0.0;
    _vanillaUpdateStage = '正在准备更新原版 Kazumi…';
    notifyListeners();

    try {
      final appliedVersion = await _applyVanillaUpdate(
        app: app,
        upstreamRelease: upstream,
        source: source,
        cancelToken: cancelToken ?? CancelToken(),
        closeIfRunning: closeIfRunning,
        onProgress: (pVal) {
          _vanillaUpdateProgress = pVal;
          notifyListeners();
        },
        onStageChanged: (stage) {
          _vanillaUpdateStage = stage;
          notifyListeners();
        },
      );

      final now = DateTime.now();
      _lastVanillaUpdatedVersion = appliedVersion;
      _lastVanillaUpdatedAt = now;
      await _writeStore(keyLastVanillaUpdatedVersion, appliedVersion);
      await _writeStore(keyLastVanillaUpdatedAt, now.toIso8601String());

      _linkedVanillaApp = app.copyWith(installedVersion: appliedVersion);
      await scanLocalVanillaApps(autoLinkFirst: false);
      if (_linkedVanillaApp != null &&
          _linkedVanillaApp!.installedVersion == null) {
        _linkedVanillaApp = _linkedVanillaApp!.copyWith(
          installedVersion: appliedVersion,
        );
      }
      _hasUnreadAppUpdate = hasNewerStudioRelease;
    } finally {
      _isUpdatingVanilla = false;
      notifyListeners();
    }
  }

  /// Synchronizes updates across both the linked local vanilla Kazumi app (if
  /// enabled and outdated) and Kazumi Studio itself (if a newer Studio release
  /// is available). Vanilla Kazumi is always updated first so Studio doesn't
  /// exit before completing the companion update.
  Future<({bool vanillaUpdated, bool studioTriggered})> syncUpdateAll({
    required UpdateDownloadSource source,
    bool closeVanillaIfRunning = false,
    CancelToken? cancelToken,
  }) async {
    _ensureHydrated();
    var vanillaUpdated = false;
    var studioTriggered = false;

    if (syncVanillaAppEnabled &&
        _linkedVanillaApp != null &&
        _latestUpstreamRelease != null &&
        hasNewerVanillaAppUpdate) {
      await updateLinkedVanillaApp(
        source: source,
        closeIfRunning: closeVanillaIfRunning,
        cancelToken: cancelToken,
      );
      vanillaUpdated = true;
    }

    if (hasNewerStudioRelease && _latestStudioRelease != null) {
      await _applyStudioUpdate(_latestStudioRelease!, source);
      studioTriggered = true;
    }

    return (vanillaUpdated: vanillaUpdated, studioTriggered: studioTriggered);
  }

  static Future<UpdateInfo?> _defaultFetchUpstreamRelease() async {
    Map<String, dynamic>? data;
    try {
      final rawMirror = await DownloadHttpClient.instance.getPlain(
        ApiEndpoints.latestAppMirror,
      );
      final decoded = json.decode(rawMirror);
      if (decoded is Map && decoded.containsKey('tag_name')) {
        data = Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}

    if (data == null) {
      final rawGithub = await DownloadHttpClient.instance.getPlain(
        upstreamLatestReleaseApi,
        headers: const {'Accept': 'application/vnd.github+json'},
      );
      final decoded = json.decode(rawGithub);
      if (decoded is! Map || !decoded.containsKey('tag_name')) {
        throw Exception('无效的原版 Kazumi 更新响应');
      }
      data = Map<String, dynamic>.from(decoded);
    }

    final types = Platform.isWindows
        ? const <InstallationType>[
            InstallationType.windowsPortable,
            InstallationType.windowsMsix,
          ]
        : const <InstallationType>[InstallationType.unknown];

    return UpdateInfo(
      version: data['tag_name'] as String,
      description: (data['body'] as String?) ?? '发现原版 Kazumi 新版本',
      downloadUrl: '',
      releaseNotes: (data['html_url'] as String?) ?? upstreamReleasesPageUrl,
      publishedAt: (data['published_at'] as String?) ?? '',
      installationType: types.first,
      availableInstallationTypes: types,
      assets: (data['assets'] as List<dynamic>?) ?? const <dynamic>[],
    );
  }

  static Future<UpdateInfo?> _defaultFetchStudioRelease() async {
    final raw = await DownloadHttpClient.instance.getPlain(
      ApiEndpoints.latestApp,
      headers: const {'Accept': 'application/vnd.github+json'},
    );
    final decoded = json.decode(raw);
    if (decoded is! Map || !decoded.containsKey('tag_name')) {
      throw Exception('无效的 Kazumi Studio 更新响应');
    }
    final data = Map<String, dynamic>.from(decoded);

    final types = Platform.isWindows
        ? (currentPackageFamilyName == null
            ? const <InstallationType>[
                InstallationType.windowsPortable,
                InstallationType.windowsMsix,
              ]
            : const <InstallationType>[
                InstallationType.windowsMsix,
                InstallationType.windowsPortable,
              ])
        : const <InstallationType>[InstallationType.unknown];

    return UpdateInfo(
      version: data['tag_name'] as String,
      description: (data['body'] as String?) ?? '发现 Kazumi Studio 新版本',
      downloadUrl: '',
      releaseNotes: (data['html_url'] as String?) ?? customReleasesPageUrl,
      publishedAt: (data['published_at'] as String?) ?? '',
      installationType: types.first,
      availableInstallationTypes: types,
      assets: (data['assets'] as List<dynamic>?) ?? const <dynamic>[],
    );
  }

  static Future<void> _defaultApplyStudioUpdate(
    UpdateInfo studioRelease,
    UpdateDownloadSource source,
  ) {
    return AutoUpdater().startUpdateWithChoice(
      studioRelease,
      studioRelease.recommendedInstallationType,
      source,
    );
  }

  static String _normalizePath(String path) {
    final norm = p.normalize(path.trim());
    return Platform.isWindows ? norm.toLowerCase() : norm;
  }
}
