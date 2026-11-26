import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_contribution_app/src/fortune_preparation.dart';
import 'package:atlas_contribution_app/src/fortune_progress.dart';
import 'package:atlas_contribution_app/src/dream_stone_pages.dart';
import 'package:atlas_contribution_app/src/dream_stone_wallet.dart';
import 'package:atlas_contribution_app/src/models.dart';
import 'fixtures.dart';

class _UsedCoffeeWallet extends DreamStoneWallet {
  _UsedCoffeeWallet(this.balance);
  @override
  final int balance;
  @override
  int get available => balance;
  @override
  bool get gifted => true;
  @override
  bool used(StoneReading kind) => true;
  @override
  Future<void> refresh([String action = 'view', String? feature]) async {}
}

void main() {
  for (final balance in [0, 1]) {
    testWidgets('active coffee scan yields to wallet with $balance stones', (
      tester,
    ) async {
      final progress = ValueNotifier(
        const FortuneProgress(FortunePhase.analyzing),
      );
      final flow = FortunePreparationController(progress);
      final wallet = _UsedCoffeeWallet(balance);
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) =>
              FortunePreparationHost(controller: flow, child: child!),
          home: Builder(
            builder: (context) {
              page = context;
              return const Scaffold(body: Text('coffee'));
            },
          ),
        ),
      );
      flow.begin(
        photos: [],
        imageFor: (_) => MemoryImage(testImage()),
        onCancel: () {},
      );
      await tester.pump();
      final result = checkReadingAccess(
        page,
        wallet,
        StoneReading.coffee,
        confirm: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final button = find.text(
        balance == 0 ? 'Taş paketlerini gör' : '1 taşla yorumla',
      );
      expect(button.hitTestable(), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (balance == 0) {
        expect(find.text('Rüya Taşı').hitTestable(), findsWidgets);
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(await result, balance == 0 ? null : ReadingAccess.stone);
      expect(flow.active, isTrue);
      flow.finish();
      await tester.pumpWidget(const SizedBox());
      flow.dispose();
      progress.dispose();
      wallet.dispose();
    });
  }
  testWidgets(
    'save to AI navigation keeps one scan state and cancellation owner',
    (tester) async {
      final progress = ValueNotifier(
        const FortuneProgress(FortunePhase.saving),
      );
      final flow = FortunePreparationController(progress);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          builder: (_, child) =>
              FortunePreparationHost(controller: flow, child: child!),
          home: const Scaffold(body: Text('draft')),
        ),
      );
      var saveCancelled = 0, aiCancelled = 0;
      void begin(VoidCallback cancel) => flow.begin(
        photos: [testPhoto(CaptureRole.free)],
        imageFor: (_) => MemoryImage(testImage()),
        onCancel: cancel,
      );
      begin(() => saveCancelled++);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final state = tester.state(find.byType(FortuneScan));
      final firstProvider = flow.imageFor!(flow.photos.first);
      expect(
        find.byKey(const ValueKey('fortune-decorative-symbols')),
        findsNothing,
      );
      progress.value = const FortuneProgress(FortunePhase.analyzing);
      await tester.pump();
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('result')),
        ),
      );
      begin(() => aiCancelled++);
      expect(flow.imageFor!(flow.photos.first), same(firstProvider));
      progress.value = const FortuneProgress(FortunePhase.generating);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.state(find.byType(FortuneScan)), same(state));
      expect(find.byType(FortuneScan), findsOneWidget);
      flow.cancel();
      flow.cancel();
      await tester.pump();
      expect(saveCancelled, 0);
      expect(aiCancelled, 1);
      expect(
        tester.widget<FortuneScan>(find.byType(FortuneScan)).progress.phase,
        FortunePhase.cancelled,
      );
      await tester.scrollUntilVisible(
        find.text('İşlem durduruldu; kaydın korunuyor'),
        250,
      );
      expect(
        find.text('İşlem durduruldu; kaydın korunuyor').hitTestable(),
        findsOneWidget,
      );
      flow.finish();
      await tester.pumpAndSettle();
      expect(find.byType(FortuneScan), findsNothing);
      expect(find.text('result'), findsOneWidget);
      expect(flow.cancelled, isFalse);
      await tester.pumpWidget(const SizedBox());
      flow.dispose();
      progress.dispose();
    },
  );
}
