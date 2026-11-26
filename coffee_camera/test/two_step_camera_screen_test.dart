import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:coffee_camera/src/analysis/device_motion_service.dart';
import 'package:coffee_camera/src/camera/camera_service.dart';
import 'package:coffee_camera/src/capture/captured_image_processor.dart';
import 'package:coffee_camera/src/config/coffee_camera_config.dart';
import 'package:coffee_camera/src/models/camera_capture_result.dart';
import 'package:coffee_camera/src/models/target_geometry.dart';
import 'package:coffee_camera/src/ui/coffee_camera_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final saucerOnly in [false, true]) {
    testWidgets('V84 toolbar and manual capture (saucer=$saucerOnly)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CoffeeCameraScreen(
            config: const CoffeeCameraConfig(showQualityScore: false),
            saucerOnly: saucerOnly,
            cameraService: _FakeCameraService([]),
            motionService: _FakeMotionService(),
            imageProcessor: const _FakeImageProcessor(),
            onApproved: (_) {},
            onCancelled: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byTooltip('Kamerayı değiştir'), findsNothing);
      expect(find.byTooltip('Flaş'), findsOneWidget);
      expect(find.byKey(const Key('coffee-camera-light-hint')), findsOneWidget);
      expect(
        find.byKey(const Key('coffee-camera-quality-score')),
        findsNothing,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('coffee-camera-shutter')))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byTooltip('Flaş'));
      await tester.pump();
      expect(find.text('Bu kamerada ışık açılamadı.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final saucer in [false, true]) {
    testWidgets(
      'branded camera keeps real controls and excludes logo from review: $saucer',
      (tester) async {
        final file = await tester.runAsync(_createCaptureFile);
        final service = _FakeCameraService([file!.path]);
        CameraCaptureResult? approved;
        final presentation = CoffeeCameraPresentation(
          controlStyle: const ButtonStyle(
            foregroundColor: WidgetStatePropertyAll(Colors.brown),
            backgroundColor: WidgetStatePropertyAll(Colors.transparent),
            side: WidgetStatePropertyAll(BorderSide.none),
          ),
          backgroundImage: MemoryImage(Uint8List.fromList(_onePixelPng)),
          title: saucer ? 'Tabak Fotoğrafı' : 'Fincanını Tara',
          stepLabel: saucer ? 'İsteğe bağlı' : 'Serbest açı · 1/3',
          instruction: 'Fincanı sabit tut, kamerayı hareket ettir.',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: CoffeeCameraScreen(
              config: CoffeeCameraConfig(
                presentation: presentation,
                showQualityScore: false,
                strings: const CoffeeCameraStrings(
                  approve: 'Bu fotoğrafı kullan',
                ),
              ),
              saucerOnly: saucer,
              captureTitle: 'App step',
              cameraService: service,
              motionService: _FakeMotionService(),
              imageProcessor: const _FakeImageProcessor(),
              onApproved: (result) => approved = result,
              onCancelled: () {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byKey(const Key('coffee-camera-brand-watermark')),
          findsOneWidget,
        );
        expect(find.byTooltip('Analiz testi'), findsNothing);
        expect(
          find.byKey(const Key('coffee-camera-quality-score')),
          findsNothing,
        );
        expect(find.byKey(const Key('coffee-camera-light-hint')), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.byKey(const Key('coffee-camera-light-hint')),
          findsOneWidget,
        );
        if (!saucer) {
          expect(find.text('Otomatik · Açık'), findsOneWidget);
          await tester.tap(find.byKey(const Key('coffee-camera-auto-switch')));
          await tester.pump();
          expect(find.text('Otomatik · Kapalı'), findsOneWidget);
        } else {
          expect(
            find.byKey(const Key('coffee-camera-auto-switch')),
            findsNothing,
          );
        }
        final controlStyles = [
          for (final button in tester.widgetList<IconButton>(
            find.byType(IconButton),
          ))
            button.style!,
          if (!saucer)
            tester
                .widget<OutlinedButton>(
                  find.byKey(const Key('coffee-camera-auto-switch')),
                )
                .style!,
        ];
        for (final style in controlStyles) {
          expect(style.backgroundColor?.resolve({}), Colors.transparent);
          expect(style.side?.resolve({}), BorderSide.none);
          expect(style.foregroundColor?.resolve({}), Colors.brown);
        }
        await tester.tap(find.byKey(const Key('coffee-camera-shutter')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        await _pumpUntilFound(tester, find.text('Bu fotoğrafı kullan'));
        expect(
          find.byKey(const Key('coffee-camera-brand-watermark')),
          findsNothing,
        );
        expect(find.byKey(const Key('coffee-camera-light-hint')), findsNothing);
        await tester.tap(find.text('Bu fotoğrafı kullan'));
        await tester.pump();
        expect(approved, isNotNull);
        expect(approved!.mode, CameraCaptureMode.manual);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => _deleteIfExists(file.path));
      },
    );
  }

  for (final branded in [false, true]) {
    testWidgets(
      'finish save failure keeps camera open and can be retried (branded=$branded)',
      (tester) async {
        var calls = 0;
        var cancelled = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: CoffeeCameraScreen(
              config: CoffeeCameraConfig(
                presentation: branded
                    ? CoffeeCameraPresentation(
                        backgroundImage: MemoryImage(
                          Uint8List.fromList(_onePixelPng),
                        ),
                        title: 'Fincanını Tara',
                      )
                    : null,
              ),
              cameraService: _FakeCameraService([]),
              motionService: _FakeMotionService(),
              imageProcessor: const _FakeImageProcessor(),
              onApproved: (_) => fail('Must not add an unapproved capture'),
              onCancelled: () => cancelled++,
              onFinishSequence: () async {
                if (++calls == 1) {
                  throw const FileSystemException('Synthetic save failure');
                }
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const Key('coffee-finish-sequence')));
        await tester.pump();
        expect(cancelled, 0);
        expect(find.textContaining('Çekim bitirilemedi.'), findsOneWidget);
        expect(
          tester
              .widget<TextButton>(
                find.byKey(const Key('coffee-finish-sequence')),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.byKey(const Key('coffee-finish-sequence')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(calls, 2);
        expect(cancelled, 1);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'finish sequence is single flight and durably saved (branded=$branded)',
      (tester) async {
        final pending = Completer<void>();
        var calls = 0;
        var cancelled = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: CoffeeCameraScreen(
              config: CoffeeCameraConfig(
                presentation: branded
                    ? CoffeeCameraPresentation(
                        backgroundImage: MemoryImage(
                          Uint8List.fromList(_onePixelPng),
                        ),
                        title: 'Fincanını Tara',
                      )
                    : null,
              ),
              cameraService: _FakeCameraService([]),
              motionService: _FakeMotionService(),
              imageProcessor: const _FakeImageProcessor(),
              onApproved: (_) {
                fail('Must not approve a new capture');
              },
              onCancelled: () => cancelled++,
              onFinishSequence: () {
                calls++;
                return pending.future;
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final action = tester
            .widget<TextButton>(find.byKey(const Key('coffee-finish-sequence')))
            .onPressed!;
        action();
        action();
        await tester.pump(const Duration(milliseconds: 50));
        expect(calls, 1);
        expect(cancelled, 0);
        pending.complete();
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(cancelled, 1);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'standalone saucer approves without a cup and retains saucer crop',
    (tester) async {
      final service = _FakeCameraService(['missing-saucer-only.png']);
      CameraCaptureResult? approved;
      await tester.pumpWidget(
        MaterialApp(
          home: CoffeeCameraScreen(
            saucerOnly: true,
            captureTitle: 'Tabak · İsteğe bağlı',
            cameraService: service,
            motionService: _FakeMotionService(),
            imageProcessor: const _FakeImageProcessor(),
            onApproved: (value) => approved = value,
            onCancelled: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Tabak · İsteğe bağlı'), findsOneWidget);
      expect(find.byKey(const Key('coffee-finish-sequence')), findsNothing);
      await tester.tap(find.byKey(const Key('coffee-camera-shutter')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await _pumpUntilFound(tester, find.text('Fotoğrafı onayla'));
      await tester.tap(find.text('Fotoğrafı onayla'));
      await tester.pump();
      expect(approved?.filePath, 'missing-saucer-only.png');
      expect(approved?.croppedCupPath, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    },
  );

  testWidgets('single capture preserves optional app context through review', (
    tester,
  ) async {
    const capturePath = 'missing-single-context.png';
    final service = _FakeCameraService([capturePath]);
    CameraCaptureResult? approved;

    await tester.pumpWidget(
      MaterialApp(
        home: CoffeeCameraScreen(
          captureTitle: '1 / 3 · Üst açı',
          captureInstruction: 'Fincanın iç yüzeyini yukarıdan göster.',
          cameraService: service,
          motionService: _FakeMotionService(),
          imageProcessor: const _FakeImageProcessor(),
          onApproved: (result) => approved = result,
          onCancelled: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('1 / 3 · Üst açı'), findsOneWidget);
    expect(
      find.byKey(const Key('coffee-camera-capture-instruction')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('coffee-camera-shutter')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await _pumpUntilFound(tester, find.text('Fotoğrafı onayla'));

    expect(find.text('1 / 3 · Üst açı'), findsOneWidget);
    expect(
      find.byKey(const Key('coffee-camera-preview-instruction')),
      findsOneWidget,
    );

    await tester.tap(find.text('Fotoğrafı onayla'));
    await tester.pump();
    expect(approved?.filePath, capturePath);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });

  testWidgets(
    'step effects stay active and cup restarts after returning from saucer',
    (tester) async {
      final files = await tester.runAsync(() async {
        return [await _createCaptureFile(), await _createCaptureFile()];
      });
      final cupFile = files![0];
      final unusedSaucerFile = files[1];
      final service = _FakeCameraService([cupFile.path, unusedSaucerFile.path]);

      await tester.pumpWidget(
        MaterialApp(
          home: CoffeeCameraScreen.flow(
            config: const CoffeeCameraConfig(
              requireSaucerCapture: true,
              backgroundBlurSigma: 5,
              handleGuide: CameraHandleGuide.right,
            ),
            cameraService: service,
            motionService: _FakeMotionService(),
            imageProcessor: const _FakeImageProcessor(),
            onCompleted: (_) {},
            onCancelled: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('coffee-camera-target-overlay')), findsOne);
      expect(find.byKey(const Key('coffee-camera-background-focus')), findsOne);
      expect(_effectsTicker(tester).enabled, isTrue);
      expect(find.byKey(const Key('coffee-camera-auto-switch')), findsOne);
      expect(
        find.byKey(const Key('coffee-camera-saucer-residue-basic-effect')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('coffee-camera-shutter')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await _pumpUntilFound(tester, find.text('Fotoğrafı onayla'));
      expect(find.text('1/2 Fincan çekimi'), findsOne);

      await tester.tap(find.text('Fotoğrafı onayla'));
      await tester.pump();
      await _pumpUntilFound(tester, find.text('2/2 Tabak çekimi'));
      expect(
        find.byKey(const Key('coffee-camera-background-focus')),
        findsNothing,
      );
      expect(find.text('2/2 Tabak çekimi'), findsOne);
      expect(find.byKey(const Key('coffee-camera-target-overlay')), findsOne);
      expect(_effectsTicker(tester).enabled, isTrue);
      expect(find.byKey(const Key('coffee-camera-auto-switch')), findsNothing);
      expect(find.byKey(const Key('coffee-camera-scan-effect')), findsNothing);
      expect(
        find.byKey(const Key('coffee-camera-saucer-residue-basic-effect')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Geri'));
      await tester.pump();
      await _pumpUntilFound(tester, find.text('Yeniden çek'));
      expect(find.text('1/2 Fincan çekimi'), findsOne);

      final retake = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Yeniden çek'),
      );
      await tester.runAsync(() async {
        retake.onPressed!();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('coffee-camera-target-overlay')), findsOne);
      expect(_effectsTicker(tester).enabled, isTrue);
      expect(find.byKey(const Key('coffee-camera-auto-switch')), findsOne);
      expect(
        find.byKey(const Key('coffee-camera-saucer-residue-basic-effect')),
        findsNothing,
      );
      expect(service.startFrameStreamCalls, 3);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.runAsync(() => _deleteIfExists(unusedSaucerFile.path));
    },
    timeout: const Timeout(Duration(seconds: 15)),
  );
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Expected widget was not rendered: $finder');
}

TickerMode _effectsTicker(WidgetTester tester) {
  return tester.widget<TickerMode>(
    find.byKey(const Key('coffee-camera-effects-ticker')),
  );
}

Future<File> _createCaptureFile() async {
  final file = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}'
    'coffee-camera-screen-${DateTime.now().microsecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(_onePixelPng);
  return file;
}

Future<void> _deleteIfExists(String path) async {
  final file = File(path);
  if (await file.exists()) await file.delete();
}

class _FakeMotionService extends DeviceMotionService {
  @override
  MotionSnapshot get snapshot =>
      const MotionSnapshot(isAvailable: true, angleDegrees: 0, isStable: true);

  @override
  void start() {}

  @override
  Future<void> stop() async {}
}

class _FakeImageProcessor extends CapturedImageProcessor {
  const _FakeImageProcessor();

  @override
  Future<ProcessedCapture> process({
    required String path,
    required Size viewportSize,
    required CoffeeCameraConfig config,
    Rect? normalizedCupBounds,
    Rect? normalizedSubjectBounds,
    bool previewMirrored = false,
    bool createCrop = true,
    TargetGeometry? targetGeometry,
    double? cropPaddingRatio,
    String cropFileSuffix = 'cup_crop',
  }) async {
    return ProcessedCapture(
      originalPath: path,
      originalWidth: 1,
      originalHeight: 1,
      originalBytes: 1,
    );
  }
}

class _FakeCameraService implements CameraService {
  _FakeCameraService(this.capturePaths);

  final List<String> capturePaths;
  var _captureIndex = 0;
  var _initialized = false;
  var startFrameStreamCalls = 0;

  @override
  CameraController? get controller => null;

  @override
  CameraDescription? get description => null;

  @override
  FlashMode get flashMode => FlashMode.off;

  @override
  bool get hasMultipleCameras => false;

  @override
  bool get isInitialized => _initialized;

  @override
  Future<void> initialize() async => _initialized = true;

  @override
  Future<void> resume() async => _initialized = true;

  @override
  Future<void> pause() async => _initialized = false;

  @override
  Future<void> dispose() async => _initialized = false;

  @override
  Future<void> cycleFlashMode() async {}

  @override
  Future<void> setFocusPoint(Offset point) async {}

  @override
  Future<void> startFrameStream(
    void Function(CameraImage image) onFrame,
  ) async {
    startFrameStreamCalls++;
  }

  @override
  Future<void> stopFrameStream() async {}

  @override
  Future<void> switchCamera() async {}

  @override
  Future<XFile> takePicture() async {
    return XFile(capturePaths[_captureIndex++]);
  }
}

const _onePixelPng = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
