import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/liquid_option_bar.dart';
import 'package:kazumi/custom/widgets/liquid_pill_nav.dart';

void main() {
  testWidgets('only empty navigation space drags the Windows frame', (
    tester,
  ) async {
    const channel = MethodChannel('window_manager');
    final calls = <String>[];
    Offset? movedTo;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getBounds') {
        return {'x': 20.0, 'y': 30.0, 'width': 800.0, 'height': 600.0};
      }
      if (call.method == 'setBounds') {
        movedTo = Offset(call.arguments['x'], call.arguments['y']);
      }
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidPillNavBar(
            items: const [
              LiquidNavItem(id: 'a', label: '推荐'),
              LiquidNavItem(id: 'b', label: '新番'),
            ],
            activeId: 'a',
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final lens = tester.getRect(find.byType(LiquidOptionBar));
    final start = lens.centerLeft - const Offset(48, 0);
    final pointer = await tester.startGesture(start);
    await pointer.moveBy(const Offset(45, 20));
    await tester.pump();
    await pointer.up();
    await tester.pumpAndSettle();
    expect(movedTo, const Offset(65, 50));
    expect(calls, contains('startDragging'));
    calls.clear();
    await tester.drag(find.text('推荐'), const Offset(65, 0));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('startDragging')));
    expect(calls, isNot(contains('setBounds')));
  }, skip: !Platform.isWindows);

  testWidgets(
    'navigation lens loads, retargets during travel and supports dragging',
    (tester) async {
      final calls = <String>[];
      var active = 'a';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => LiquidPillNavBar(
                items: const [
                  LiquidNavItem(
                    id: 'a',
                    label: '推荐',
                    icon: Icons.explore_outlined,
                  ),
                  LiquidNavItem(id: 'b', label: '新番'),
                  LiquidNavItem(id: 'c', label: '追番', badgeCount: 133),
                  LiquidNavItem(id: 'd', label: '我的'),
                ],
                activeId: active,
                onSelect: (id) {
                  calls.add(id);
                  update(() => active = id);
                },
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('assets/custom/liquid_options.frag'),
      );
      await tester.pumpAndSettle();
      final shot = tester.widget<SnapshotWidget>(find.byType(SnapshotWidget));
      expect(shot.controller.allowSnapshotting, isTrue);
      expect(find.text('99+'), findsOneWidget);
      await tester.tap(find.text('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(find.text('新番'));
      await tester.pumpAndSettle();
      expect(calls, ['d', 'b']);
      final start = tester.getCenter(find.text('新番'));
      final end = tester.getCenter(find.text('追番'));
      await tester.timedDragFrom(
        start,
        end - start,
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
      expect(calls, ['d', 'b', 'c']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('filters scroll independently and respect reduced motion', (
    tester,
  ) async {
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Center(
            child: SizedBox(
              width: 220,
              child: StatefulBuilder(
                builder: (context, update) => LiquidOptionBar(
                  tokens: LiquidGlassTokens.current(),
                  selected: index,
                  labels: [for (int i = 0; i < 12; i++) Text('Tag $i')],
                  onSelect: (i) => update(() => index = i),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(LiquidOptionBar), const Offset(-900, 0));
    await tester.pumpAndSettle();
    expect(index, 0);
    await tester.tap(find.text('Tag 11'));
    await tester.pump();
    expect(index, 11);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders pure-white liquid glass option bar in light and dark modes', (
    tester,
  ) async {
    for (final isDark in [false, true]) {
      final tokens = LiquidGlassTokens.resolve(
        isDarkMode: isDark,
        solidColorValue: isDark
            ? CustomStorage.defaultDarkSolidColor
            : CustomStorage.defaultLightSolidColor,
        bgMode: CustomBgMode.solid,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidOptionBar(
                tokens: tokens,
                navigation: true,
                selected: 1,
                labels: const [
                  Text('推荐'),
                  Text('新番'),
                  Text('追番'),
                  Text('我的'),
                ],
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('assets/custom/liquid_options.frag'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
