/// Centralized standalone brand & identity constants for Kazumi Studio.
///
/// Keeping these constants under `lib/custom/` minimizes upstream merge
/// friction while ensuring Kazumi Studio stays completely independent from
/// vanilla Kazumi (shortcut, executable, icon, tray, window title, and updater).
abstract final class CustomAppIdentity {
  static const String appName = 'Kazumi Studio';
  static const String windowsExeName = 'kazumi_studio.exe';
  static const String windowsUpdaterName = 'kazumi_studio_update.exe';
  static const String windowsAppUserModelId = 'ztmylv.KazumiStudio.Desktop';
  static const String windowsTrayIconAsset = 'assets/custom/logo/logo_tray.ico';
  static const String roundedLogoAsset = 'assets/custom/logo/logo_rounded.png';

  /// Dedicated CustomStorage flag so Kazumi Studio prompts once for its own
  /// independent desktop shortcut (`Kazumi Studio.lnk`) even if a legacy
  /// `shortcutDialogShown` setting was already persisted.
  static const String shortcutDialogShownKey =
      'kazumi_studio_shortcut_dialog_shown';
}
