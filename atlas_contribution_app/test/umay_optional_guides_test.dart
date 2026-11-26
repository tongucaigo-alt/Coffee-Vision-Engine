import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/contribution_home.dart';
import 'package:atlas_contribution_app/src/offline_contribution.dart';
import 'package:atlas_contribution_app/src/umay_guide_catalog.dart';
import 'package:atlas_contribution_app/src/umay_home_tour.dart';
import 'package:atlas_contribution_app/src/dream_stone_wallet.dart';
import 'package:atlas_contribution_app/src/umay_guide_scope.dart';
import 'package:atlas_contribution_app/src/umay_guide_illustration.dart';
import 'package:atlas_contribution_app/src/umay_validation_notice.dart';
import 'package:atlas_contribution_app/src/dream_stone_pages.dart';
import 'umay_app_guides_test.dart' show app, ready;
import '../tool/umay_guide_preview.dart' show GuidePreviewStore;

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final directory = Platform.environment['UMAY_OPTIONAL_CAPTURE_DIR'];
  if (directory == null) return;
  await tester.pump();
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$name.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

class _GuideWallet extends ChangeNotifier implements DreamStoneWallet {
  int requests = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    requests++;
    throw StateError(
      'Unexpected wallet access in a guide: ${invocation.memberName}',
    );
  }

  @override
  int get balance => 3;
  @override
  bool get moonOpen => true;
  @override
  Future<void> refresh([String action = 'view', String? feature]) async {
    requests++;
    throw StateError('A guide must never call the wallet.');
  }

  @override
  Future<void> buy(int stones) async {
    requests++;
    throw StateError('A guide must never purchase.');
  }
}

void main() {
  setUpAll(() async {
    for (final entry in {
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      'packages/lucide_icons_flutter/Lucide':
          'packages/lucide_icons_flutter/assets/lucide.ttf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
      'Literata': 'assets/brand/Literata.ttf',
      'EB Garamond': 'assets/brand/EBGaramond.ttf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
  test(
    'new installation welcomes once; all section guides are explicit',
    () async {
      final dir = await Directory.systemTemp.createTemp('umay-new-');
      addTearDown(() => dir.delete(recursive: true));
      final controller = UmayGuideController(
        Directory('${dir.path}/umay-guides'),
      );
      await controller.load();
      expect(controller.shouldShow('home'), isTrue);
      for (final guide in umayAppGuides.where((g) => g.id != 'home')) {
        expect(controller.shouldShow(guide.id), isFalse, reason: guide.id);
      }
      await controller.presented('home');
      final reopened = UmayGuideController(controller.directory);
      await reopened.load();
      expect(reopened.shouldShow('home'), isFalse);
      await reopened.setAutomatic(false);
      reopened.requestReplay('stone-shop');
      expect(reopened.shouldShow('stone-shop'), isTrue);
      await reopened.presented('stone-shop');
      await reopened.restartAll();
      expect(reopened.shouldShow('home'), isTrue);
      expect(reopened.shown, containsAll(['home', 'stone-shop']));
      final again = UmayGuideController(controller.directory);
      await again.load();
      expect(again.shouldShow('home'), isFalse);
      controller.dispose();
      reopened.dispose();
      again.dispose();
    },
  );

  test(
    'old guide preferences do not impose new onboarding on update',
    () async {
      final dir = await Directory.systemTemp.createTemp('umay-migration-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/umay-guides/preferences.json');
      await file.parent.create();
      await file.writeAsString(
        jsonEncode({
          'version': 1,
          'automatic': true,
          'shown': ['photos'],
        }),
      );
      final controller = UmayGuideController(file.parent);
      await controller.load();
      expect(controller.shown, containsAll(['photos', 'home']));
      expect(controller.shouldShow('home'), isFalse);
      expect(controller.shouldShow('moon-home'), isFalse);
      controller.dispose();
    },
  );

  test(
    'legacy completion and damaged Umay preferences suppress update onboarding',
    () async {
      final temp = await Directory.systemTemp.createTemp('umay-legacy-');
      addTearDown(() => temp.delete(recursive: true));
      final legacy = File('${temp.path}/coffee-guide/state.json');
      await legacy.parent.create();
      await legacy.writeAsString('{"completed":true}');
      final old = UmayGuideController(Directory('${temp.path}/umay-guides'));
      await old.load();
      expect(old.shouldShow('home'), isFalse);
      final damaged = File('${temp.path}/damaged/preferences.json');
      await damaged.parent.create();
      await damaged.writeAsString('broken');
      final corrupt = UmayGuideController(damaged.parent);
      await corrupt.load();
      expect(corrupt.loaded, isTrue);
      expect(corrupt.shouldShow('home'), isFalse);
      old.dispose();
      corrupt.dispose();
    },
  );

  testWidgets(
    'short welcome points to all six real targets without moving or invoking controls',
    (tester) async {
      final controller = UmayGuideController();
      final store = GuidePreviewStore();
      final wallet = _GuideWallet();
      final boundary = GlobalKey();
      await tester.pumpWidget(
        DreamStoneScope(
          wallet: wallet,
          child: app(
            ContributionHome(
              modern: true,
              store: store,
              service: OfflineContributionService(store),
              tarotPage: const SizedBox(),
              moonPage: const SizedBox(),
              onOpenGuide: () async {},
            ),
            controller,
            capture: boundary,
          ),
        ),
      );
      await ready(tester);
      final before = <String, Rect>{};
      for (var i = 0; i < umayTourSteps.length; i++) {
        final target = find.byKey(ValueKey(umayTourSteps[i].target));
        before[umayTourSteps[i].target] = tester.getRect(target);
        expect(
          find.byKey(const ValueKey('umay-tour-target')),
          findsOneWidget,
          reason: 'welcome target $i: ${umayTourSteps[i].target}',
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('umay-tour-target'))),
          tester.getRect(target),
        );
        if ([0, 3, 5].contains(i)) {
          await capture(tester, boundary, 'welcome-${i + 1}');
        }
        await tester.tap(find.byKey(const ValueKey('umay-tour-next')));
        await ready(tester);
      }
      expect(find.byKey(const ValueKey('umay-tour-avatar')), findsNothing);
      for (final entry in before.entries) {
        expect(tester.getRect(find.byKey(ValueKey(entry.key))), entry.value);
      }
      expect(wallet.requests, 0);
      expect(store.writes, 0);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      wallet.dispose();
    },
  );

  test('single photo/full cup set/no pending Tarot omit irrelevant steps', () {
    expect(
      umayPhotoStepsFor(photoCount: 1, cupCount: 1).map((s) => s.target),
      isNot(contains('coffee-next-photo')),
    );
    final full = umayPhotoStepsFor(
      photoCount: 3,
      cupCount: 3,
    ).map((s) => s.target);
    expect(full, contains('coffee-next-photo'));
    expect(full, isNot(contains('coffee-add-photo')));
    expect(
      umayTarotStepsFor(canResume: false).map((s) => s.target),
      isNot(contains('tarot-resume')),
    );
    expect(
      umayTarotStepsFor(canResume: true).map((s) => s.target),
      contains('tarot-resume'),
    );
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'every optional catalog lesson is accessible and inert at $scale text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(
          scale == 1 ? 384 : 320,
          scale == 1 ? 832 : 640,
        );
        addTearDown(tester.view.reset);
        final controller = UmayGuideController()..automatic = false;
        final boundary = GlobalKey();
        for (final guide in umayAppGuides.where(
          (g) => !['home', 'annotation', 'camera'].contains(g.id),
        )) {
          var finished = false;
          await tester.pumpWidget(
            app(
              UmayGuideIllustration(
                key: ValueKey(guide.id),
                title: guide.title,
                steps: guide.steps,
                onFinish: (_) => finished = true,
              ),
              controller,
              capture: boundary,
              scale: scale,
            ),
          );
          await ready(tester);
          for (var i = 0; i < guide.steps.length; i++) {
            expect(
              find.text('${i + 1}/${guide.steps.length}'),
              findsOneWidget,
              reason: '${guide.id} $i',
            );
            expect(umayIllustrationLabels[guide.steps[i].target], isNotNull);
            final next = find.byKey(const ValueKey('umay-tour-next'));
            expect(next.hitTestable(), findsOneWidget);
            expect(tester.getSize(next).height, greaterThanOrEqualTo(48));
            expect(
              tester
                  .getSize(find.byKey(const ValueKey('umay-tour-skip')))
                  .width,
              greaterThanOrEqualTo(48),
            );
            expect(tester.takeException(), isNull, reason: '${guide.id} $i');
            if (i == 0 &&
                [
                  'stone-shop',
                  'moon-home',
                  'moon-dream-reading',
                ].contains(guide.id)) {
              await capture(tester, boundary, '${guide.id}-${scale}x');
            }
            await tester.tap(next);
            await ready(tester);
          }
          expect(finished, isTrue, reason: guide.id);
        }
        expect(controller.shown, isEmpty);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
  }

  testWidgets(
    'Ana ekran selection returns directly from Görünüm and never repeats on normal entry',
    (tester) async {
      final controller = UmayGuideController()..shown.add('home');
      final store = GuidePreviewStore();
      await tester.pumpWidget(
        app(
          ContributionHome(
            modern: true,
            store: store,
            service: OfflineContributionService(store),
            tarotPage: const SizedBox(),
            moonPage: const SizedBox(),
            onOpenGuide: () async {},
          ),
          controller,
        ),
      );
      await ready(tester);
      await tester.tap(find.byKey(const ValueKey('atlas-nav-settings')));
      await ready(tester);
      expect(find.byKey(const ValueKey('umay-tour-avatar')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('settings-guide')));
      await ready(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Kullanım Rehberi'));
      await ready(tester);
      final home = find.byKey(const ValueKey('guide-replay-home'));
      await tester.ensureVisible(home);
      await tester.tap(home);
      await ready(tester);
      expect(
        find.byKey(const ValueKey('coffee-start-camera')).hitTestable(),
        findsNothing,
      ); // tour owns taps
      expect(find.text('1/6'), findsOneWidget);
      expect(find.text('Umay ile Atlas’ı tanı'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('umay-tour-skip')));
      await ready(tester);
      expect(
        find.byKey(const ValueKey('coffee-start-camera')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('atlas-nav-settings')));
      await ready(tester);
      await tester.tap(find.byKey(const ValueKey('atlas-nav-coffee')));
      await ready(tester);
      expect(find.byKey(const ValueKey('umay-tour-avatar')), findsNothing);
      expect(store.writes, 0);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'operational Umay stays visible with education off and preserves controls underneath',
    (tester) async {
      final controller = UmayGuideController()..automatic = false;
      final active = ValueNotifier(false);
      var actions = 0;
      final boundary = GlobalKey();
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: active,
              builder: (context, value, _) {
                const status = Text('Fincan ve telveyi doğrulayamadık.');
                return Column(
                  children: [
                    if (value)
                      const UmayValidationNotice(
                        identity: 'sample-failed',
                        message: 'Fincan ve telveyi doğrulayamadık.',
                        child: status,
                      )
                    else
                      status,
                    TextButton(
                      key: const ValueKey('real-action'),
                      onPressed: () => actions++,
                      child: const Text('Fotoğrafı değiştir'),
                    ),
                  ],
                );
              },
            ),
          ),
          controller,
          capture: boundary,
        ),
      );
      await ready(tester);
      final before = tester.getRect(find.byKey(const ValueKey('real-action')));
      active.value = true;
      await ready(tester);
      expect(
        find.byKey(const ValueKey('umay-validation-avatar')),
        findsOneWidget,
      );
      expect(
        find.text('Fincan ve telveyi doğrulayamadık.').hitTestable(),
        findsOneWidget,
      );
      expect(tester.getRect(find.byKey(const ValueKey('real-action'))), before);
      await capture(tester, boundary, 'validation-education-off');
      await tester.tap(find.text('Tamam'));
      await ready(tester);
      expect(
        find.byKey(const ValueKey('umay-validation-avatar')),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(AlertDialog), findsNothing);
      expect(actions, 0);
      await tester.tap(find.byKey(const ValueKey('real-action')));
      expect(actions, 1);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      active.dispose();
    },
  );

  testWidgets('existing confirmation keeps centered Umay with education off', (
    tester,
  ) async {
    final controller = UmayGuideController()..automatic = false;
    var accepted = 0;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                if (await showUmayPrompt(
                  context,
                  message: 'Mevcut işlem onayı',
                  accept: 'Devam et',
                  dismiss: 'Vazgeç',
                )) {
                  accepted++;
                }
              },
              child: const Text('Aç'),
            ),
          ),
        ),
        controller,
      ),
    );
    await ready(tester);
    final before = tester.getRect(find.text('Aç'));
    await tester.tap(find.text('Aç'));
    await ready(tester);
    final portrait = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Image),
    );
    expect(portrait, findsOneWidget);
    expect(
      tester.getCenter(portrait).dx,
      closeTo(tester.getCenter(find.byType(Dialog)).dx, 1),
    );
    expect(tester.getRect(find.text('Aç')), before);
    await tester.tap(find.text('Vazgeç'));
    await ready(tester);
    expect(accepted, 0);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
