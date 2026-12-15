import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/core_module.dart';
import 'package:kazumi/custom/pages/custom_player_hud.dart';
import 'package:kazumi/custom/storage/custom_storage.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/player/controller/player_super_resolution.dart';
import 'package:kazumi/pages/player/player_controller.dart';
import 'package:kazumi/pages/player/player_panel_hold.dart';
import 'package:kazumi/pages/video/video_controller.dart';
import 'package:kazumi/pages/video/video_playback_args.dart';
import 'package:kazumi/plugins/anti_crawler_config.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/repositories/download_repository.dart';
import 'package:kazumi/services/download/download_manager.dart';
import 'package:kazumi/services/player/audio_controller.dart';
import 'package:kazumi/services/shaders/shader_asset_service.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationSupportPath() async => root.path;
}

BangumiItem _makeBangumi() {
  return BangumiItem(
    id: 42,
    type: 2,
    name: 'Test Anime',
    nameCn: '测试番剧',
    summary: '',
    airDate: '2026-04-01',
    airWeekday: 3,
    rank: 1,
    images: const {},
    tags: const [],
    alias: const [],
    ratingScore: 8.5,
    votes: 100,
    votesCount: const [],
    info: '',
  );
}

Plugin _makePlugin() {
  return Plugin.fromTemplate()
    ..name = 'TestRule'
    ..antiCrawlerConfig = AntiCrawlerConfig(
      enabled: false,
      captchaType: CaptchaType.imageCaptcha,
      captchaImage: '',
      captchaInput: '',
      captchaButton: '',
    );
}

Module _makeTestModule(WidgetBuilder childBuilder) {
  return createModule(
    register: (c) {
      c
        ..module(coreModule)
        ..route('/', child: (context, _) => childBuilder(context));
    },
  );
}

class _HudHarness extends StatefulWidget {
  const _HudHarness({
    required this.playerController,
    required this.videoPageController,
    required this.onVideoSurfaceTap,
    required this.onBackPressed,
    required this.onNextEpisode,
    required this.onToggleSidePanel,
    required this.onFullscreen,
    required this.onProgressDragStart,
    required this.onProgressDragEnd,
    this.onShowSuperResolution,
    this.fillsWindow = true,
  });

  final PlayerController playerController;
  final VideoPageController videoPageController;
  final VoidCallback onVideoSurfaceTap;
  final VoidCallback onBackPressed;
  final VoidCallback onNextEpisode;
  final VoidCallback onToggleSidePanel;
  final VoidCallback onFullscreen;
  final VoidCallback onProgressDragStart;
  final void Function(bool cancelled) onProgressDragEnd;
  final VoidCallback? onShowSuperResolution;
  final bool fillsWindow;

  @override
  State<_HudHarness> createState() => _HudHarnessState();
}

class _HudHarnessState extends State<_HudHarness> with TickerProviderStateMixin {
  late final AnimationController _panelVisibilityController =
      AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1.0,
  );
  final FocusNode _keyboardFocus = FocusNode();

  @override
  void dispose() {
    _panelVisibilityController.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onVideoSurfaceTap,
              child: Container(
                color: Colors.black,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
            CustomPlayerHud(
              fillsWindow: widget.fillsWindow,
              playerController: widget.playerController,
              videoPageController: widget.videoPageController,
              onBackPressed: widget.onBackPressed,
              setPlaybackSpeed: (speed) async {
                widget.playerController.playback.playerSpeed = speed;
              },
              showDanmakuSwitch: () {},
              onToggleSidePanel: widget.onToggleSidePanel,
              handleFullscreen: widget.onFullscreen,
              enterAndroidPictureInPicture: () async {},
              handleScreenShot: () {},
              showScreenshotCandidates: () {},
              onNextEpisode: widget.onNextEpisode,
              handleProgressBarDragStart: widget.onProgressDragStart,
              handleProgressBarDragEnd: widget.onProgressDragEnd,
              showSuperResolutionDialog: widget.onShowSuperResolution ?? () {},
              panelVisibilityController: _panelVisibilityController,
              keyboardFocus: _keyboardFocus,
              acquirePlayerPanelHold: () => PlayerPanelHold(onRelease: () {}),
              onMenuVisibilityChanged: (_) {},
              handleDanmaku: () {},
              skipOP: () {},
              showVideoInfo: () {},
              showSyncPlayPanel: () {},
              pauseForTimedShutdown: () {},
              disableAnimations: true,
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  late Directory root;
  final originalPathProvider = PathProviderPlatform.instance;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('kazumi_player_hud_test_');
    PathProviderPlatform.instance = _TestPathProvider(root);
    Hive.init(root.path);
    await GStorage.init();
    await CustomStorage.instance.init();
  });

  tearDownAll(() async {
    await Hive.close();
    PathProviderPlatform.instance = originalPathProvider;
    await root.delete(recursive: true);
  });

  Future<
      ({
        PlayerController playerController,
        VideoPageController videoPageController,
        List<MethodCall> windowCalls,
      })> mountHarness(
    WidgetTester tester, {
    Size surfaceSize = const Size(1280, 720),
    VoidCallback? onVideoSurfaceTap,
    VoidCallback? onBackPressed,
    VoidCallback? onNextEpisode,
    VoidCallback? onToggleSidePanel,
    VoidCallback? onFullscreen,
    VoidCallback? onProgressDragStart,
    void Function(bool cancelled)? onProgressDragEnd,
    VoidCallback? onShowSuperResolution,
    bool fillsWindow = true,
  }) async {
    final windowCalls = <MethodCall>[];
    const windowChannel = MethodChannel('window_manager');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(windowChannel, (call) async {
      windowCalls.add(call);
      switch (call.method) {
        case 'isFullScreen':
        case 'isMaximized':
          return false;
        case 'getPosition':
        case 'getBounds':
          return <String, double>{
            'x': 100.0,
            'y': 100.0,
            'width': surfaceSize.width,
            'height': surfaceSize.height,
          };
        default:
          return null;
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(windowChannel, null));

    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late PlayerController playerController;
    late VideoPageController videoPageController;
    var controllersCreated = false;

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    await tester.pumpWidget(
      ModularApp(
        module: _makeTestModule((context) {
          if (!controllersCreated) {
            controllersCreated = true;
            playerController = PlayerController(
              inject<ShaderAssetService>(),
              inject<DownloadController>(),
              inject<AudioController>(),
            );
            playerController.playback
              ..loading = false
              ..isBuffering = false
              ..playing = true
              ..volume = 80
              ..duration = const Duration(minutes: 24)
              ..currentPosition = const Duration(minutes: 2);
            playerController.panel.showVideoController = true;
            playerController.panel.lockPanel = false;

            videoPageController = VideoPageController(
              inject<HistoryController>(),
              inject<IDownloadRepository>(),
              inject<IDownloadManager>(),
            );
            videoPageController.applyPlaybackArgs(
              OnlineVideoPlaybackArgs(
                bangumiItem: _makeBangumi(),
                plugin: _makePlugin(),
                title: 'Test Anime',
                src: 'https://example.com/1',
                roads: [
                  Road(
                    name: 'Line1',
                    data: const ['ep1', 'ep2'],
                    identifier: const ['第 1 集', '第 2 集'],
                  ),
                ],
              ),
            );
            videoPageController.resetEpisodeState(episode: 1, road: 0);
          }

          return _HudHarness(
            playerController: playerController,
            videoPageController: videoPageController,
            onVideoSurfaceTap: onVideoSurfaceTap ?? () {},
            onBackPressed: onBackPressed ?? () {},
            onNextEpisode: onNextEpisode ?? () {},
            onToggleSidePanel: onToggleSidePanel ?? () {},
            onFullscreen: onFullscreen ?? () {},
            onProgressDragStart: onProgressDragStart ??
                () => playerController.seeking.beginInteractiveSeek(),
            onProgressDragEnd: onProgressDragEnd ??
                (cancelled) => playerController.seeking
                    .finishInteractiveSeek(cancelled: cancelled),
            onShowSuperResolution: onShowSuperResolution,
            fillsWindow: fillsWindow,
          );
        }),
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: ModularApp.routerConfigOf(context),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return (
      playerController: playerController,
      videoPageController: videoPageController,
      windowCalls: windowCalls,
    );
  }

  testWidgets(
    'fills viewport instead of collapsing to zero when playback starts',
    (tester) async {
      await mountHarness(tester);

      final hudBox = tester.renderObject<RenderBox>(find.byType(CustomPlayerHud));
      expect(hudBox.size, const Size(1280, 720));

      final sliderBox =
          tester.renderObject<RenderBox>(find.byType(DawnTiltSlider));
      expect(sliderBox.size.width, greaterThan(1000));
      expect(sliderBox.size.height, 30);

      expect(find.text('Test Anime · 第 1 集'), findsOneWidget);
      expect(find.text('02:00 / 24:00'), findsOneWidget);
      expect(find.text('正在缓冲…'), findsNothing);
    },
  );

  testWidgets(
    'stays full size across buffering to active playback transition',
    (tester) async {
      final harness = await mountHarness(tester);

      harness.playerController.playback.isBuffering = true;
      await tester.pump();

      expect(find.text('正在缓冲…'), findsOneWidget);
      expect(
        tester.renderObject<RenderBox>(find.byType(CustomPlayerHud)).size,
        const Size(1280, 720),
      );
      expect(
        tester.renderObject<RenderBox>(find.byType(DawnTiltSlider)).size.width,
        greaterThan(1000),
      );

      harness.playerController.playback.isBuffering = false;
      await tester.pump();

      expect(find.text('正在缓冲…'), findsNothing);
      expect(
        tester.renderObject<RenderBox>(find.byType(CustomPlayerHud)).size,
        const Size(1280, 720),
      );
      expect(
        tester.renderObject<RenderBox>(find.byType(DawnTiltSlider)).size.width,
        greaterThan(1000),
      );
    },
  );

  testWidgets(
    'handles HUD button actions and passes center taps through to video layer',
    (tester) async {
      var videoTaps = 0;
      var backTaps = 0;
      var nextTaps = 0;
      var sidePanelTaps = 0;
      var fullscreenTaps = 0;

      await mountHarness(
        tester,
        onVideoSurfaceTap: () => videoTaps++,
        onBackPressed: () => backTaps++,
        onNextEpisode: () => nextTaps++,
        onToggleSidePanel: () => sidePanelTaps++,
        onFullscreen: () => fullscreenTaps++,
      );

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      expect(backTaps, 1);

      await tester.tap(find.byIcon(Icons.skip_next_rounded));
      await tester.pump();
      expect(nextTaps, 1);

      await tester.tap(find.byIcon(Icons.menu_open_rounded));
      await tester.pump();
      expect(sidePanelTaps, 1);

      await tester.tap(find.byIcon(Icons.fullscreen_rounded));
      await tester.pump();
      expect(fullscreenTaps, 1);

      await tester.tapAt(const Offset(640, 360));
      await tester.pump();
      expect(videoTaps, 1);
    },
  );

  testWidgets(
    'supports dragging progress bar and cleanly resets on cancel',
    (tester) async {
      var dragStarts = 0;
      final dragEnds = <bool>[];
      late PlayerController playerController;

      final harness = await mountHarness(
        tester,
        onProgressDragStart: () {
          dragStarts++;
          playerController.seeking.beginInteractiveSeek();
        },
        onProgressDragEnd: (cancelled) {
          dragEnds.add(cancelled);
          playerController.seeking.finishInteractiveSeek(cancelled: cancelled);
        },
      );
      playerController = harness.playerController;

      final sliderRect = tester.getRect(find.byType(DawnTiltSlider));
      final startPoint = Offset(
        sliderRect.left + sliderRect.width * 0.25,
        sliderRect.center.dy,
      );
      final endPoint = Offset(
        sliderRect.left + sliderRect.width * 0.75,
        sliderRect.center.dy,
      );

      final drag = await tester.startGesture(
        startPoint,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(dragStarts, 1);

      await drag.moveTo(endPoint);
      await tester.pump();
      expect(
        playerController.playback.currentPosition.inMinutes,
        greaterThanOrEqualTo(17),
      );

      await drag.up();
      await tester.pumpAndSettle();
      expect(dragEnds, [false]);

      // Pointer cancel must reset drag state and trigger cancelled end callback.
      final cancelledDrag = await tester.startGesture(
        startPoint,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(dragStarts, 2);

      await cancelledDrag.cancel();
      await tester.pumpAndSettle();
      expect(dragEnds, [false, true]);
    },
  );

  testWidgets(
    'top title bar triggers window dragging',
    (tester) async {
      final harness = await mountHarness(tester);
      final titleCenter = tester.getCenter(find.text('Test Anime · 第 1 集'));

      final drag = await tester.startGesture(
        titleCenter,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(60, 25));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();

      if (Platform.isWindows) {
        expect(
          harness.windowCalls.map((c) => c.method),
          contains('startDragging'),
        );
      }
    },
  );

  testWidgets(
    'hidden HUD ignores pointer events on top and bottom bar regions',
    (tester) async {
      var videoTaps = 0;
      var backTaps = 0;
      var nextTaps = 0;

      final harness = await mountHarness(
        tester,
        onVideoSurfaceTap: () => videoTaps++,
        onBackPressed: () => backTaps++,
        onNextEpisode: () => nextTaps++,
      );

      final backPos = tester.getCenter(find.byIcon(Icons.arrow_back_rounded));
      final nextPos = tester.getCenter(find.byIcon(Icons.skip_next_rounded));

      harness.playerController.panel.showVideoController = false;
      await tester.pumpAndSettle();

      await tester.tapAt(backPos);
      await tester.tapAt(nextPos);
      await tester.pump();

      expect(backTaps, 0);
      expect(nextTaps, 0);
      expect(videoTaps, 2);
    },
  );

  testWidgets(
    'renders without layout overflow across desktop, medium, and compact viewports',
    (tester) async {
      for (final size in const [
        Size(1280, 720),
        Size(700, 500),
        Size(390, 844),
      ]) {
        final harness = await mountHarness(
          tester,
          surfaceSize: size,
          fillsWindow: size.width > size.height,
        );
        harness.playerController.playback
          ..duration = const Duration(hours: 1, minutes: 23, seconds: 45)
          ..currentPosition = const Duration(minutes: 45, seconds: 12);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected exception at viewport $size',
        );
      }
    },
  );

  testWidgets(
    'hover tooltip previews hovered time, hides with HUD, and Anime4K pill taps cleanly',
    (tester) async {
      var superResTaps = 0;
      final harness = await mountHarness(
        tester,
        onShowSuperResolution: () => superResTaps++,
      );
      harness.playerController.playback.superResolutionMode =
          SuperResolutionMode.efficiency;
      await tester.pump();

      await tester.tap(find.text('Anime4K'));
      await tester.pump();
      expect(superResTaps, 1);

      final sliderRect = tester.getRect(find.byType(DawnTiltSlider));
      final hoverGesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await hoverGesture.addPointer(location: Offset.zero);
      addTearDown(hoverGesture.removePointer);
      await hoverGesture.moveTo(
        Offset(
          sliderRect.left + sliderRect.width * 0.75,
          sliderRect.center.dy,
        ),
      );
      await tester.pump();
      expect(find.text('18:00'), findsOneWidget);

      harness.playerController.panel.showVideoController = false;
      await tester.pumpAndSettle();
      expect(find.text('18:00'), findsNothing);
    },
  );
}
