import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/custom/custom_app_identity.dart';
import 'package:kazumi/custom/custom_update_config.dart';
import 'package:kazumi/custom/features/upstream_update/local_vanilla_kazumi_updater.dart';
import 'package:kazumi/custom/features/upstream_update/upstream_kazumi_update_service.dart';
import 'package:kazumi/custom/pages/custom_update_settings_page.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/services/update/auto_updater.dart';
import 'package:kazumi/services/update/update_download_source.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

Future<void> _writeZip(
  String zipPath,
  Map<String, List<int>> entries,
) async {
  final archive = Archive();
  for (final entry in entries.entries) {
    archive.addFile(
      ArchiveFile(entry.key, entry.value.length, entry.value),
    );
  }
  final encoded = ZipEncoder().encode(archive);
  await File(zipPath).writeAsBytes(encoded, flush: true);
}

void main() {
  late Directory hiveRoot;
  final originalPathProvider = PathProviderPlatform.instance;

  setUpAll(() async {
    hiveRoot = await Directory.systemTemp.createTemp('kazumi_upstream_test_');
    PathProviderPlatform.instance = _TestPaths(hiveRoot);
    Hive.init(hiveRoot.path);
    await GStorage.init();
  });

  tearDownAll(() async {
    await Hive.close();
    PathProviderPlatform.instance = originalPathProvider;
    await hiveRoot.delete(recursive: true);
  });

  group('Version helpers', () {
    test('parseVersionSegments and extractBaseKernelVersion normalize formats', () {
      expect(parseVersionSegments('v2.5.0.6+1'), [2, 5, 0, 6]);
      expect(parseVersionSegments('2.5.1-beta'), [2, 5, 1]);
      expect(extractBaseKernelVersion('2.5.0.6'), '2.5.0');
      expect(extractBaseKernelVersion('v2.5.1'), '2.5.1');
    });

    test('compareSemanticVersions and isVersionNewer compare across segment counts', () {
      expect(compareSemanticVersions('2.5.0', '2.5.0.0'), 0);
      expect(isVersionNewer('2.5.0', '2.5.1'), isTrue);
      expect(isVersionNewer('2.5.0.6', '2.5.0.7'), isTrue);
      expect(isVersionNewer('2.5.0.6', '2.5.0'), isFalse);
      expect(isVersionNewer('2.5.1', '2.5.0.99'), isFalse);
    });
  });

  group('LocalVanillaKazumiDiscovery.validatePortableDir', () {
    test('accepts valid vanilla dir and rejects studio, self, or incomplete dirs', () async {
      final temp = await Directory.systemTemp.createTemp('kazumi_discovery_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });

      final selfDir = Directory(p.join(temp.path, 'studio'))..createSync();
      await File(p.join(selfDir.path, 'kazumi.exe')).writeAsString('exe');
      await File(p.join(selfDir.path, 'flutter_windows.dll'))
          .writeAsString('dll');
      await File(p.join(selfDir.path, CustomAppIdentity.windowsExeName))
          .writeAsString('studio');

      final fakeMixedDir = Directory(p.join(temp.path, 'mixed'))..createSync();
      await File(p.join(fakeMixedDir.path, 'kazumi.exe')).writeAsString('exe');
      await File(p.join(fakeMixedDir.path, 'flutter_windows.dll'))
          .writeAsString('dll');
      await File(p.join(fakeMixedDir.path, CustomAppIdentity.windowsExeName))
          .writeAsString('studio');

      final incompleteDir = Directory(p.join(temp.path, 'incomplete'))
        ..createSync();
      await File(p.join(incompleteDir.path, 'kazumi.exe'))
          .writeAsString('exe');

      final validDir = Directory(p.join(temp.path, 'vanilla'))..createSync();
      await File(p.join(validDir.path, 'kazumi.exe')).writeAsString('exe');
      await File(p.join(validDir.path, 'flutter_windows.dll'))
          .writeAsString('dll');

      expect(
        await LocalVanillaKazumiDiscovery.validatePortableDir(
          selfDir.path,
          selfExeDirOverride: selfDir.path,
          readVersionOverride: (_) async => '2.5.0',
        ),
        isNull,
      );
      expect(
        await LocalVanillaKazumiDiscovery.validatePortableDir(
          fakeMixedDir.path,
          selfExeDirOverride: selfDir.path,
          readVersionOverride: (_) async => '2.5.0',
        ),
        isNull,
      );
      expect(
        await LocalVanillaKazumiDiscovery.validatePortableDir(
          incompleteDir.path,
          selfExeDirOverride: selfDir.path,
          readVersionOverride: (_) async => '2.5.0',
        ),
        isNull,
      );

      final detected = await LocalVanillaKazumiDiscovery.validatePortableDir(
        validDir.path,
        selfExeDirOverride: selfDir.path,
        readVersionOverride: (_) async => '2.5.0.0',
      );
      expect(detected, isNotNull);
      expect(detected!.kind, VanillaKazumiInstallKind.portable);
      expect(detected.installedVersion, '2.5.0');
      expect(detected.installDir, p.normalize(validDir.path));
    });
  });

  group('VanillaKazumiAppUpdater.applyPortableZipToDir', () {
    test(
      'atomically swaps binaries, preserves user files, and cleans up zip',
      () async {
        final temp = await Directory.systemTemp.createTemp('kazumi_apply_ok_');
        addTearDown(() async {
          if (await temp.exists()) await temp.delete(recursive: true);
        });

        final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
        await File(p.join(appDir.path, 'kazumi.exe')).writeAsString('old-exe');
        await File(p.join(appDir.path, 'flutter_windows.dll'))
            .writeAsString('old-dll');
        await Directory(p.join(appDir.path, 'data')).create(recursive: true);
        await File(p.join(appDir.path, 'data', 'app.so'))
            .writeAsString('old-so');
        await File(p.join(appDir.path, 'notes.txt')).writeAsString('keep-me');
        await File(p.join(appDir.path, 'data', 'user-note.txt'))
            .writeAsString('nested-user-file');
        await Directory(p.join(appDir.path, 'data', 'preferences')).create();
        await File(p.join(appDir.path, 'data', 'preferences', 'config.json'))
            .writeAsString('user-config');
        await File(p.join(appDir.path, 'data', 'unchanged.txt'))
            .writeAsString('same-content');

        final zipPath = p.join(temp.path, 'Kazumi_windows_2.5.1.zip');
        await _writeZip(zipPath, {
          'kazumi.exe': 'new-exe'.codeUnits,
          'flutter_windows.dll': 'new-dll'.codeUnits,
          'data/app.so': 'new-so'.codeUnits,
          'data/unchanged.txt': 'same-content'.codeUnits,
          'data/preferences/default.json': 'new-default'.codeUnits,
        });

        await VanillaKazumiAppUpdater.applyPortableZipToDir(
          zipPath: zipPath,
          targetAppDir: appDir.path,
          selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
          isRunningCheck: (_) async => false,
        );

        expect(
          await File(p.join(appDir.path, 'kazumi.exe')).readAsString(),
          'new-exe',
        );
        expect(
          await File(p.join(appDir.path, 'flutter_windows.dll')).readAsString(),
          'new-dll',
        );
        expect(
          await File(p.join(appDir.path, 'data', 'app.so')).readAsString(),
          'new-so',
        );
        expect(
          await File(p.join(appDir.path, 'notes.txt')).readAsString(),
          'keep-me',
        );
        expect(
          await File(p.join(appDir.path, 'data', 'user-note.txt'))
              .readAsString(),
          'nested-user-file',
        );
        expect(
          await File(p.join(appDir.path, 'data', 'preferences', 'config.json'))
              .readAsString(),
          'user-config',
        );
        expect(
          await File(p.join(appDir.path, 'data', 'preferences', 'default.json'))
              .readAsString(),
          'new-default',
        );
        expect(await File(zipPath).exists(), isFalse);
        final leftovers = temp
            .listSync()
            .where((e) => p.basename(e.path).contains('.studio-sync-'))
            .toList();
        expect(leftovers, isEmpty);
      },
    );

    test('keeps conflicting user files in a full recovery backup', () async {
      final temp = await Directory.systemTemp.createTemp('kazumi_conflict_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
      await File(p.join(appDir.path, 'kazumi.exe')).writeAsString('old-exe');
      await File(p.join(appDir.path, 'flutter_windows.dll'))
          .writeAsString('old-dll');
      await Directory(p.join(appDir.path, 'data')).create();
      await File(p.join(appDir.path, 'data', 'app.so')).writeAsString('old-so');
      await File(p.join(appDir.path, 'data', 'settings.json'))
          .writeAsString('old-settings');
      await File(p.join(appDir.path, 'data', 'user-note.txt'))
          .writeAsString('old-note');
      await File(p.join(appDir.path, 'obsolete.dll')).writeAsString('old-dll');

      final zipPath = p.join(temp.path, 'update.zip');
      await _writeZip(zipPath, {
        'kazumi.exe': 'new-exe'.codeUnits,
        'flutter_windows.dll': 'new-dll'.codeUnits,
        'data/app.so': 'new-so'.codeUnits,
        'data/settings.json': 'new-settings'.codeUnits,
      });
      final retainedBackup =
          await VanillaKazumiAppUpdater.applyPortableZipToDir(
            zipPath: zipPath,
            targetAppDir: appDir.path,
            selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
            isRunningCheck: (_) async => false,
          );
      final backup = temp.listSync().whereType<Directory>().singleWhere(
        (entry) =>
            p.basename(entry.path).startsWith('.Kazumi.studio-sync-old-'),
      );

      expect(retainedBackup, backup.path);
      expect(
        await File(p.join(appDir.path, 'data', 'settings.json')).readAsString(),
        'new-settings',
      );
      expect(
        await File(p.join(appDir.path, 'data', 'user-note.txt')).readAsString(),
        'old-note',
      );
      expect(await File(p.join(appDir.path, 'obsolete.dll')).exists(), isFalse);
      expect(
        await File(p.join(backup.path, 'data', 'settings.json')).readAsString(),
        'old-settings',
      );
      expect(
        await File(p.join(backup.path, 'data', 'user-note.txt')).readAsString(),
        'old-note',
      );
      expect(
        await File(p.join(backup.path, 'kazumi.exe')).readAsString(),
        'old-exe',
      );
      expect(
        await File(p.join(backup.path, 'obsolete.dll')).readAsString(),
        'old-dll',
      );
    });

    test('migration failure leaves original and prior backup intact on retry', () async {
      final temp = await Directory.systemTemp.createTemp(
        'kazumi_migrate_fail_',
      );
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
      await File(p.join(appDir.path, 'kazumi.exe')).writeAsString('old-exe');
      await File(p.join(appDir.path, 'flutter_windows.dll'))
          .writeAsString('old-dll');
      await Directory(p.join(appDir.path, 'data', 'settings'))
          .create(recursive: true);
      await File(p.join(appDir.path, 'data', 'app.so')).writeAsString('old-so');
      await File(p.join(appDir.path, 'data', 'settings', 'profile.json'))
          .writeAsString('user-profile');
      await File(p.join(appDir.path, 'notes.txt')).writeAsString('old-note');

      // Simulate an earlier interrupted rollback with unique unrecovered data.
      final priorBackup = Directory(
        p.join(temp.path, '.Kazumi.studio-sync-old-prior'),
      )..createSync();
      await File(p.join(priorBackup.path, 'recovery.txt'))
          .writeAsString('do-not-delete');

      final zipPath = p.join(temp.path, 'update.zip');
      await _writeZip(zipPath, {
        'kazumi.exe': 'new-exe'.codeUnits,
        'flutter_windows.dll': 'new-dll'.codeUnits,
        'data/app.so': 'new-so'.codeUnits,
        // A file collides with a directory, forcing a portable migration error.
        'data/settings': 'incompatible-file'.codeUnits,
      });
      await expectLater(
        VanillaKazumiAppUpdater.applyPortableZipToDir(
          zipPath: zipPath,
          targetAppDir: appDir.path,
          selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
          isRunningCheck: (_) async => false,
        ),
        throwsA(
          isA<VanillaKazumiUpdateException>().having(
            (e) => e.message,
            'message',
            contains('旧文件迁移失败'),
          ),
        ),
      );
      expect(
        await File(p.join(appDir.path, 'kazumi.exe')).readAsString(),
        'old-exe',
      );
      expect(
        await File(p.join(appDir.path, 'data', 'settings', 'profile.json'))
            .readAsString(),
        'user-profile',
      );
      expect(
        await File(p.join(appDir.path, 'notes.txt')).readAsString(),
        'old-note',
      );
      expect(
        await File(p.join(priorBackup.path, 'recovery.txt')).readAsString(),
        'do-not-delete',
      );
      expect(await File(zipPath).exists(), isTrue);

      // A later successful attempt must not clean up any earlier backup.
      await _writeZip(zipPath, {
        'kazumi.exe': 'new-exe'.codeUnits,
        'flutter_windows.dll': 'new-dll'.codeUnits,
        'data/app.so': 'new-so'.codeUnits,
      });
      await VanillaKazumiAppUpdater.applyPortableZipToDir(
        zipPath: zipPath,
        targetAppDir: appDir.path,
        selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
        isRunningCheck: (_) async => false,
      );
      expect(
        await File(p.join(appDir.path, 'kazumi.exe')).readAsString(),
        'new-exe',
      );
      expect(
        await File(p.join(appDir.path, 'data', 'settings', 'profile.json'))
            .readAsString(),
        'user-profile',
      );
      expect(
        await File(p.join(priorBackup.path, 'recovery.txt')).readAsString(),
        'do-not-delete',
      );
      expect(
        temp
            .listSync()
            .where(
              (entry) =>
                  p.basename(entry.path).startsWith('.Kazumi.studio-sync-'),
            )
            .map((entry) => entry.path),
        [priorBackup.path],
      );
    });

    for (final restoreFails in [false, true]) {
      test(
        'reports replacement failure with restoreFails=$restoreFails',
        () async {
          final temp = await Directory.systemTemp.createTemp(
            'kazumi_rollback_',
          );
          addTearDown(() async {
            if (await temp.exists()) await temp.delete(recursive: true);
          });
          final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
          await File(p.join(appDir.path, 'kazumi.exe'))
              .writeAsString('old-exe');
          await File(p.join(appDir.path, 'notes.txt'))
              .writeAsString('old-note');
          final zipPath = p.join(temp.path, 'update.zip');
          await _writeZip(zipPath, {
            'kazumi.exe': 'new-exe'.codeUnits,
            'flutter_windows.dll': 'new-dll'.codeUnits,
            'data/app.so': 'new-so'.codeUnits,
          });

          String? recoveryPath;
          await expectLater(
            VanillaKazumiAppUpdater.applyPortableZipToDir(
              zipPath: zipPath,
              targetAppDir: appDir.path,
              selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
              isRunningCheck: (_) async => false,
              renameDirectoryOverride: (source, destination) async {
                if (p.equals(source.path, appDir.path)) {
                  recoveryPath = destination;
                  return source.rename(destination);
                }
                if (restoreFails || source.path != recoveryPath) {
                  throw FileSystemException(
                    'simulated rename failure',
                    source.path,
                  );
                }
                return source.rename(destination);
              },
            ),
            throwsA(
              isA<VanillaKazumiUpdateException>().having(
                (e) => e.message,
                'message',
                restoreFails ? contains('原目录恢复失败') : contains('已恢复原目录'),
              ),
            ),
          );

          expect(recoveryPath, isNotNull);
          final oldDir = restoreFails ? recoveryPath! : appDir.path;
          expect(
            await File(p.join(oldDir, 'kazumi.exe')).readAsString(),
            'old-exe',
          );
          expect(
            await File(p.join(oldDir, 'notes.txt')).readAsString(),
            'old-note',
          );
          expect(await Directory(recoveryPath!).exists(), restoreFails);
          expect(await File(zipPath).exists(), isTrue);
        },
      );
    }

    test('rejects running process without altering target files', () async {
      final temp = await Directory.systemTemp.createTemp('kazumi_apply_run_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });

      final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
      await File(p.join(appDir.path, 'kazumi.exe')).writeAsString('old-exe');
      final zipPath = p.join(temp.path, 'update.zip');
      await _writeZip(zipPath, {'kazumi.exe': 'new-exe'.codeUnits});

      await expectLater(
        () => VanillaKazumiAppUpdater.applyPortableZipToDir(
          zipPath: zipPath,
          targetAppDir: appDir.path,
          selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
          isRunningCheck: (_) async => true,
        ),
        throwsA(
          isA<VanillaKazumiUpdateException>()
              .having((e) => e.isRunningProcess, 'isRunningProcess', isTrue),
        ),
      );
      expect(
        await File(p.join(appDir.path, 'kazumi.exe')).readAsString(),
        'old-exe',
      );
    });

    test('rejects incomplete ZIP and Zip Slip entries safely', () async {
      final temp = await Directory.systemTemp.createTemp('kazumi_apply_bad_');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });

      final appDir = Directory(p.join(temp.path, 'Kazumi'))..createSync();
      await File(p.join(appDir.path, 'kazumi.exe')).writeAsString('old-exe');

      final incompleteZip = p.join(temp.path, 'incomplete.zip');
      await _writeZip(incompleteZip, {'readme.txt': 'nope'.codeUnits});
      await expectLater(
        () => VanillaKazumiAppUpdater.applyPortableZipToDir(
          zipPath: incompleteZip,
          targetAppDir: appDir.path,
          selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
          isRunningCheck: (_) async => false,
        ),
        throwsA(isA<VanillaKazumiUpdateException>()),
      );

      final traversalZip = p.join(temp.path, 'slip.zip');
      await _writeZip(traversalZip, {'../evil.txt': 'bad'.codeUnits});
      await expectLater(
        () => VanillaKazumiAppUpdater.applyPortableZipToDir(
          zipPath: traversalZip,
          targetAppDir: appDir.path,
          selfExeDirOverride: p.join(temp.path, 'KazumiStudio'),
          isRunningCheck: (_) async => false,
        ),
        throwsA(isA<VanillaKazumiUpdateException>()),
      );
      expect(
        await File(p.join(appDir.path, 'kazumi.exe')).readAsString(),
        'old-exe',
      );
      expect(await File(p.join(temp.path, 'evil.txt')).exists(), isFalse);
    });
  });

  group('UpstreamKazumiUpdateService', () {
    UpdateInfo makeRelease(String version) => UpdateInfo(
          version: version,
          description: 'Release $version',
          downloadUrl: '',
          releaseNotes: 'https://example.com/$version',
          publishedAt: '2026-12-15T12:00:00Z',
          installationType: InstallationType.windowsPortable,
          availableInstallationTypes: const [InstallationType.windowsPortable],
          assets: const [],
        );

    test('tracks kernel freshness, deduplicates alerts, and syncs vanilla first then Studio', () async {
      final store = <String, dynamic>{};
      final alerts = <({String title, String body})>[];
      final callOrder = <String>[];

      var upstreamVersion = '2.5.1';
      var studioVersion = '2.5.0.6';
      var localVanillaVersion = '2.5.0';

      final vanillaApp = LocalVanillaKazumiApp(
        kind: VanillaKazumiInstallKind.portable,
        installDir: r'D:\Apps\Kazumi',
        executablePath: r'D:\Apps\Kazumi\kazumi.exe',
        installedVersion: localVanillaVersion,
        displayLabel: '原版 Kazumi (便携版)',
      );

      final service = UpstreamKazumiUpdateService.forTest(
        readCurrentStudioVersion: () => '2.5.0.6',
        readStore: (k) => store[k],
        writeStore: (k, v) async => store[k] = v,
        fetchUpstreamRelease: () async => makeRelease(upstreamVersion),
        fetchStudioRelease: () async => makeRelease(studioVersion),
        scanVanillaApps: () async => [
          vanillaApp.copyWith(installedVersion: localVanillaVersion),
        ],
        applyVanillaUpdate: ({
          required app,
          required upstreamRelease,
          required source,
          required cancelToken,
          required onProgress,
          required onStageChanged,
          closeIfRunning = false,
        }) async {
          callOrder.add('vanilla:${upstreamRelease.version}');
          localVanillaVersion = upstreamRelease.version;
          onProgress(1.0);
          return upstreamRelease.version;
        },
        applyStudioUpdate: (release, source) async {
          callOrder.add('studio:${release.version}');
        },
      );

      await service.checkNow(
        notifyOnNew: true,
        onNewAlert: (t, b) => alerts.add((title: t, body: b)),
      );

      expect(service.hasNewerUpstreamKernel, isTrue);
      expect(service.hasNewerStudioRelease, isFalse);
      expect(service.studioReleaseIncludesLatestKernel, isFalse);
      expect(service.hasNewerVanillaAppUpdate, isTrue);
      expect(alerts.length, 1);

      // Re-checking same version does not fire duplicate alert.
      await service.checkNow(
        notifyOnNew: true,
        onNewAlert: (t, b) => alerts.add((title: t, body: b)),
      );
      expect(alerts.length, 1);

      // Now CI publishes Studio 2.5.1.1 carrying the 2.5.1 kernel.
      studioVersion = '2.5.1.1';
      await service.checkNow(
        notifyOnNew: true,
        onNewAlert: (t, b) => alerts.add((title: t, body: b)),
      );
      expect(service.hasNewerStudioRelease, isTrue);
      expect(service.studioReleaseIncludesLatestKernel, isTrue);
      expect(alerts.length, 2);

      // Synchronized update must update local vanilla Kazumi BEFORE triggering Studio restart.
      final syncResult = await service.syncUpdateAll(
        source: UpdateDownloadSource.mirror,
      );
      expect(syncResult.vanillaUpdated, isTrue);
      expect(syncResult.studioTriggered, isTrue);
      expect(callOrder, ['vanilla:2.5.1', 'studio:2.5.1.1']);
      expect(service.linkedVanillaApp?.installedVersion, '2.5.1');
    });
  });

  testWidgets('CustomUpdateSettingsPage renders status and controls without overflow', (
    tester,
  ) async {
    final store = <String, dynamic>{};
    final service = UpstreamKazumiUpdateService.forTest(
      readCurrentStudioVersion: () => '2.5.0.6',
      readStore: (k) => store[k],
      writeStore: (k, v) async => store[k] = v,
      fetchUpstreamRelease: () async => null,
      fetchStudioRelease: () async => null,
      scanVanillaApps: () async => const [
        LocalVanillaKazumiApp(
          kind: VanillaKazumiInstallKind.portable,
          installDir: r'D:\Apps\Kazumi',
          executablePath: r'D:\Apps\Kazumi\kazumi.exe',
          installedVersion: '2.5.0',
          displayLabel: '原版 Kazumi (便携版)',
        ),
      ],
    );
    await service.scanLocalVanillaApps(autoLinkFirst: true);

    await tester.binding.setSurfaceSize(const Size(1100, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: CustomUpdateSettingsPage(
          service: service,
          autoCheckOnMount: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('原版 Kazumi 内核实时追踪与同步更新'), findsOneWidget);
    expect(find.text('本机原版 Kazumi 应用程序'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('启动时检查更新'),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('启动时检查更新'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
