import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/app_module.dart';
import 'package:kazumi/custom/widgets/liquid_option_bar.dart';
import 'package:kazumi/custom/widgets/liquid_pill_nav.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final Directory root;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

void main() {
  late Directory root;
  final original = PathProviderPlatform.instance;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('kazumi_nav_test_');
    PathProviderPlatform.instance = _Paths(root);
    Hive.init(root.path);
    await GStorage.init();
  });
  tearDownAll(() async {
    await Hive.close();
    PathProviderPlatform.instance = original;
    await root.delete(recursive: true);
  });

  testWidgets('real tab routes keep the active glass lens mounted', (
    tester,
  ) async {
    const channel = MethodChannel('window_manager');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ModularApp(
        module: appModule,
        initialRoute: '/tab/my/',
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: ModularApp.routerConfigOf(context),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final nav = find.byType(LiquidPillNavBar);
    final bar = find.descendant(
      of: nav,
      matching: find.byType(LiquidOptionBar),
    );
    final lens = tester.state(bar);
    expect(tester.widget<LiquidOptionBar>(bar).selected, 3);

    final snapshot = tester.widget<SnapshotWidget>(
      find.descendant(of: bar, matching: find.byType(SnapshotWidget)),
    );
    var frames = 0;
    snapshot.painter.addListener(() => frames++);
    await tester.tap(find.descendant(of: nav, matching: find.text('追番')));
    await tester.pump();
    // After pointer-up the same painter must keep animating across frames.
    await tester.pump(const Duration(milliseconds: 60));
    final duringTravel = frames;
    await tester.pump(const Duration(milliseconds: 50));
    expect(frames, greaterThan(duringTravel));
    expect(tester.state(bar), same(lens));
    expect(tester.widget<LiquidOptionBar>(bar).selected, 2);
    expect(
      tester.element(nav).routeState(listen: false).uri.path,
      '/tab/collect/',
    );
    expect(find.text('我的追番库'), findsOneWidget);
    await tester.pumpAndSettle();

    final from = tester.getCenter(
      find.descendant(of: nav, matching: find.text('追番')),
    );
    final to = tester.getCenter(
      find.descendant(of: nav, matching: find.text('我的')),
    );
    final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    // Continuous input must move the lens before the first pause or mouse-up.
    final Animation<double> position = (snapshot.painter as dynamic).position;
    for (var step = 1; step <= 16; step++) {
      await drag.moveTo(Offset.lerp(from, to, step / 20)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(position.value, inExclusiveRange(2.3, 2.9));
    await tester.pump(const Duration(milliseconds: 160));
    final whileHeld = frames;
    await tester.pump(const Duration(milliseconds: 16));
    expect(frames, greaterThan(whileHeld));
    expect(tester.widget<LiquidOptionBar>(bar).selected, 2);
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.state(bar), same(lens));
    expect(tester.widget<LiquidOptionBar>(bar).selected, 3);
    expect(tester.element(nav).routeState(listen: false).uri.path, '/tab/my/');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
