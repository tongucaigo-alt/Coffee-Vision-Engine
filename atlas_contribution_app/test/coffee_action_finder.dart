import 'package:atlas_contribution_app/src/coffee_photo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Follow the visible page/menu controls, just as a user reaches each action.
Future<Finder> revealCoffeeAction(WidgetTester tester, String label) async {
  final strip = find.byWidgetPredicate(
    (widget) =>
        widget is CoffeeActionStrip &&
        widget.actions.any(
          (action) => action.label == label || action.tooltip == label,
        ),
  );
  expect(strip, findsOneWidget);
  final action = tester
      .widget<CoffeeActionStrip>(strip)
      .actions
      .firstWhere((action) => action.label == label || action.tooltip == label);
  if (find.byType(BottomSheet).evaluate().isNotEmpty) {
    final visible = find.text(action.label).hitTestable();
    if (visible.evaluate().isNotEmpty) return visible.last;
  }
  var forward = true;
  for (var attempt = 0; attempt < 16; attempt++) {
    final visible = find
        .descendant(of: strip, matching: find.text(action.label))
        .hitTestable();
    if (visible.evaluate().isNotEmpty) return visible;
    final menu = find.descendant(
      of: strip,
      matching: find.byKey(const ValueKey('coffee-actions-menu')),
    );
    if (menu.evaluate().isNotEmpty) {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      return find.text(action.label).hitTestable().last;
    }
    var arrow = find.descendant(
      of: strip,
      matching: find.byKey(
        ValueKey(forward ? 'coffee-actions-next' : 'coffee-actions-previous'),
      ),
    );
    if (arrow.evaluate().isEmpty) break;
    if (tester.widget<IconButton>(arrow).onPressed == null) {
      forward = !forward;
      arrow = find.descendant(
        of: strip,
        matching: find.byKey(
          ValueKey(forward ? 'coffee-actions-next' : 'coffee-actions-previous'),
        ),
      );
    }
    await tester.tap(arrow);
    await tester.pumpAndSettle();
  }
  throw TestFailure('Action is not reachable: $label');
}
