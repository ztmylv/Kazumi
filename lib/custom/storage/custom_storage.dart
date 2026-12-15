import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';

/// Background rendering mode for the Custom UI shell.
enum CustomBgMode {
  solid,
  ambient,
  wallpaper,
}

/// Persistent + reactive preferences store for Kazumi Custom UI.
///
/// Uses a dedicated Hive box (`custom_ui_box`) storing only primitives and
/// Maps so zero `@HiveType` adapters or codegen are required.
class CustomStorage extends ChangeNotifier {
  CustomStorage._();

  static final CustomStorage instance = CustomStorage._();

  static const String boxName = 'custom_ui_box';
  static const int currentThemeSchemaVersion = 2;

  static const int defaultLightSolidColor = 0xFFFFFFFF;
  static const int defaultDarkSolidColor = 0xFF0E0E10;
  static const Color defaultAmbientSeedColor = Color(0xFFE5484D);
  static const List<int> allowedUpdateIntervals = <int>[15, 30, 60];

  static const String _keyThemeSchemaVersion = 'theme_schema_version';
  static const String _keyCustomUiEnabled = 'custom_ui_enabled';
  static const String _keyIsDarkMode = 'is_dark_mode';
  static const String _keyBgMode = 'bg_mode';
  static const String _keySolidColorValue = 'solid_color_value';
  static const String _keyWallpaperPath = 'wallpaper_path';
  static const String _keyUpdateCheckIntervalMinutes =
      'update_check_interval_minutes';
  static const String _keyWindowsToastEnabled = 'windows_toast_enabled';

  Box<dynamic>? _box;
  bool _initialized = false;

  bool _customUiEnabled = true;
  bool _isDarkMode = false;
  CustomBgMode _bgMode = CustomBgMode.solid;
  int _solidColorValue = defaultLightSolidColor;
  String? _wallpaperPath;
  int _updateCheckIntervalMinutes = 30;
  bool _windowsToastEnabled = true;
  Color? _ambientSeedColor = defaultAmbientSeedColor;

  bool get isInitialized => _initialized;
  bool get customUiEnabled => _customUiEnabled;
  bool get isDarkMode => _isDarkMode;
  CustomBgMode get bgMode => _bgMode;
  int get solidColorValue => _solidColorValue;
  String? get wallpaperPath => _wallpaperPath;
  int get updateCheckIntervalMinutes => _updateCheckIntervalMinutes;
  bool get windowsToastEnabled => _windowsToastEnabled;
  Color? get ambientSeedColor => _ambientSeedColor;

  /// Always returns a non-null ambient seed color for gradient rendering.
  Color get effectiveAmbientSeedColor =>
      _ambientSeedColor ?? defaultAmbientSeedColor;

  Box<dynamic>? _resolveBox() {
    if (_box != null && _box!.isOpen) {
      return _box;
    }
    if (Hive.isBoxOpen(boxName)) {
      _box = Hive.box<dynamic>(boxName);
      return _box;
    }
    return null;
  }

  /// Opens `custom_ui_box`, upgrades legacy schema v1 users to Pure White
  /// Porcelain & Ink defaults, and hydrates all persisted settings.
  Future<void> init() async {
    if (_initialized && _resolveBox() != null) {
      return;
    }
    if (Hive.isBoxOpen(boxName)) {
      _box = Hive.box<dynamic>(boxName);
    } else {
      _box = await Hive.openBox<dynamic>(boxName);
    }

    final rawCustomEnabled = _box?.get(_keyCustomUiEnabled);
    if (rawCustomEnabled is bool) {
      _customUiEnabled = rawCustomEnabled;
    }

    final rawSchemaVersion = _box?.get(_keyThemeSchemaVersion);
    final needsSchemaV2Migration =
        rawSchemaVersion is! int || rawSchemaVersion < currentThemeSchemaVersion;

    if (needsSchemaV2Migration) {
      _isDarkMode = false;
      _solidColorValue = defaultLightSolidColor;
      _bgMode = CustomBgMode.solid;
      await _box?.put(_keyIsDarkMode, _isDarkMode);
      await _box?.put(_keySolidColorValue, _solidColorValue);
      await _box?.put(_keyBgMode, _bgMode.name);
      await _box?.put(_keyThemeSchemaVersion, currentThemeSchemaVersion);
    } else {
      final rawDarkMode = _box?.get(_keyIsDarkMode);
      if (rawDarkMode is bool) {
        _isDarkMode = rawDarkMode;
      }

      final rawBgMode = _box?.get(_keyBgMode);
      if (rawBgMode is String) {
        _bgMode = CustomBgMode.values.firstWhere(
          (mode) => mode.name == rawBgMode,
          orElse: () => CustomBgMode.solid,
        );
      }

      final rawSolidColor = _box?.get(_keySolidColorValue);
      if (rawSolidColor is int) {
        _solidColorValue = rawSolidColor;
      }
    }

    final rawWallpaper = _box?.get(_keyWallpaperPath);
    if (rawWallpaper is String && rawWallpaper.trim().isNotEmpty) {
      _wallpaperPath = rawWallpaper;
    } else {
      _wallpaperPath = null;
    }

    final rawInterval = _box?.get(_keyUpdateCheckIntervalMinutes);
    if (rawInterval is int && rawInterval > 0) {
      _updateCheckIntervalMinutes = rawInterval;
    }

    final rawToastEnabled = _box?.get(_keyWindowsToastEnabled);
    if (rawToastEnabled is bool) {
      _windowsToastEnabled = rawToastEnabled;
    }

    _initialized = true;
    notifyListeners();
  }

  Future<void> setCustomUiEnabled(bool value) async {
    if (_customUiEnabled == value) return;
    _customUiEnabled = value;
    await _resolveBox()?.put(_keyCustomUiEnabled, value);
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    if (_isDarkMode == value) return;
    _isDarkMode = value;
    await _resolveBox()?.put(_keyIsDarkMode, value);
    notifyListeners();
  }

  Future<void> setBgMode(CustomBgMode mode) async {
    if (_bgMode == mode) return;
    _bgMode = mode;
    await _resolveBox()?.put(_keyBgMode, mode.name);
    notifyListeners();
  }

  Future<void> setSolidColorValue(int value) async {
    if (_solidColorValue == value) return;
    _solidColorValue = value;
    await _resolveBox()?.put(_keySolidColorValue, value);
    notifyListeners();
  }

  Future<void> setWallpaperPath(String? path) async {
    final normalized = (path == null || path.trim().isEmpty) ? null : path;
    if (_wallpaperPath == normalized) return;
    _wallpaperPath = normalized;
    final box = _resolveBox();
    if (normalized == null) {
      await box?.delete(_keyWallpaperPath);
    } else {
      await box?.put(_keyWallpaperPath, normalized);
    }
    notifyListeners();
  }

  Future<void> setUpdateCheckIntervalMinutes(int minutes) async {
    final safeMinutes = minutes <= 0 ? 30 : minutes;
    if (_updateCheckIntervalMinutes == safeMinutes) return;
    _updateCheckIntervalMinutes = safeMinutes;
    await _resolveBox()?.put(_keyUpdateCheckIntervalMinutes, safeMinutes);
    notifyListeners();
  }

  Future<void> setWindowsToastEnabled(bool value) async {
    if (_windowsToastEnabled == value) return;
    _windowsToastEnabled = value;
    await _resolveBox()?.put(_keyWindowsToastEnabled, value);
    notifyListeners();
  }

  /// Updates the in-memory reactive ambient accent color.
  void setAmbientSeedColor(Color? color) {
    final next = color ?? defaultAmbientSeedColor;
    if (_ambientSeedColor == next) return;
    _ambientSeedColor = next;
    notifyListeners();
  }

  /// Generic typed read helper for custom feature services sharing `custom_ui_box`.
  T? getRaw<T>(String key) {
    final value = _resolveBox()?.get(key);
    if (value is T) {
      return value;
    }
    return null;
  }

  /// Generic write helper for custom feature services sharing `custom_ui_box`.
  Future<void> putRaw(String key, dynamic value) async {
    final box = _resolveBox();
    if (box == null) return;
    if (value == null) {
      await box.delete(key);
    } else {
      await box.put(key, value);
    }
  }
}
