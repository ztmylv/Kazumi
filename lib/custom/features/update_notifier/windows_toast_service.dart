import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/platform/windows_package_identity.dart';

/// Displays native Windows 10/11 Toast notifications via PowerShell WinRT
/// without requiring any extra native Flutter plugins or admin privileges.
class WindowsToastService {
  WindowsToastService._();

  /// Built-in Windows PowerShell AUMID that works for portable (non-MSIX) apps.
  static const String _portableAumid =
      r'{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe';

  static const Duration _processTimeout = Duration(seconds: 6);

  /// Shows a Windows native Toast notification. No-op on non-Windows platforms.
  static Future<void> show({
    required String title,
    required String body,
  }) async {
    if (!Platform.isWindows) {
      return;
    }
    try {
      final aumid = currentPackageFamilyName ?? _portableAumid;
      final script = buildPowerShellScript(
        title: title,
        body: body,
        appId: aumid,
      );
      final encoded = encodePowerShellCommand(script);
      await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-EncodedCommand',
          encoded,
        ],
      ).timeout(_processTimeout);
    } catch (e) {
      KazumiLogger().w('WindowsToastService: failed to show toast', error: e);
    }
  }

  /// Escapes XML special characters for safe Toast XML template insertion.
  @visibleForTesting
  static String escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Escapes single quotes inside PowerShell single-quoted literals.
  static String _escapePowerShellSingleQuoted(String input) {
    return input.replaceAll("'", "''");
  }

  /// Builds the WinRT Toast PowerShell script for [title], [body], and [appId].
  @visibleForTesting
  static String buildPowerShellScript({
    required String title,
    required String body,
    String appId = _portableAumid,
  }) {
    final safeTitle = _escapePowerShellSingleQuoted(escapeXml(title));
    final safeBody = _escapePowerShellSingleQuoted(escapeXml(body));
    final safeAppId = _escapePowerShellSingleQuoted(appId);
    return '''
\$ErrorActionPreference = 'Stop'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
\$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
\$xml.LoadXml('<toast><visual><binding template="ToastGeneric"><text>$safeTitle</text><text>$safeBody</text></binding></visual></toast>')
\$toast = [Windows.UI.Notifications.ToastNotification]::new(\$xml)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('$safeAppId').Show(\$toast)
''';
  }

  /// Encodes a PowerShell script as UTF-16LE Base64 for `-EncodedCommand`.
  @visibleForTesting
  static String encodePowerShellCommand(String script) {
    final codeUnits = script.codeUnits;
    final bytes = Uint8List(codeUnits.length * 2);
    for (var i = 0; i < codeUnits.length; i++) {
      final unit = codeUnits[i];
      bytes[i * 2] = unit & 0xFF;
      bytes[i * 2 + 1] = (unit >> 8) & 0xFF;
    }
    return base64Encode(bytes);
  }
}
