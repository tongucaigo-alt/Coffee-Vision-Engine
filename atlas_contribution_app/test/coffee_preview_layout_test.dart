import 'coffee_action_finder.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/contribution_home.dart';
import 'package:atlas_contribution_app/src/models.dart';
import 'package:atlas_contribution_app/src/cropped_photo.dart';
import 'package:atlas_contribution_app/src/coffee_controls.dart';
import 'contribution_save_status_test.dart' show MemoryStore, PausedService;
import 'photo_set_test.dart' show SetPicker, setDraft, setImage;
import 'suitability_fixture.dart';
import 'visual_capture.dart' as visual;

class _RejectChecksum extends SupportedSuitability {
  _RejectChecksum(this.checksum);
  final String checksum;

  @override
  Future<Map<String, dynamic>> assess(
    File file,
    ContributionPhoto p, {
    bool retry = false,
  }) async => {
    ...await super.assess(file, p, retry: retry),
    if (p.checksum == checksum) 'status': 'unsuitable',
  };
}

void main({
  Future<void> Function(String)? capture,
  Future<Uint8List> Function()? photoBytes,
  bool device = false,
}) {
  final frames = <String, Rect>{};
  setUpAll(() async {
    for (final (name, asset) in [
      ('Literata', 'assets/brand/Literata.ttf'),
      ('Plus Jakarta Sans', 'assets/brand/PlusJakartaSans.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(asset))).load();
    }
  });
  if (capture == null) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('narrow rejected photo can be replaced in place at $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 700);
        addTearDown(tester.view.reset);
        late Directory temp;
        late MemoryStore store;
        await tester.runAsync(() async {
          temp = await Directory.systemTemp.createTemp('atlas-rejected-');
          store = MemoryStore(temp, setDraft());
          for (var i = 0; i < 2; i++) {
            final imported = await store.importGallery(setImage(i));
            final photo = imported
                .asSetPhoto(photoId: 'cup-$i')
                .annotated([], PhotoDecision.skipped);
            store.draft = store.draft!.withPhoto(photo);
          }
          store.draft = store.draft!.copy(
            cupSelectionDone: true,
            saucerDecided: true,
          );
        });
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() => temp.delete(recursive: true));
        });
        final photos = store.draft!.photos;
        final picker = SetPicker()..items = [setImage(2)];
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: atlasTheme(),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => RepaintBoundary(
              key: boundary,
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
            ),
            home: ContributionHome(
              modern: true,
              store: store,
              service: PausedService(store),
              galleryPicker: picker,
              photoSuitability: _RejectChecksum(photos.last.checksum),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(ContributionHome));
        await tester.runAsync(() async {
          for (final photo in photos) {
            await precacheImage(
              FileImage(store.file(photo.localName)),
              context,
            );
          }
        });
        await tester.tap(find.byTooltip('Kaldığın Yerden Devam Et'));
        await tester.pumpAndSettle();
        expect(find.text('Fotoğrafı değiştir'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('coffee-next-photo')));
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('coffee-replace-photo'));
        final caption = find.text('Fotoğrafı değiştir');
        expect(caption.hitTestable(), findsOneWidget);
        final bounds = tester.getRect(button);
        final label = tester.getRect(caption);
        expect(
          bounds.contains(label.topLeft) && bounds.contains(label.bottomRight),
          isTrue,
        );
        expect(find.textContaining('Bu karede'), findsOneWidget);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pumpAndSettle();
        await visual.capture(tester, boundary, 'coffee-rejected-$scale');
        await tester.tap(find.byTooltip('Diğer işlemler'));
        await tester.pumpAndSettle();
        for (final label in ['Tabak ekle', 'Kaldır', 'İşaretler']) {
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(button);
        // Allow the import's filesystem cleanup and UI refresh to finish.
        for (var i = 0; i < 100 && caption.evaluate().isNotEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(picker.singleCalls, 1);
        final replaced = store.draft!.photos;
        expect(replaced.map((p) => p.id), photos.map((p) => p.id));
        expect(replaced.first.toJson(), photos.first.toJson());
        expect(replaced.last.checksum, isNot(photos.last.checksum));
        expect(caption, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final width in [360.0, 412.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('reviewed preview actions are separated: $width, $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late Directory root;
        late MemoryStore store;
        await tester.runAsync(() async {
          root = await Directory.systemTemp.createTemp(
            'atlas-reviewed-spacing-',
          );
          store = MemoryStore(root, setDraft());
          final imported = await store.importGallery(setImage(0));
          final photo = imported.asSetPhoto().annotated(
            [],
            PhotoDecision.skipped,
          );
          store.draft = store.draft!
              .withPhoto(photo)
              .copy(cupSelectionDone: true, saucerDecided: true);
        });
        final before = store.draft!.toJson();
        await tester.pumpWidget(
          MaterialApp(
            theme: atlasTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: ContributionHome(
              modern: true,
              store: store,
              service: PausedService(store),
              photoSuitability: SupportedSuitability(),
              onGenerateFortune: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Kaldığın Yerden Devam Et'));
        await tester.pumpAndSettle();
        await revealCoffeeAction(tester, 'İşaretler');
        final review = find.byTooltip('İşaretleri Gözden Geçir');
        final generate = find.widgetWithText(FilledButton, 'Falımı Oluştur');
        await tester.ensureVisible(review);
        await tester.pumpAndSettle();
        expect(review.hitTestable(), findsOneWidget);
        expect(generate.hitTestable(), findsOneWidget);
        if (scale == 1) {
          expect(tester.getSize(generate).width, 280);
          expect(tester.getRect(generate).center.dx, closeTo(width / 2, .1));
        }
        expect(find.text('Yalnız Kaydet').hitTestable(), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                axisDirectionToAxis(w.axisDirection) == Axis.vertical,
          ),
          findsNothing,
        );
        expect(
          tester.getSize(find.byType(CroppedPhoto)).height,
          greaterThan(0),
        );
        expect(store.draft!.toJson(), before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => root.delete(recursive: true));
      });
    }
  }
  for (final width
      in capture == null ? [320.0, 360.0, 384.0, 412.0] : [360.0]) {
    for (final scale in width == 384 ? [.9] : [1.0, 2.0]) {
      for (final gallery in capture == null ? [false, true] : [true]) {
        for (final count in [1, 3]) {
          testWidgets(
            'preview stages: $count ${gallery ? "gallery" : "camera"}, $width, $scale',
            (tester) async {
              if (!device) {
                tester.view.physicalSize = Size(
                  width,
                  width == 384 ? 832 : 700,
                );
                tester.view.devicePixelRatio = 1;
                if (width == 384) {
                  tester.view.padding = const FakeViewPadding(top: 34);
                  addTearDown(tester.view.resetPadding);
                }
                addTearDown(tester.view.resetPhysicalSize);
                addTearDown(tester.view.resetDevicePixelRatio);
              }
              late Directory root;
              late MemoryStore store;
              await tester.runAsync(() async {
                root = await Directory.systemTemp.createTemp(
                  'atlas-preview-stages-',
                );
                store = MemoryStore(root, setDraft(gallery: gallery));
                var draft = store.draft!;
                for (var i = 0; i < count; i++) {
                  final imported = await store.importGallery(
                    photoBytes == null ? setImage(i) : await photoBytes(),
                  );
                  final photo = gallery
                      ? imported.asSetPhoto(photoId: 'photo-$i')
                      : ContributionPhoto(
                          role: freeCaptureRoles[i],
                          id: 'photo-$i',
                          localName: imported.localName,
                          checksum: imported.checksum,
                          originalChecksum: imported.originalChecksum,
                          width: imported.width,
                          height: imported.height,
                          byteLength: imported.byteLength,
                          capturedAt: '2026-10-12T00:00:00Z',
                        );
                  draft = draft.withPhoto(photo);
                }
                store.draft = draft;
              });
              await tester.pumpWidget(
                MaterialApp(
                  theme: atlasTheme(),
                  builder: (context, child) => RepaintBoundary(
                    key: const ValueKey('coffee-test-surface'),
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(scale),
                        boldText: width == 384,
                      ),
                      child: child!,
                    ),
                  ),
                  home: ContributionHome(
                    modern: true,
                    store: store,
                    service: PausedService(store),
                    photoSuitability: SupportedSuitability(),
                    cameraLauncher:
                        (
                          _, {
                          required config,
                          required captureTitle,
                          required captureInstruction,
                          onFinishSequence,
                        }) async => null,
                  ),
                ),
              );
              await tester.pumpAndSettle();
              await tester.tap(find.byTooltip('Kaldığın Yerden Devam Et'));
              await tester.pumpAndSettle();
              expect(
                find.byWidgetPredicate(
                  (w) =>
                      w is Scrollable &&
                      axisDirectionToAxis(w.axisDirection) == Axis.vertical,
                ),
                findsNothing,
              );
              expect(tester.takeException(), isNull);
              final next = find.widgetWithText(
                FilledButton,
                'Bu fotoğraflarla devam et',
              );
              expect(next.hitTestable(), findsOneWidget);
              expect(find.text('Tabaksız devam et'), findsNothing);
              await revealCoffeeAction(tester, 'Tabak ekle');
              expect(find.text('Tabak ekle').hitTestable(), findsOneWidget);
              final saucerButton = find.widgetWithText(
                TextButton,
                'Tabak ekle',
              );
              expect(
                tester
                    .widget<TextButton>(saucerButton)
                    .style!
                    .backgroundColor!
                    .resolve({}),
                Colors.transparent,
              );
              expect(
                tester
                    .widget<TextButton>(saucerButton)
                    .style!
                    .side!
                    .resolve({}),
                BorderSide.none,
              );
              expect(find.byType(CoffeeSaucerAddIcon), findsOneWidget);
              expect(
                tester.getSize(saucerButton).height,
                greaterThanOrEqualTo(48),
              );
              final frameKey = '$gallery-$count-$width';
              final measuredFrame = tester.getRect(
                find.byKey(const ValueKey('coffee-photo-frame')),
              );
              expect(measuredFrame.left, 16);
              expect(measuredFrame.right, width - 16);
              expect(measuredFrame.bottom, width == 384 ? 648 : 516);
              expect(measuredFrame.height, greaterThan(0));
              expect(measuredFrame.top, greaterThan(88));
              expect(
                tester.getRect(find.text('Fotoğraflarına Bak')).center.dy,
                width == 384 ? 74 : 40,
              );
              if (count < 3) {
                final target = tester.getSize(find.byTooltip('Fotoğraf ekle'));
                expect(target.width, greaterThanOrEqualTo(48));
                expect(target.height, greaterThanOrEqualTo(48));
                expect(
                  tester
                      .widget<Text>(find.text('Fotoğraf ekle'))
                      .style!
                      .fontSize,
                  13,
                );
                final add = tester.getRect(
                  find.byKey(const ValueKey('coffee-add-photo')),
                );
                expect(add.bottom, lessThanOrEqualTo(measuredFrame.top - 8));
                expect(add.left, greaterThanOrEqualTo(16));
                expect(add.right, lessThanOrEqualTo(width - 16));
              }
              if (scale <= 1) {
                frames[frameKey] = measuredFrame;
              } else {
                expect(measuredFrame, frames[frameKey]);
              }
              final before = store.draft!.toJson();
              if (scale == 1) {
                final change = tester.getRect(find.text('Değiştir'));
                final saucer = tester.getRect(find.text('Tabak ekle'));
                final remove = tester.getRect(find.text('Kaldır'));
                expect(saucer.center.dy, closeTo(change.center.dy, 1));
                expect(remove.center.dy, closeTo(change.center.dy, 1));
                expect(change.center.dx, lessThan(saucer.center.dx));
                expect(saucer.center.dx, lessThan(remove.center.dx));
              }
              if (gallery) {
                final angle = find.byKey(
                  const ValueKey('coffee-angle-control'),
                );
                expect(tester.getSize(angle).height, greaterThanOrEqualTo(48));
                final angleText = tester.getRect(find.text('Açı seç'));
                final title = tester.getRect(find.text('Fotoğraflarına Bak'));
                expect(angleText.top, greaterThanOrEqualTo(title.bottom));
                expect(angleText.bottom, lessThanOrEqualTo(measuredFrame.top));
                expect(tester.getRect(angle).left, greaterThanOrEqualTo(16));
                expect(
                  tester.widget<Text>(find.text('Açı seç')).style!.fontSize,
                  14,
                );
                if (count < 3) {
                  final add = tester.getRect(
                    find.byKey(const ValueKey('coffee-add-photo')),
                  );
                  expect(
                    tester.getRect(angle).center.dy,
                    closeTo(add.center.dy, .01),
                  );
                  expect(
                    tester.getRect(angle).right,
                    lessThanOrEqualTo(add.left - 7.9),
                  );
                }
                await tester.tap(angle);
                await tester.pumpAndSettle();
                final menu = find
                    .ancestor(
                      of: find.text('Açı seç — isteğe bağlı').last,
                      matching: find.byType(Material),
                    )
                    .first;
                expect(tester.getSize(menu).width, tester.getSize(next).width);
                expect(tester.getRect(menu).center.dx, closeTo(width / 2, .1));
                await tester.tapAt(const Offset(2, 2));
                await tester.pumpAndSettle();
                expect(store.draft!.toJson(), before);
              }
              await tester.tap(find.byTooltip('Tabak fotoğrafı ekle'));
              await tester.pumpAndSettle();
              expect(find.text('Kamera').hitTestable(), findsOneWidget);
              expect(find.text('Galeri').hitTestable(), findsOneWidget);
              await tester.tap(find.text('Vazgeç'));
              await tester.pumpAndSettle();
              expect(store.draft!.toJson(), before);
              if (capture != null) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 200)),
                );
                await tester.pumpAndSettle();
                await capture('photo-step-$count-${scale.toInt()}');
              }
              if (gallery || count == 3) {
                expect(find.byType(CheckboxListTile), findsNothing);
                final previewFrame = tester.getRect(
                  find.byKey(const ValueKey('coffee-photo-frame')),
                );
                final previewImage = tester.getRect(find.byType(CroppedPhoto));
                await tester.tap(next);
                await tester.pumpAndSettle();
                expect(store.draft!.cupSelectionDone, true);
                expect(store.draft!.saucerDecided, true);
                expect(find.text('Sen ne görüyorsun?'), findsOneWidget);
                expect(find.text('Taşı').hitTestable(), findsOneWidget);
                expect(
                  tester.widget<Text>(find.text('Taşı')).style!.fontSize,
                  12,
                );
                final mode = tester.getRect(
                  find.byKey(const ValueKey('coffee-mode-control')),
                );
                final annotationFrame = tester.getRect(
                  find.byKey(const ValueKey('coffee-photo-frame')),
                );
                expect(mode.bottom, lessThanOrEqualTo(annotationFrame.top));
                expect(mode.left, 16);
                expect(
                  mode.overlaps(tester.getRect(find.byType(BackButton))),
                  false,
                );
                expect(
                  tester.getRect(find.text('Taşı')).top,
                  greaterThanOrEqualTo(
                    tester.getRect(find.text('Sen ne görüyorsun?')).bottom,
                  ),
                );
                expect(
                  tester.getRect(find.text('Sen ne görüyorsun?')).center.dy,
                  width == 384 ? 74 : 40,
                );
                final fit = tester.getSize(find.byTooltip('Fotoğrafı sığdır'));
                expect(fit.width, greaterThanOrEqualTo(48));
                expect(fit.height, greaterThanOrEqualTo(48));
                expect(
                  (annotationFrame.topLeft - previewFrame.topLeft).distance,
                  lessThan(.01),
                );
                final imageAfter = tester.getRect(find.byType(CroppedPhoto));
                expect(annotationFrame, previewFrame);
                expect(imageAfter, previewImage);
                for (final key in ['coffee-symbol-seen', 'coffee-skip-photo']) {
                  final button = find.byKey(ValueKey(key));
                  final icon = find.descendant(
                    of: button,
                    matching: find.byType(Icon),
                  );
                  final label = find.descendant(
                    of: button,
                    matching: find.byType(Text),
                  );
                  expect(
                    tester.getRect(icon).bottom,
                    lessThan(tester.getRect(label).top),
                  );
                  final art = tester.getRect(
                    find.descendant(
                      of: button,
                      matching: find.byKey(
                        const ValueKey(
                          'atlas-art:assets/tuslar/yalniz_kaydet.png',
                        ),
                      ),
                    ),
                  );
                  final face = Rect.fromLTRB(
                    art.left + 6,
                    art.top + 6,
                    art.right - 6,
                    art.bottom - 12,
                  );
                  final content = tester
                      .getRect(icon)
                      .expandToInclude(tester.getRect(label));
                  expect(content.center.dx, closeTo(face.center.dx, .6));
                  expect(content.center.dy, closeTo(face.center.dy, .6));
                  expect(content.top - face.top, greaterThanOrEqualTo(6));
                  expect(face.bottom - content.bottom, greaterThanOrEqualTo(6));
                  expect(content.left - face.left, greaterThanOrEqualTo(3.9));
                  if (scale <= 1) {
                    final scrollArea = find.byKey(
                      const ValueKey('coffee-annotation-actions'),
                    );
                    expect(
                      tester.getRect(button).bottom,
                      lessThanOrEqualTo(
                        tester.getRect(scrollArea).bottom + .01,
                      ),
                    );
                  }
                  expect(
                    tester.getSize(button).height,
                    greaterThanOrEqualTo(48),
                  );
                }
                expect(find.text('Tabaksız devam et'), findsNothing);
                await tester.pageBack();
                await tester.pumpAndSettle();
                expect(find.text('Fotoğraflarına Bak'), findsOneWidget);
                expect(
                  find.text('Bu fotoğraflarla devam et').hitTestable(),
                  findsOneWidget,
                );
              } else {
                expect(tester.widget<FilledButton>(next).onPressed, isNull);
                expect(
                  find.text('Fotoğraf ekle').hitTestable(),
                  findsOneWidget,
                );
              }
              expect(
                find.byWidgetPredicate(
                  (w) =>
                      w is Scrollable &&
                      axisDirectionToAxis(w.axisDirection) == Axis.vertical,
                ),
                findsNothing,
              );
              expect(tester.takeException(), isNull);
              await tester.pumpWidget(const SizedBox());
              await tester.runAsync(() => root.delete(recursive: true));
            },
          );
        }
      }
    }
  }
}
