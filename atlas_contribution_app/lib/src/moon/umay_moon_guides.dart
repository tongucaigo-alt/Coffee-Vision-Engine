import 'package:flutter/material.dart';
import '../umay_guide_scope.dart';
import '../umay_home_tour.dart';

class MoonGuideDefinition {
  const MoonGuideDefinition(this.id, this.title, this.entry, this.steps);
  final String id, title, entry;
  final List<UmayTourStep> steps;
}

const moonGuides = [
  MoonGuideDefinition(
    'moon-home',
    'Ay Işığı’na merhaba',
    'Ay Işığı ana sayfasını açtığında',
    [
      UmayTourStep(
        target: 'moon-welcome',
        pose: UmayPose.calm,
        message:
            'Ben Umay. Ay Işığı’nda rüyalarına, dileklerine ve küçük keşiflerine birlikte yer açalım.',
      ),
      UmayTourStep(
        target: 'moon-home-dream',
        message:
            'Rüyalarını Rüya Günlüğü’ne yazabilirsin. İstersen kaydettikten sonra rüyana birlikte bakarız.',
      ),
      UmayTourStep(
        target: 'moon-home-horoscope',
        message:
            'Günlük Burcum’da burcun için hazırlanan bugünkü metni okuyabilir veya sesli dinleyebilirsin.',
      ),
      UmayTourStep(
        target: 'moon-home-wish',
        message:
            'İçinden geçen bir dileği fenerle göle bırakabilirsin. Defterinde saklamak senin seçimin.',
      ),
      UmayTourStep(
        target: 'moon-home-intuition',
        message:
            'Sezgi Oyunu’nda üç taştan birini seçip yıldızı arayabilirsin. Bu küçük oyun şansa dayanır.',
      ),
      UmayTourStep(
        target: 'moon-home-harmony',
        message:
            'İki burç seçip ilişki ya da arkadaşlık için küçük bir hikâye okuyabilirsin. Dilersen başka bir ikili de denersin.',
      ),
    ],
  ),
  MoonGuideDefinition('moon-dream-journal', 'Rüya Günlüğü', 'Rüya Günlüğü’nü açtığında', [
    UmayTourStep(
      target: 'dream-write',
      message:
          'Aklında kalan bir görüntü, his ya da cümleyle başlayabilirsin. Rüyamı yaz seni yazma sayfasına götürür.',
    ),
    UmayTourStep(
      target: 'dream-filter-date',
      message:
          'Takvimden gün seçerek o günün rüyalarını bulabilirsin. Tüm günler ile bütün kayıtlarına dönersin.',
      fallback:
          'Rüyaların birikince takvimden bir gün seçerek onları bulabilirsin. Tüm günler ile bütün kayıtlarına dönersin.',
    ),
    UmayTourStep(
      target: 'dream-filter-stars',
      message:
          'Yıldızlılar, saklamak istediğin rüya yorumlarını bir araya getirir. En fazla 20 rüya yorumunu yıldızlayabilirsin.',
      fallback:
          'Kayıtların birikince Yıldızlılar ile yıldızladığın rüya yorumlarını görebilirsin. En fazla 20 rüya yorumunu yıldızlayabilirsin.',
    ),
    UmayTourStep(
      target: 'prefix:dream-entry-',
      message:
          'Bir kayda dokunarak rüyanı ve varsa kayıtlı yorumunu açabilirsin. Açmak yeni bir fal hazırlatmaz.',
      fallback:
          'Kaydettiğin rüyalar burada yer alacak. Bir kaydı açmak yeni bir fal hazırlatmaz.',
    ),
  ]),
  MoonGuideDefinition(
    'moon-dream-write',
    'Rüyanı yazma',
    'Rüyamı yaz sayfasını açtığında',
    [
      UmayTourStep(
        target: 'dream-text',
        allowPartialTarget: true,
        message: 'Rüyanı buraya yazabilirsin.',
      ),
      UmayTourStep(
        target: 'dream-save',
        message: 'Rüyanı bu tuşla kaydedebilirsin.',
        fallback: 'Bir şey yazınca kaydet tuşu açılır.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-dream-saved',
    'Kaydedilmiş rüyana bakma',
    'Henüz yorumlatmadığın bir rüyayı açtığında',
    [
      UmayTourStep(
        target: 'dream-original',
        pose: UmayPose.calm,
        message:
            'Rüyan burada saklanıyor. İstersen şimdi, istersen başka bir zaman dönüp okuyabilirsin.',
      ),
      UmayTourStep(
        target: 'dream-interpret',
        message:
            'Rüyamı yorumla ile rüyana birlikte bakabiliriz. Göndermeden önce açılan onayda devam edebilir ya da vazgeçebilirsin.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-dream-reading',
    'Rüya yorumunu okuma',
    'Yorumu hazır bir rüyayı açtığında',
    [
      UmayTourStep(
        target: 'dream-reading',
        pose: UmayPose.calm,
        message:
            'Rüyan için hazırlanan metin burada. Sayfayı kaydırarak tamamını okuyabilirsin.',
      ),
      UmayTourStep(
        target: 'dream-speech',
        message:
            'Sesli dinle ile metni telefonunun sesiyle dinleyebilirsin. Aynı tuşla okumayı durdurabilirsin.',
      ),
      UmayTourStep(
        target: 'dream-star',
        message:
            'Yıldızla ile bu rüya yorumunu kolay bulmak üzere ayırabilirsin. Yeniden dokunursan yıldızını kaldırırsın.',
      ),
      UmayTourStep(
        target: 'dream-notes',
        message:
            'Not ekle ile kendine bir not bırakabilir, sonradan düzenleyebilir ya da silebilirsin. Not eklemek kaydı yıldızlar; yer doluysa hangi yıldızı kaldıracağını sen seçersin.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-horoscope-sign',
    'Günlük burcun için seçim',
    'Günlük Burcum’da henüz burç seçmediğinde',
    [
      UmayTourStep(
        target: 'daily-signs',
        message:
            'Bugünkü metni okumak için burcunu buradan seçebilirsin. Başka kişisel bilgi gerekmez.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-horoscope-reading',
    'Günlük burcunu okuma',
    'Günlük Burcum’da bugünün metni açıldığında',
    [
      UmayTourStep(
        target: 'daily-reading-header',
        pose: UmayPose.calm,
        message:
            'Burcun ve metnin ait olduğu gün burada yazıyor. Bugünün telefona kaydedilen metnine daha sonra internetsiz de dönebilirsin.',
      ),
      UmayTourStep(
        target: 'daily-speech',
        message:
            'Sesli dinle ile bugünkü metni dinleyebilirsin. Aynı tuşla durdurabilir, sayfayı kaydırarak okumaya devam edebilirsin.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-wish',
    'Dilek Feneri',
    'Dilek Feneri’nin yazma ekranını açtığında',
    [
      UmayTourStep(
        target: 'wish-text',
        message:
            'İçinden geçen dileği buraya yazabilirsin. Sözcüklerin yalnız sana ait.',
      ),
      UmayTourStep(
        target: 'wish-save-choice',
        message:
            'Dileğimi defterime kaydet’i seçersen dileğin bu telefonda saklanır. Seçmezsen deftere eklenmez.',
      ),
      UmayTourStep(
        target: 'wish-release',
        message:
            'Feneri göle bırak ile dileğini küçük bir ışığa uğurlayabilirsin. Biraz burada kalabilir ya da istediğinde dönebilirsin.',
        fallback:
            'Dileğini yazınca Feneri göle bırak tuşu açılır. Küçük ışığı izleyebilir ya da istediğinde dönebilirsin.',
      ),
      UmayTourStep(
        target: 'wish-journal-open',
        message:
            'Dileklerim, saklamayı seçtiğin dilekleri açar. Deftere kaydetmediğin dilekler burada görünmez.',
      ),
    ],
  ),
  MoonGuideDefinition('moon-wish-journal', 'Dileklerim', 'Dileklerim’i açtığında', [
    UmayTourStep(
      target: 'wish-filter-date',
      message:
          'Takvimden gün seçerek o gün sakladığın dilekleri bulabilirsin. Tüm günler ile hepsine dönersin.',
    ),
    UmayTourStep(
      target: 'prefix:wish-entry-',
      message:
          'Bir dileğe dokunarak tamamını okuyabilirsin. İstersen ayrıntı sayfasından silebilirsin.',
      fallback:
          'Saklamayı seçtiğin dilekler burada birikir. Bir dileği açarak tamamını okuyabilir veya silebilirsin.',
    ),
  ]),
  MoonGuideDefinition(
    'moon-wish-reading',
    'Sakladığın dileği okuma',
    'Defterindeki bir dileği açtığında',
    [
      UmayTourStep(
        target: 'wish-reading',
        pose: UmayPose.calm,
        message:
            'Dileğin ve onu sakladığın gün burada. Buradan dilediğin zaman yeniden okuyabilirsin.',
      ),
      UmayTourStep(
        target: 'wish-delete',
        message:
            'Dileği sil bu kaydı defterinden kaldırır. Açılan onayda vazgeçersen dileğin saklanmaya devam eder.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-intuition',
    'Sezgi Oyunu’na başlama',
    'Sezgi Oyunu’nun seçim ekranını açtığında',
    [
      UmayTourStep(
        target: 'moon-intuition-stage',
        message:
            'Bu bir şans oyunu. Yıldız her turun başında rastgele bir taşa yerleşir.',
      ),
      UmayTourStep(
        target: 'moon-intuition-stage',
        pose: UmayPose.calm,
        message: 'Taşını seçince yıldızın yerini göreceksin.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-intuition-result',
    'Sezgi Oyunu’nun sonucu',
    'Sezgi Oyunu’nda sonuç tamamen göründüğünde',
    [
      UmayTourStep(
        target: 'moon-intuition-replay-action',
        message:
            'Yeniden oyna ile yeni bir tur başlatabilirsin. Yıldız yeniden rastgele yerleşir; önceki seçimin yeni turu etkilemez.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-harmony',
    'Burçların Tatlı Uyumu',
    'Burçların Tatlı Uyumu’nu açtığında',
    [
      UmayTourStep(
        target: 'İlk burç',
        message:
            'İlk burcu buradan seçebilirsin. Açılan listeden istediğin burca dokunman yeterli.',
      ),
      UmayTourStep(
        target: 'İkinci burç',
        message:
            'İkinci burcu da buradan seçebilirsin. Aynı burcu iki kez seçmen de mümkün.',
      ),
      UmayTourStep(
        target: 'harmony-kind-selector',
        message:
            'İlişki ve Arkadaşlık arasında geçerek aynı ikili için farklı bir hikâye okuyabilirsin. Bunlar eğlence için hazırlanmış kısa hikâyeler.',
      ),
    ],
  ),
  MoonGuideDefinition(
    'moon-harmony-story',
    'İkilinin hikâyesi',
    'İki burcun hikâyesi açıldığında',
    [
      UmayTourStep(
        target: 'harmony-story',
        pose: UmayPose.calm,
        message:
            'Seçtiğin ikilinin hikâyesi burada. İlişki ve Arkadaşlık arasında dilediğin gibi geçebilirsin.',
      ),
      UmayTourStep(
        target: 'harmony-another',
        message:
            'Başka bir ikili dene ile yeni burçlar seçebilirsin. Önceki seçimlerin seni sınırlamaz.',
      ),
    ],
  ),
];

MoonGuideDefinition moonGuide(String id) =>
    moonGuides.firstWhere((g) => g.id == id);

/// Each Moon page owns its guide; no route, model or storage action is simulated.
class MoonGuide extends StatelessWidget {
  const MoonGuide({
    required this.id,
    required this.child,
    this.ready = true,
    super.key,
  });
  final String id;
  final Widget child;
  final bool ready;
  @override
  Widget build(BuildContext context) => UmayGuideOnce(
    id: id,
    steps: moonGuide(id).steps,
    markSeenOnFinish: true,
    ready: ready,
    child: child,
  );
}
