import 'dart:async';

import 'package:flutter/material.dart';

import 'atlas_button_artwork.dart';
import 'atlas_palette.dart';
import 'dream_stone_wallet.dart';
import 'fortune_preparation.dart';

class DreamStoneScope extends InheritedNotifier<DreamStoneWallet> {
  const DreamStoneScope({
    required DreamStoneWallet? wallet,
    required super.child,
    super.key,
  }) : super(notifier: wallet);

  static DreamStoneWallet? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DreamStoneScope>()?.notifier;

  static DreamStoneWallet? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DreamStoneScope>()?.notifier;

  static bool enabled(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DreamStoneScope>() != null;
}

class DreamStoneBalance extends StatelessWidget {
  const DreamStoneBalance({super.key});

  @override
  Widget build(BuildContext context) {
    final wallet = DreamStoneScope.watch(context);
    return AtlasOriginalButtons(
      child: Tooltip(
        message: wallet == null
            ? 'Rüya Taşı bakiyesi açılamadı'
            : 'Rüya Taşı mağazası, bakiyen ${wallet.balance}',
        child: OutlinedButton(
          key: const ValueKey('dream-stone-shop'),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: atlasCopper),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            minimumSize: const Size(48, 48),
          ),
          onPressed: () => wallet == null
              ? showWalletUnavailable(context)
              : openStoneStore(context, wallet),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const DreamCrystal(size: 23),
              const SizedBox(width: 3),
              Text(wallet == null ? '—' : '${wallet.balance}'),
            ],
          ),
        ),
      ),
    );
  }
}

class DreamCrystal extends StatelessWidget {
  const DreamCrystal({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/dream-stone.png',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class UmayAlertPortrait extends StatelessWidget {
  const UmayAlertPortrait({this.height = 88, super.key});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/umay/umay-speaking-right.png',
    height: height,
    cacheHeight: (height * 3).round(),
    alignment: Alignment.center,
    excludeFromSemantics: true,
  );
}

Future<bool> openStoneStore(
  BuildContext context,
  DreamStoneWallet wallet, {
  bool returnAfterPurchase = false,
}) async {
  return await FortunePreparationHost.presentInput<bool?>(
        context,
        () => Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => AtlasOriginalButtons(
              child: _DreamStoneStore(
                wallet: wallet,
                returnAfterPurchase: returnAfterPurchase,
              ),
            ),
          ),
        ),
      ) ??
      false;
}

class _DreamStoneStore extends StatefulWidget {
  const _DreamStoneStore({
    required this.wallet,
    required this.returnAfterPurchase,
  });

  final DreamStoneWallet wallet;
  final bool returnAfterPurchase;

  @override
  State<_DreamStoneStore> createState() => _DreamStoneStoreState();
}

class _DreamStoneStoreState extends State<_DreamStoneStore> {
  bool _buying = false;
  int? _balanceBeforePurchase;

  @override
  void initState() {
    super.initState();
    widget.wallet.addListener(_afterDelivery);
    if (widget.wallet.google) {
      unawaited(widget.wallet.recoverPurchases().catchError((Object _) {}));
    }
  }

  void _afterDelivery() {
    final before = _balanceBeforePurchase;
    if (widget.returnAfterPurchase &&
        before != null &&
        widget.wallet.balance > before &&
        ModalRoute.of(context)?.isCurrent == true) {
      _balanceBeforePurchase = null;
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    widget.wallet.removeListener(_afterDelivery);
    super.dispose();
  }

  Future<void> _buy(int stones) async {
    if (_buying) return;
    setState(() => _buying = true);
    try {
      _balanceBeforePurchase = null;
      if (!await widget.wallet.prepareStore() || !mounted) return;
      if (widget.wallet.products[stones] == null) {
        throw const FormatException(
          'Bu paket şu anda Google Play’de bulunamıyor.',
        );
      }
      _balanceBeforePurchase = widget.wallet.balance;
      await widget.wallet.buy(stones);
    } catch (error) {
      _balanceBeforePurchase = null;
      if (mounted) {
        showUmayNotice(
          context,
          error is FormatException
              ? error.message
              : 'Google Play test alımı başlatılamadı. Yeniden deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rüya Taşı')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.wallet,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                const DreamCrystal(size: 40),
                Text(
                  'Bakiyen ${widget.wallet.balance}',
                  style: const TextStyle(
                    fontFamily: 'Literata',
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              widget.wallet.products.length == 3
                  ? 'Google Play lisans testi · Test ödeme yöntemini seç.'
                  : '* Önizleme fiyatı. Güncel fiyat Google Play onayında gösterilir.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (_buying)
              const LinearProgressIndicator(
                semanticsLabel: 'Google Play test alımı hazırlanıyor',
              ),
            if (widget.wallet.status != null) Text(widget.wallet.status!),
            for (final (number, previewPrice) in const [
              (5, '39,99 TL'),
              (1, '9,99 TL'),
              (3, '24,99 TL'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _StonePack(
                  stones: number,
                  price:
                      widget.wallet.products[number]?.price ?? '$previewPrice*',
                  description: number != 5
                      ? null
                      : widget.wallet.moonOpen
                      ? 'Kahve falı veya Tarot için kullanabilirsin.'
                      : 'Bu taşlarla Ay Işığı’nı kalıcı olarak açabilirsin.',
                  onPressed: _buying ? null : () => _buy(number),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _StonePack extends StatelessWidget {
  const _StonePack({
    required this.stones,
    required this.price,
    required this.description,
    required this.onPressed,
  });
  final int stones;
  final String price;
  final String? description;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final featured = stones == 5;
    final label = '$stones taş al · $price';
    final title = Text(
      '$stones Rüya Taşı',
      style: TextStyle(
        fontFamily: 'Literata',
        fontSize: featured ? 23 : 17,
        fontWeight: FontWeight.w700,
      ),
    );
    final button = featured
        ? FilledButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton(onPressed: onPressed, child: Text(label));
    final summary = Row(
      children: [
        if (stones == 1)
          const DreamCrystal(size: 42)
        else
          SizedBox(
            width: featured ? 84 : 50,
            height: featured ? 72 : 45,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                DreamCrystal(size: featured ? 63 : 38),
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Transform.rotate(
                    angle: -.5,
                    child: DreamCrystal(size: featured ? 39 : 25),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Transform.rotate(
                    angle: .5,
                    child: DreamCrystal(size: featured ? 39 : 25),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              if (description != null) ...[
                const SizedBox(height: 5),
                Text(description!),
              ],
            ],
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: featured ? atlasCard : Colors.transparent,
        borderRadius: BorderRadius.circular(featured ? 22 : 16),
        border: Border.all(color: featured ? atlasCopperInk : atlasCopper),
      ),
      child: Padding(
        padding: EdgeInsets.all(featured ? 16 : 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (featured ||
                constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [summary, const SizedBox(height: 12), button],
              );
            }
            return Row(
              children: [
                Expanded(child: summary),
                const SizedBox(width: 6),
                Flexible(child: button),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<bool> showUmayPrompt(
  BuildContext context, {
  required String message,
  required String dismiss,
  String? accept,
  int? balance,
  int? remaining,
  ({String label, VoidCallback open})? extraAction,
}) async =>
    await FortunePreparationHost.presentInput<bool?>(
      context,
      () => showDialog<bool>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: .20),
        builder: (dialogContext) => AtlasOriginalButtons(
          child: Dialog(
            backgroundColor: atlasCard,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 32,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(color: atlasCopperInk),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const UmayAlertPortrait(height: 76),
                        const Text(
                          'Umay',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Literata',
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(message, textAlign: TextAlign.center),
                        if (balance != null && remaining != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 10,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: atlasCopper),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                const DreamCrystal(size: 25),
                                Text('Bakiyen: $balance'),
                                const Icon(Icons.arrow_forward, size: 18),
                                Text('Kalan: $remaining'),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: Text(dismiss),
                            ),
                            if (accept != null)
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: Text(
                                  accept,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                          ],
                        ),
                        if (extraAction != null)
                          TextButton(
                            onPressed: () {
                              Navigator.pop(dialogContext, false);
                              extraAction.open();
                            },
                            child: Text(
                              extraAction.label,
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(dialogContext, false),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ) ??
    false;

void showUmayNotice(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      showCloseIcon: true,
      content: Row(
        children: [
          const UmayAlertPortrait(height: 36),
          const SizedBox(width: 8),
          Expanded(child: Text('Umay · $message')),
        ],
      ),
    ),
  );
}

Future<bool> showWalletUnavailable(BuildContext context) => showUmayPrompt(
  context,
  message:
      'Rüya Taşı bakiyen açılamadı. Kayıtlı yorumlarını okuyabilirsin. Yeni yorum için Atlas’ı yeniden açıp dene.',
  dismiss: 'Tamam',
);

Future<ReadingAccess?> checkReadingAccess(
  BuildContext context,
  DreamStoneWallet? wallet,
  StoneReading kind, {
  required bool confirm,
}) async {
  if (wallet == null) {
    await showWalletUnavailable(context);
    return null;
  }
  final coffee = kind == StoneReading.coffee;
  await wallet.refresh();
  if (!context.mounted) return null;
  if (wallet.used(kind) && !wallet.gifted) {
    if (!await offerStones(context, wallet, kind.name)) return null;
    if (!context.mounted) return null;
  }
  var access = wallet.access(kind);
  if (access == null) {
    final shop = await showUmayPrompt(
      context,
      message: coffee
          ? 'İlk kahve falını kullandın. Yeni bir kahve yorumu için 1 Rüya Taşı gerekiyor.'
          : 'İlk üç kart Tarot hakkını kullandın. Yeni bir yorum için 1 Rüya Taşı gerekiyor.',
      dismiss: 'Şimdi değil',
      accept: 'Taş paketlerini gör',
    );
    if (!shop || !context.mounted) return null;
    if (!await openStoneStore(context, wallet, returnAfterPurchase: true) ||
        !context.mounted) {
      return null;
    }
    access = wallet.access(kind);
  }
  if (confirm && access == ReadingAccess.stone) {
    final approved = await showUmayPrompt(
      context,
      message: 'Yorumun hazır olduğunda 1 Rüya Taşı kullanılacak.',
      balance: wallet.balance,
      remaining: wallet.balance - 1,
      dismiss: 'Vazgeç',
      accept: '1 taşla yorumla',
    );
    if (!approved) return null;
  }
  return access;
}

Future<bool> offerStones(
  BuildContext context,
  DreamStoneWallet wallet,
  String feature,
) async {
  final yes = await showUmayPrompt(
    context,
    message:
        'İlk taşlı işlemin için sana 5 Rüya Taşı hediye ediyorum. Hepsini dilediğin gibi kullanabilirsin.',
    dismiss: 'Şimdi değil',
    accept: '5 hediyeyi al',
  );
  if (!yes) return false;
  await wallet.refresh('gift', feature);
  return true;
}
