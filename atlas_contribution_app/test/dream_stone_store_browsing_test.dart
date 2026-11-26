import 'dart:async';

import 'package:atlas_contribution_app/src/dream_stone_pages.dart';
import 'package:atlas_contribution_app/src/dream_stone_wallet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _StoreWallet extends DreamStoneWallet {
  final ready = Completer<bool>();
  int prepareCalls = 0;
  int purchaseCalls = 0;

  @override
  Future<bool> prepareStore() {
    prepareCalls++;
    return ready.future;
  }

  @override
  Future<void> buy(int stones) async {
    purchaseCalls++;
  }
}

void main() {
  testWidgets('guest can browse packs before Google or billing is ready', (
    tester,
  ) async {
    final wallet = _StoreWallet();
    addTearDown(wallet.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => openStoneStore(context, wallet),
              child: const Text('Mağaza'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mağaza'));
    await tester.pumpAndSettle();
    expect(wallet.prepareCalls, 0);
    final packPositions = [
      for (final count in [5, 1, 3])
        tester.getTopLeft(find.text('$count Rüya Taşı')).dy,
    ];
    expect(packPositions[0], lessThan(packPositions[1]));
    expect(packPositions[1], lessThan(packPositions[2]));
    await tester.tap(find.text('5 taş al · 39,99 TL*'));
    await tester.pump();
    expect(wallet.prepareCalls, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    wallet.ready.completeError(
      const FormatException('Play henüz hazır değil.'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Play henüz hazır değil.'), findsOneWidget);
    expect(find.text('5 Rüya Taşı'), findsOneWidget);
    expect(wallet.purchaseCalls, 0);
  });
}
