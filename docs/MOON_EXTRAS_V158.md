# V158 — Ay Işığı ek özellikleri

16 Kasım 2026. Yerel Android test teslimi; telefon kurulumu ve mağaza yayını yapılmadı.

## Kaynak ve kapsam

Başlangıç, `2026-11-16/atlas-ui-fixes-v156` çalışma ağacındaki temiz `07aa932`
kaydıdır. V157 teslimi `2026-11-13/atlas-ay-isigi/output/v157-delivery/Atlas-V157.apk`
ile doğrulandı: 494.976.983 bayt. Üst dizinlerde/kaynakta uygulanabilir `AGENTS.md`
bulunmadı; `ATLAS_ENGINEERING_HANDBOOK.md`, Ay Işığı çalışma kaydı ve V157 teslim
notları okundu. Daha yeni yerel teslim bulunmadı. Önceki çalışma ağacı korunarak
ayrı `codex/atlas-moon-extras-v158` dalı ve aynı adlı çalışma ağacı açıldı.

Plan: mevcut ekran ve tuşları incele; üç özelliği yalnız Ay Işığı'na ekle;
isteğe bağlı yerel kaydı, oyunu ve metin kapsamını doğrula; mevcut test grubunu
çalıştır; aynı derleme ayarlarıyla APK büyümesini ölç. Kapsam dışı ekran,
gezinme, kamera/Vision/yorum motoru, reklam veya kayıt şeması değiştirilmedi.

## Davranış

- **Dilek Feneri:** Dilek alanı ve düğmenin hemen üstünde başlangıçta kapalı
  kayıt seçeneği. Seçilmezse depo hiç açılmaz, dosya oluşturulmaz; taslak
  otomatik kaydedilmez. Seçilirse yalnız `wish-local/wishes.json` içine metin,
  yerel tarih/saat ve kalıcı kimlik yazılır. Tarih filtresi, aynı gün birden
  fazla kayıt, okuma ve onaylı silme vardır. Yazımlar ortak sıra, flush ve
  atomik dosya değiştirme kullanır. Bozuk dosya ezilmez; başarısız yazımda
  editör açık kalır. Çift dokunma tek dilek bırakır. Bırakınca editörün geçici
  metni temizlenir; sonradan kayıt sorusu çıkmaz.
- Fener, mevcut `atlas-welcome-still.jpg` gölünün üzerinde 12 saniyede küçülüp
  uzaklaşır. Su halkaları ve fener kodla çizilir. Kapanış:
  “Bir dilek, küçük bir ışık…”. Sistem hareket azaltma tercihinde son kare
  gösterilir. Klavyenin kişiselleştirilmiş öğrenmesi dilek alanında kapalıdır.
- **Sezgi Oyunu:** `Random.secure().nextInt(3)` yıldızı tur oluşturulurken bir
  kez belirler. Üç taş seçim öncesi özdeştir. İlk dokunuş eşzamanlı kilitlenir;
  yıldız değişmeden gerçek taşında yavaşça belirir. Normal açılma animasyonu
  9 saniyedir; seçimle birlikte yaklaşık 10–15 saniyelik sakin bir akış
  hedeflenir. Sonuç süresiz kalır. Yalnız “Yeniden oyna” yeni tur açar; geri
  dönüş her zaman mümkündür. Süre sayacı, puan, seri ve reklam yoktur.
- **Burçların Tatlı Uyumu:** Kullanıcı iki burcu seçer. İlişki ve Arkadaşlık
  aynı ekranın iç seçimleridir; değişim burçları korur. Sıralanmış çift
  anahtarı ters sırayı eşitler; 12 aynı burç çifti dahildir. Paketlenen JSON,
  her sekmede 78, toplam 156 farklı Türkçe mini hikâye içerir. İçerik yüklenirken
  eksik/yinelenen eşleşme kontrol edilir. Günlük burç servisi ve profil yazımı
  kullanılmaz. Dar ekran/büyük yazıda yeni uzun başlık tamamen okunur.

Üç akış da yereldir. AI istemcisi, sunucu, hesap, reklam ve telemetri bağlantısı
yoktur. Dilekler mevcut rüya/kahve/Tarot kayıtlarına veya araştırma aktarımına
eklenmez. Android'in mevcut `allowBackup=false` ayarı korunur. Yeni bağımlılık,
video veya eşleşme başına görsel yoktur; mevcut göl, tipografi ve tuşlar kullanılır.

## Ton kontrolü

Tam içerikten önce aşağıdaki üç çiftin iki tonu yan yana yazılıp kontrol edildi.

| Çift | İlişki | Arkadaşlık |
|---|---|---|
| Boğa · İkizler | Boğa, İkizler'in geçen hafta söz ettiği tatlıyı bulur. İkizler yolda üç kez fikir değiştirince kutu biraz dolaşır; sonunda iki çatal çıkarıp parkta paylaşırlar. | Bir kahve için buluşurlar; İkizler sahafa sapar, Boğa pastaneyi es geçmez. “Bir saat” dedikleri gün akşama uzar. Bir dahakine dönüş yoluna da bir kahveci koyarlar. |
| Koç · Yengeç | Koç kapıda “Hadi çıkalım” der; Yengeç çantaya iki sandviç sıkıştırır. Aceleyle unutulan örtüye biraz söylenirler, sonra bankta yan yana yer açarlar. Bugün kısa bir sahil yürüyüşü yeter. | Koç piknik ekibini toplar, Yengeç kimin çayını nasıl içtiğini hatırlar. Top oyunu sofraya fazla yaklaşınca küçük bir itiraz yükselir. Birlikte çaydanlığı kurtarıp maça mola verirler. |
| Başak · Yay | Başak hafta sonu rotasını çıkarır; Yay haritada görünmeyen bir sokağa döner. İlk itirazın ardından aynı küçük fırının önünde dururlar. Dönüşte plana yalnız bir satır eklerler: biraz kaybolmak. | Başak kamp çantasını listeyle toplar, Yay gitarı getirip kupasını unutur. “O listede kupa da vardı” sözü kahkahaya karışır. Akşam ateş yerine termosun başında şarkı seçerler. |

## Doğrulama ve teslim

Son genel tur: **919 başarılı, 22 mevcut isteğe bağlı test atlandı, 0 hata**.
Yeni özelliklerin 9 birim ve 10 widget testi bu sayıya dahildir. Son görsel
turda aynı 10 widget testi tekrar geçti; toplama eklenmez.
`flutter analyze --no-pub` ve `git diff --check` temizdir.

| APK | Bayt |
|---|---:|
| Önceki V157 teslimi | 494.976.983 |
| Aynı klasörde yeniden derlenen değişiklik öncesi V157 | 494.994.499 |
| Aynı sürüm/isim/tanımlarla özellikler eklenmiş ölçüm APK'sı | 495.043.677 |
| V158 test teslimi (`1.0.0-moon.158`, kod 158) | 495.043.677 |

Eşit yapılandırmayla özellik artışı **49.178 bayt (0,049 MB)**; yaklaşık 3 MB
tasarım hedefinin altındadır. Tarihsel V157 teslimine göre gerçek dosya farkı
**66.694 bayt**tır. İlk ara paketlemede kalan ZIP boşluğu yeniden derlemeyle
giderildi; ölçüm için kullanılan son APK'lar manifestte kaydedilmiştir.
APK'ya elle sıkıştırma veya varlık silme uygulanmadı.

Çalıştırılan komutlar ve son sayılar, APK boyutları, SHA-256, sürüm/paket
kimliği ve kaynak kaydı `output/v158-delivery/manifest.json` içinde bulunur.
Derleme girdisi `lib/offline_main.dart`, türü debug; diagnostic, AI laboratuvarı,
yerel fotoğraf modeli ve mevcut özel Kimi test yapılandırması korunur. Özel
tanımlar dosyası yalnız derlemeye verilir; değeri raporlara veya Git'e yazılmaz.

Ek doğrulamalar:

- Kayıtsız yol, seçili kayıt, yeniden açılış, aynı gün çoklu kayıt, tarih
  filtresi, silme/iptal, eşzamanlı yazım, bozuk dosya ve disk hatası.
- Hızlı çift dokunma, yanlış/doğru seçim, yıldız yerinin sabitliği, sonucun
  ekranda kalması ve yeni turun tamamen sıfırlanması. Üretim, eşit aralıklı
  rastgele seçim API'sini kullanır; tohumlu 12.000 tur kontrolü ek kanıttır.
- 156 benzersiz metin, 78 çift, bütün ters sıralar, aynı burçlar, sekmelerde
  seçim koruma. Ekran testlerinde ağ istemcisi oluşturulması hata sayılır.
- Gerçek uygulama başlangıcı → Ay Işığı → Dilek Feneri → kayıt → geri → Rüya
  Günlüğü akışı. Yeni kayıt dosyasının rüya deposunun yanında oluştuğu denetlenir.
- 390×844 normal yazı ve 320×568 iki kat yazıda üç ekran, göl animasyonu,
  sonuçlar, kaydırma ve klavye açıkken düğmeye erişim. Görseller Flutter
  render çıktılarıdır; fiziksel cihaz görüntüsü değildir.
- Önceki 1.536 izlenen dosya, izinli iki mevcut dosya dışındaki kaynaklarda
  birebir karşılaştırıldı. APK'da 335 görsel/font/model/video varlığı;
  bunların içindeki 63 onaylı tuş PNG'si ve 3 model V157 ile birebir eşleşir.

Fiziksel Android/iOS cihaz kabulü, gerçek parmak/klavye hissi, düşük donanımda
animasyon akıcılığı ve cihazda uygulama kapatma/yeniden başlatma kontrolü
yapılmadı. Yeniden açılma yerel gerçek dosya deposu ve widget yeniden kurulumuyla
doğrulandı. Kullanıcı cihazına kurulum, veri temizleme, canlı ücretli AI isteği,
GitHub yayını ve mağaza yayını yapılmadı. Atlanan mevcut isteğe bağlı testler
bu işte yapılmış sayılmaz.
