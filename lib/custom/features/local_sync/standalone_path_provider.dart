import 'dart:io';

import 'package:kazumi/services/platform/windows_package_identity.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';

/// Resolved standalone application support directory for Kazumi Custom on
/// non-MSIX Windows (e.g. `%APPDATA%\com.example\kazumi_custom`).
///
/// Used by [LocalKazumiDiscovery] so the scanner never treats our own isolated
/// data directory as a peer vanilla Kazumi installation.
String? customAppSupportPath;

/// Redirects `getApplicationSupportDirectory()` to an isolated sibling folder
/// (`kazumi_custom`) on non-MSIX Windows so Kazumi Custom can run cleanly
/// alongside an existing Portable or MSIX vanilla Kazumi installation without
/// Hive `.lock` file collisions.
void registerCustomStandalonePathProvider() {
  if (!Platform.isWindows || currentPackageFamilyName != null) {
    return;
  }
  PathProviderPlatform.instance = _StandaloneCustomPathProvider();
}

class _StandaloneCustomPathProvider extends PathProviderWindows {
  @override
  Future<String?> getApplicationSupportPath() async {
    final base = await super.getApplicationSupportPath();
    if (base == null || base.trim().isEmpty) {
      return base;
    }
    final isolated = p.join(p.dirname(base), 'kazumi_custom');
    customAppSupportPath = isolated;
    return isolated;
  }
}
