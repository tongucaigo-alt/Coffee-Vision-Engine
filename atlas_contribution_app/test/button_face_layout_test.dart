import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/atlas_button_artwork.dart';
import 'package:atlas_contribution_app/src/atlas_design.dart';
import 'package:atlas_contribution_app/src/coffee_controls.dart';
import 'package:atlas_contribution_app/src/coffee_photo_layout.dart';
import 'package:atlas_contribution_app/src/label_picker.dart';
import 'coffee_action_finder.dart';

void main() {
  setUpAll(() async {
    for (final font in {
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      'Plus Jakarta Sans': 'assets/brand/PlusJakartaSans.ttf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });
  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    for (final width in [320.0, 412.0]) {
      testWidgets(
        'photo actions fit their faces and remain reachable $width / $scale',
        (t) async {
          t.view.physicalSize = Size(width, 568);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final called = <String>[];
          final key = GlobalKey();
          final actions = [
            ('Değiştir', Icons.refresh),
            ('Tabak ekle', Icons.add_circle_outline),
            ('Kaldır', Icons.remove_circle_outline),
            ('İşaretler', Icons.draw_outlined),
          ];
          await t.pumpWidget(
            MaterialApp(
              theme: atlasTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: AtlasAlignedButtons(
                child: Scaffold(
                  body: RepaintBoundary(
                    key: key,
                    child: Center(
                      child: SizedBox(
                        width: width - 32,
                        height: 64,
                        child: CoffeeActionStrip([
                          for (final a in actions)
                            CoffeeAction(
                              a.$1,
                              () => called.add(a.$1),
                              icon: a.$2,
                            ),
                        ], iconsAbove: true),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          for (final a in actions) {
            final caption = await revealCoffeeAction(t, a.$1);
            final button = find.ancestor(
              of: caption,
              matching: find.byType(TextButton),
            );
            final rect = t.getRect(button);
            final face = Rect.fromLTRB(
              rect.left + 6,
              rect.top + 6,
              rect.right - 6,
              rect.bottom - 12,
            );
            final group = t
                .getRect(caption)
                .expandToInclude(
                  t.getRect(
                    find.descendant(of: button, matching: find.byIcon(a.$2)),
                  ),
                );
            expect(group.left, greaterThanOrEqualTo(face.left + 3));
            expect(group.right, lessThanOrEqualTo(face.right - 3));
            expect(group.top, greaterThanOrEqualTo(face.top + 3));
            expect(group.bottom, lessThanOrEqualTo(face.bottom - 3));
            expect(group.center.dx, closeTo(face.center.dx, .1));
            expect(group.center.dy, closeTo(face.center.dy, .1));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(width));
            await t.tap(caption);
            await t.pumpAndSettle();
          }
          expect(called, actions.map((a) => a.$1).toList());
          expect(
            find.descendant(
              of: find.byType(CoffeeActionStrip),
              matching: find.byType(Scrollable),
            ),
            findsNothing,
          );
          expect(t.takeException(), isNull);
          final out = Platform.environment['ATLAS_BUTTON_CAPTURE_DIR'];
          if (out != null) {
            await t.runAsync(() async {
              final image =
                  await (key.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$out/action-faces-${width.toInt()}-${scale}x.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        },
      );
    }
  }
  testWidgets(
    'symbol picker keeps exit controls visible at large text and with keyboard',
    (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: atlasTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => pickContributionLabel(context),
                child: const Text('Seç'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Seç'));
      await t.pumpAndSettle();
      for (final inset in [0.0, 200.0]) {
        if (inset > 0) {
          await t.showKeyboard(
            find.byKey(const ValueKey('coffee-label-search')),
          );
        }
        t.view.viewInsets = FakeViewPadding(bottom: inset);
        await t.pumpAndSettle();
        expect(find.text('Vazgeç').hitTestable(), findsOneWidget);
        final exit = t.getRect(find.text('Vazgeç'));
        expect(exit.bottom, lessThanOrEqualTo(568 - inset));
        expect(t.takeException(), isNull);
      }
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(find.byType(LabelPicker), findsNothing);
    },
  );
}
