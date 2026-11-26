import 'package:flutter/material.dart';
import 'atlas_design.dart';
import 'umay_home_tour.dart';

/// Disposable teaching cards. No store, runtime, wallet, permission or network
/// is reachable from this widget; even the illustrated controls are inert.
class UmayGuideIllustration extends StatefulWidget {
  const UmayGuideIllustration({
    required this.title,
    required this.steps,
    required this.onFinish,
    this.onPresented,
    super.key,
  });
  final String title;
  final List<UmayTourStep> steps;
  final ValueChanged<bool> onFinish;
  final VoidCallback? onPresented;

  @override
  State<UmayGuideIllustration> createState() => _UmayGuideIllustrationState();
}

class _UmayGuideIllustrationState extends State<UmayGuideIllustration> {
  int _step = 0;
  @override
  Widget build(BuildContext context) {
    final target = widget.steps[_step].target;
    final label = umayIllustrationLabels[target]!;
    final key = ValueKey(
      target.replaceFirst('prefix:', '') +
          (target.startsWith('prefix:') ? 'example' : ''),
    );
    final photo = target.contains('photo') || target.contains('record-detail');
    return UmayHomeTour(
      steps: widget.steps,
      onFinish: widget.onFinish,
      onPresented: widget.onPresented,
      onStepChanged: (step) => setState(() => _step = step),
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          automaticallyImplyLeading: false,
        ),
        body: SafeArea(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Örnek anlatım · Kayıt ve işlem yapılmaz',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: atlasMuted, fontSize: 12),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (photo)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.asset(
                                'assets/guide/example-cup.png',
                                height: 140,
                                fit: BoxFit.cover,
                              ),
                            )
                          else
                            const Icon(
                              Icons.auto_awesome_outlined,
                              size: 42,
                              color: atlasCoffee,
                            ),
                          const SizedBox(height: 16),
                          // This is an illustration, not a replica of a live
                          // page. Labels refer to the real controls by name.
                          Semantics(
                            label: 'Örnek: $label',
                            child: Container(
                              key: key,
                              padding: const EdgeInsets.all(18),
                              constraints: const BoxConstraints(minHeight: 64),
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: atlasCard,
                                border: Border.all(color: atlasBorder),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(label, textAlign: TextAlign.center),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 200),
            ],
          ),
        ),
      ),
    );
  }
}

// Kept explicit so a new catalog target cannot silently produce a misleading
// control or expose internal identifiers to the user.
const umayIllustrationLabels = <String, String>{
  'coffee-photo-image': 'Fincan fotoğrafın',
  'coffee-next-photo': '‹ Önceki fotoğraf    Sonraki fotoğraf ›',
  'coffee-add-photo': 'Fotoğraf ekle',
  'coffee-replace-photo': 'Değiştir',
  'coffee-add-saucer': 'Tabak ekle · İsteğe bağlı',
  'coffee-remove-photo': 'Kaldır',
  'coffee-review-continue': 'Bu fotoğraflarla devam et',
  'tarot-start-daily': 'Günün Kartı',
  'tarot-start-three': 'Üç Kart · Karıştır',
  'tarot-resume': 'Kaldığın yerden devam et',
  'tarot-selection-deck': 'Kapalı kartlardan birini seç',
  'tarot-reshuffle': 'Yeniden Karıştır',
  'tarot-selected-slots': 'Seçtiğin kartlar',
  'tarot-mood-picker': 'Ruh hâlin · İsteğe bağlı',
  'tarot-generate': 'Yorumunu Oluştur',
  'tarot-reading': 'Kartlarının hikâyesi · Örnek metin',
  'tarot-star': 'Yıldızla',
  'prefix:content-report-': 'Bu yorumu bildir',
  'history-filter-0': 'Kayıtlarım · Kahve',
  'history-filter-2': 'Taslaklar',
  'history-filter-3': 'Yıldızlılar',
  'history-kind-tabs': 'Kahve    Tarot',
  'prefix:record-detail-photos-': 'Kaydın fotoğrafları ve işaretleri',
  'prefix:record-read-fortune-': 'Kayıtlı falı oku',
  'prefix:record-edit-': 'İşaretleri düzenle',
  'prefix:record-delete-': 'Sil',
  'tarot-history-filter-0': 'Tarot kayıtları',
  'tarot-history-filter-1': 'Yıldızlılar',
  'prefix:tarot-history-delete-': 'Açılımı sil',
  'prefix:fortune-story-': 'Fincanının hikâyesi · Örnek metin',
  'prefix:fortune-star-': 'Yıldızla',
  'profile-name': 'Bilgilerim · Adın',
  'settings-guide': 'Görünüm → Kullanım Rehberi',
  'settings-connection': 'Araçlar → Fal bağlantısı',
  'settings-privacy': 'Destek → Gizlilik Politikası',
  'prefix:connection-profile-': 'Kullanılabilir fal bağlantıları',
  'connection-add': 'Bağlantı ekle',
  'privacy-heading': 'Gizlilik Politikası',
  'privacy-open': 'Politikayı aç / Adresi kopyala',
  'support-heading': 'Destek',
  'support-open': 'Destek Kanalını Aç',
  'report-reason': 'Bildirim nedeni',
  'report-confirm': 'Bildir / Vazgeç',
  'moon-welcome': 'Ay Işığı',
  'moon-home-dream': 'Rüya Günlüğü',
  'moon-home-horoscope': 'Günlük Burcum',
  'moon-home-wish': 'Dilek Feneri',
  'moon-home-intuition': 'Sezgi Oyunu',
  'moon-home-harmony': 'Burçların Tatlı Uyumu',
  'dream-write': 'Rüyamı yaz',
  'dream-filter-date': 'Takvim / Tüm günler',
  'dream-filter-stars': 'Yıldızlılar',
  'prefix:dream-entry-': 'Örnek rüya kaydı',
  'dream-text': 'Rüyanı yazacağın alan',
  'dream-save': 'Rüyamı kaydet',
  'dream-original': 'Rüyanın kendi metni · Örnek kayıt',
  'dream-interpret': 'Rüyamı yorumla',
  'dream-reading': 'Rüyanın yorumu · Örnek metin',
  'dream-speech': 'Sesli dinle',
  'dream-star': 'Yıldızla',
  'dream-notes': 'Not ekle',
  'daily-signs': 'Burcunu seç',
  'daily-reading-header': 'Burcun ve bugünün tarihi',
  'daily-speech': 'Sesli dinle',
  'wish-text': 'Dileğini yazacağın alan',
  'wish-save-choice': 'Dileğimi defterime kaydet',
  'wish-release': 'Feneri göle bırak',
  'wish-journal-open': 'Dileklerim',
  'wish-filter-date': 'Takvim / Tüm günler',
  'prefix:wish-entry-': 'Örnek dilek kaydı',
  'wish-reading': 'Dileğin ve tarihi · Örnek kayıt',
  'wish-delete': 'Dileği sil',
  'moon-intuition-stage': 'Üç taştan birini seç',
  'moon-intuition-replay-action': 'Yeniden oyna',
  'İlk burç': 'İlk burç',
  'İkinci burç': 'İkinci burç',
  'harmony-kind-selector': 'İlişki / Arkadaşlık',
  'harmony-story': 'İkilinin hikâyesi · Örnek metin',
  'harmony-another': 'Başka bir ikili dene',
  'umay-shop-balance': 'Rüya Taşı bakiyen',
  'umay-shop-packs': 'Rüya Taşı paketleri · Güncel fiyat mağazada gösterilir',
  'umay-shop-campaigns': 'Etkin kampanyalar',
};
