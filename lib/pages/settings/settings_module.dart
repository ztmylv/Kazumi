import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/custom/pages/custom_local_sync_page.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/pages/custom_settings_page.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/pages/custom_update_settings_page.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/storage/custom_storage.dart'; // [CUSTOM-UI]
import 'package:kazumi/pages/about/about_module.dart';
import 'package:kazumi/pages/download/download_page_module.dart';
import 'package:kazumi/pages/history/history_module.dart';
import 'package:kazumi/pages/logs/logs_page.dart';
import 'package:kazumi/pages/plugin_editor/plugin_module.dart';
import 'package:kazumi/pages/settings/danmaku/danmaku_module.dart';
import 'package:kazumi/pages/settings/decoder_settings.dart';
import 'package:kazumi/pages/settings/displaymode_settings.dart';
import 'package:kazumi/pages/settings/download_settings.dart';
import 'package:kazumi/pages/settings/interface_settings.dart';
import 'package:kazumi/pages/settings/keyboard_settings.dart';
import 'package:kazumi/pages/settings/player_settings.dart';
import 'package:kazumi/pages/settings/proxy/proxy_module.dart';
import 'package:kazumi/pages/settings/renderer_settings.dart';
import 'package:kazumi/pages/settings/settings_page.dart';
import 'package:kazumi/pages/settings/storage_settings.dart';
import 'package:kazumi/pages/settings/super_resolution_settings.dart';
import 'package:kazumi/pages/settings/sync/bangumi_sync_page.dart';
import 'package:kazumi/pages/settings/sync/sync_settings_page.dart';
import 'package:kazumi/pages/settings/sync/webdav_server_page.dart';
import 'package:kazumi/pages/settings/sync/webdav_sync_page.dart';
import 'package:kazumi/pages/settings/theme_settings_page.dart';
import 'package:kazumi/pages/settings/update_settings.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/sync/danmaku_shield_sync_service.dart';

final settingsModule = createModule(
  path: '/settings',
  register: (c) {
    c.route(
      '/',
      // [CUSTOM-UI] Switch live between CustomSettingsPage and original SettingsPage
      child: (context, state) => ListenableBuilder(
        listenable: CustomStorage.instance,
        builder: (context, _) => CustomStorage.instance.customUiEnabled
            ? CustomSettingsPage(location: state.uri.path)
            : SettingsPage(location: state.uri.path),
      ),
      children: (sub) {
        sub
          ..route('/', child: (context, state) => const SettingsIndexPage())
          ..route(
            '/local-sync', // [CUSTOM-UI]
            child: (context, state) => const CustomLocalSyncPage(),
          )
          ..route('/sync', child: (context, state) => const SyncSettingsPage())
          ..route('/bangumi/',
              child: (context, state) => const BangumiSyncPage())
          ..route('/webdav/',
              child: (context, state) => WebDavSyncPage(
                    danmakuShieldSync: inject<DanmakuShieldSyncService>(),
                  ))
          ..route('/webdav/editor',
              child: (context, state) => const WebDavServerPage())
          ..route(
            '/update',
            // [CUSTOM-UI] Switch live between CustomUpdateSettingsPage and original UpdateSettingsPage
            child: (context, state) => ListenableBuilder(
              listenable: CustomStorage.instance,
              builder: (context, _) => CustomStorage.instance.customUiEnabled
                  ? const CustomUpdateSettingsPage()
                  : const UpdateSettingsPage(),
            ),
          )
          ..route('/storage',
              child: (context, state) => const StorageSettingsPage())
          ..route('/storage/logs', child: (context, state) => const LogsPage())
          ..route('/theme',
              child: (context, state) => const ThemeSettingsPage())
          ..route(
            '/theme/display',
            child: (context, state) => const SetDisplayMode(),
          )
          ..route(
            '/keyboard',
            child: (context, state) => const KeyboardSettingsPage(),
          )
          ..route('/player',
              child: (context, state) => const PlayerSettingsPage())
          ..route(
            '/player/decoder',
            child: (context, state) => const DecoderSettings(),
          )
          ..route(
            '/player/renderer',
            child: (context, state) => const RendererSettings(),
          )
          ..route(
            '/interface',
            child: (context, state) => const InterfaceSettingsPage(),
          )
          ..module(proxyModule)
          ..route(
            '/player/super',
            child: (context, state) => const SuperResolutionSettings(),
          )
          ..module(aboutModule)
          ..module(pluginModule)
          ..module(danmakuModule)
          ..route(
            '/download-settings',
            child: (context, state) => const DownloadSettingsPage(),
          );
      },
    );
    c
      // Root route: the license browser must cover the settings shell.
      ..route(
        '/about/license',
        child: (context, state) => const LicensePage(
          applicationName: 'Kazumi',
          applicationVersion: ApiEndpoints.version,
          applicationLegalese: 'Kazumi · GNU General Public License v3.0',
        ),
      )
      ..module(historyModule)
      ..module(downloadModule);
  },
);
