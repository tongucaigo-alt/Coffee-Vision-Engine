import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'ai/coffee_cloud.dart';
import 'atlas_account.dart';

enum StoneReading { coffee, tarot }

enum ReadingAccess { free, stone }

class DreamStoneWallet extends ChangeNotifier {
  static final instance = DreamStoneWallet();
  Map<String, dynamic> _state = {};
  int get balance => _state['balance'] ?? 0;
  int get available => _state['available'] ?? 0;
  bool get moonOpen => _state['moon'] == true;
  bool get gifted => _state['gifted'] == true;
  bool get google => _state['google'] == true;
  bool used(StoneReading k) => _state[k.name] == true;
  String? status;
  final products = <int, ProductDetails>{};
  final _billing = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _events;
  Future<void>? _recovery;
  String? _account;
  Future<void> refresh([String action = 'view', String? feature]) async {
    final db = await CoffeeCloud.client();
    final state = await db.rpc(
      'atlas_wallet',
      params: {'action': action, 'feature': feature},
    );
    _state = Map<String, dynamic>.from(state);
    notifyListeners();
  }

  Future<bool> openMoon() async {
    await refresh('unlock', 'moon');
    return moonOpen;
  }

  ReadingAccess? access(StoneReading kind) => !used(kind)
      ? ReadingAccess.free
      : available > 0
      ? ReadingAccess.stone
      : null;
  Future<void> start() async {
    _events ??= _billing.purchaseStream.listen(
      (batch) async {
        for (final purchase in batch) {
          await _deliver(purchase);
        }
      },
      onError: (Object e) {
        status = 'Play test bağlantısı kesildi.';
        notifyListeners();
      },
    );
    await refresh();
    if (google) await recoverPurchases();
  }

  Future<void> recoverPurchases() =>
      _recovery ??= _recoverPurchases().whenComplete(() => _recovery = null);

  Future<void> _recoverPurchases() async {
    if (!await _billing.isAvailable()) return;
    final android = _billing
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final history = await android.queryPastPurchases();
    for (final purchase in history.pastPurchases) {
      await _deliver(purchase);
    }
  }

  Future<void> _deliver(PurchaseDetails p) async {
    if (p.status == PurchaseStatus.canceled ||
        p.status == PurchaseStatus.error) {
      status = 'Alım tamamlanmadı.';
      notifyListeners();
      return;
    }
    if (p.status != PurchaseStatus.purchased &&
        p.status != PurchaseStatus.restored) {
      return;
    }
    if (!RegExp(r'^atlas_stone_[135]$').hasMatch(p.productID)) return;
    try {
      final db = await CoffeeCloud.client();
      if (!AtlasAccount.linked(db.auth.currentUser)) return;
      await db.functions.invoke(
        'atlas-account',
        body: {
          'action': 'play_verify',
          'sku': p.productID,
          'purchaseToken': p.verificationData.serverVerificationData,
        },
      );
      // The server consumes only after the durable, idempotent wallet credit.
      await refresh();
      status = 'Alım doğrulandı. Taşların cüzdanında.';
    } catch (_) {
      status =
          'Alım henüz doğrulanamadı. Mağazayı açınca tekrar kontrol edilecek.';
    }
    notifyListeners();
  }

  Future<bool> connect() async {
    final ok = await AtlasAccount.link(await CoffeeCloud.client());
    await refresh();
    return ok && google;
  }

  Future<bool> prepareStore() async {
    if (!await connect()) return false;
    products.clear();
    final db = await CoffeeCloud.client();
    final config = (await db.functions.invoke(
      'atlas-account',
      body: {'action': 'play_ready'},
    )).data;
    if (config['ready'] != true ||
        (await PackageInfo.fromPlatform()).packageName != config['package']) {
      throw const FormatException(
        'Bu hesap ve paket için Google Play lisans testi henüz açılmadı.',
      );
    }
    _account = config['accountId'];
    await recoverPurchases();
    final result = await _billing.queryProductDetails({
      for (final n in [1, 3, 5]) 'atlas_stone_$n',
    });
    if (result.error != null || result.productDetails.isEmpty) {
      throw const FormatException('Play test paketleri bulunamadı.');
    }
    for (final p in result.productDetails) {
      products[int.parse(p.id.split('_').last)] = p;
    }
    return true;
  }

  Future<void> buy(int n) async {
    final p = products[n];
    if (p == null || _account == null) return;
    final started = await _billing.buyConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: p,
        applicationUserName: _account,
      ),
      autoConsume: false,
    );
    if (!started) throw const FormatException('Play test alımı başlatılamadı.');
  }
}
