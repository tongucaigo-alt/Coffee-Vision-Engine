# Ay Işığı çalışma kaydı

## Doğrulanmış başlangıç

- Onaylı kaynak: `%USERPROFILE%/Documents/Codex/2026-11-12/atlas-v152-github`, `codex/atlas-v152-buttons`, commit `9f5f4b9`.
- Gerçek V152 derleme klasörü: `%USERPROFILE%/Documents/Codex/2026-11-12/atlas-v141-umay-guides/atlas_contribution_app`.
- Derleme manifesti: diagnostic paket, versionCode 152, versionName `1.0.0-kimi-test.152`.
- APK SHA-256: `f01b130f6f0cddc98a0b06272eb01de243a73a3dab9d82e07069f048eb211d29`; kaynak manifestiyle eşleşti.
- Kaynak manifestindeki 88 dosyanın tamamı gerçek derleme kaynağıyla bayt düzeyinde eşleşti. Eksik veya farklı dosya yoktu. Daha yeni onaylı teslim bulunmadı.
- Yeni çalışma: `%USERPROFILE%/Documents/Codex/2026-11-13/atlas-ay-isigi`, `codex/atlas-ay-isigi`. Önceki çalışma kopyaları ve bağlı OneDrive klasöründeki kullanıcı dosyaları değiştirilmedi.
- Üst dizinlerde ve kaynakta ilgili `AGENTS.md` bulunmadı. `ATLAS_ENGINEERING_HANDBOOK.md` özellikle 13. bölüm okundu. Donmuş kamera/Vision paketleri değiştirilmedi.

## Uygulama haritası ve ortak parçalar

`lib/offline_main.dart` → `OfflineStartupApp` → `OfflineContributionApp` → `ContributionHome`. Beşli gezinme `contribution_design.dart` içinde; Tarot mevcutsa Kahve, Tarot, Ay Işığı, Kayıtlarım, Ayarlar. Tarot devre dışıyken indeksler dinamik hesaplanır. Eski doğrudan `ContributionHome` kullanımları yeni sekmeyi zorunlu almaz. Geri tuşu mevcut anasayfa/taslak davranışını korur.

- Ay Işığı, Rüya Günlüğü ve Günlük Burcum için mevcut Atlas tema/tuşları kullanılır. Yeni bitmap üretilmedi. Rüya altyapısı yalnız Ay Işığı'na girilince açılır; mevcut kahve açılışını bekletmez.
- Profil: mevcut `UserProfileStore`, burç: mevcut `ZodiacSign`. Eksik burç için yalnız burç seçilir; hitap, yaş, medeni durum, kahve yorumunda burç kullanma tercihi korunur.
- Kahve: mevcut `AiStore`, değişmez sonuç kimliği. Yıldız sınırı 20.
- Tarot/Günün Kartı: mevcut `TarotStore`, açılım kimliği ve sonuç. Ortak Tarot yıldız sınırı 20.
- Rüya: yeni `dream-local/state.json`, UUID kayıt kimliği, yerel günlük tarih, aynı gün birden fazla farklı kayıt. Kullanıcı kararıyla **ayrı 20 rüya yıldızı**. Rüya metni 12.000, kişisel not 6.000 karakterle sınırlı; mevcut kayıt biçimleri geçerli.
- AI: `AiTransport` ve `AiCancellation` ortak; rüya ayrı prompt ve bağlam kullanır. Kahve/Tarot istemlerine rüya eklenmez. Yerel günlüğü kaydetmek veya eski kaydı açmak AI çağırmaz.
- Umay: mevcut `assets/umay/umay-speaking-right.png`, Atlas renk/çerçeve dili. Kullanıcı kararıyla yeni yorumun sonuna ilk erişimde öneri bir kez görünür, kalıcı olarak işaretlenir. Eski yorumlar kendiliğinden yeni üretim veya ilk-kullanım balonu başlatmaz; Not ekle erişimi vardır.
- Not ve otomatik yıldız aynı depo işleminde flush + atomik rename ile saklanır. Not silmek falı veya yıldızı silmez. Zaten yıldızlı kayda not eklemek yeni yer tüketmez. Dolu sınırda not editörü açık kalır, Umay açık hata gösterir, kullanıcı yıldız yönetiminden kaldıracağı kaydı kendisi seçer. Kalıcı taslak/yıldızsız not politikası seçilmedi, eklenmedi.
- Ses: `ReadingSpeechButton` + tek `ReadingSpeech` + Android `ReadingSpeechChannel`. Kullanıcı başlatır/durdurur, yeni AI veya bulut ses isteği yoktur. Yalnız yüklü çevrimdışı Türkçe ses seçilir. Eksik seste Türkçe yönlendirme gösterilir. Uzun metin platform sınırının altında parçalara ayrılır. Rota değişimi, sayfanın kapanması ve arka plana geçiş sesi durdurur. İki eylem tek cihaz motorunu paylaşır.

Android ses tasarımı için resmi [TextToSpeech API](https://developer.android.com/reference/android/speech/tts/TextToSpeech) ve [Engine API](https://developer.android.com/reference/android/speech/tts/TextToSpeech.Engine) kontrol edildi. Kaynakta iOS uygulama hedefi yok; iOS ses desteği/derlemesi sağlanmış sayılmaz.

## Korunan veri ve arıza davranışı

Rüya yorum isteğinden önce metin telefonda saklanır. Hata/iptal/yeniden açılış metni silmez. Çift dokunma tek aktif isteğe bağlanır. Kapanışta yarım kalan iş otomatik yeniden gönderilmez. İptal edilmiş bir işten gelen geç yanıt saklanan yorumu değiştirmez. Bozuk günlük dosyası yeni boş günlükle ezilmez. Aynı dizine erişen Rüya deposu örnekleri ortak yazma sırasını kullanır.

Notlar araştırma dışa aktarımlarına, profile veya rüya promptuna eklenmez. Kahve sonucuna yapılan geç metadata/oy yazımı yeni notu veya Umay görülme işaretini geri alamaz. Notlar ilgili fal kimliğine bağlıdır; başka fala taşınmaz. Günlük burç servisi ve canlı kabul ayrıntıları: [yerel servis kaydı](atlas_ai_gateway/AY_ISIGI_LOCAL_SERVICE.md).

## Doğrulama

- `flutter test --reporter expanded`: **884 başarılı, 22 atlanan, 0 hata**. Özel canlı AI bayrakları verilmedi. Log: `output/flutter-final.log`. Atlanan kontrollerin varlığı fiziksel/ücretli kabulün tamamlandığı anlamına gelmez.
- `node --test` (`atlas_ai_gateway`): **47 başarılı, 0 hata**. Gerçek loopback HTTP ve sentetik upstream kullanıldı; dış model çağrısı yok.
- Son görsel test dosyası `flutter test test/moon_widget_test.dart --reporter expanded`: **6 başarılı**. Bunlar tam gruptaki testlerle örtüşür; toplama eklenmez. Log: `output/moon-ui-final.log`.
- `flutter analyze --no-pub`: **No issues found**.
- `git diff --check`: temiz.
- `flutter build apk --debug --target lib/offline_main.dart --build-number=153 --build-name=1.0.0-ay-isigi.153 --dart-define=ATLAS_DIAGNOSTIC=true --dart-define=ATLAS_AI_LAB=true`: başarılı. Native Android TTS katmanı derlendi.
- Derleme manifesti `com.coffeeplatform.atlas_contribution_app.diagnostic`, versionCode **153**, versionName `1.0.0-ay-isigi.153`. APK SHA-256: `e7cec0f70127c835531632dcd67ba4f91532ab1dbea6a3c4d1c3eaf958063572`.

Bu APK yalnız derleme doğrulamasıdır, onaylı V152'nin yerine cihaz teslimi değildir. Özel Kimi anahtarları ve `ATLAS_IMAGE_SCREEN` yerel görsel modeli bu derleme doğrulamasına eklenmedi; telefona kurulmadı.

Yeni testler: aynı gün birden fazla kayıt ve kalıcı kimlik, çift istek, iptal/geç yanıt, kesilmiş işin yeniden açılması, bozuk depo/disk hatası, üç depoda 20 yıldız sınırı/not silme, eski kayıt biçimleri, geç metadata yazımında notun korunması, yalnız rüya metninin iletilmesi, İstanbul gece yarısı, eski günün gösterilmemesi, paylaşılan 12 burç, eşzamanlı yayın kilidi ve belirsiz üretimin tekrar gönderilmemesi. Mevcut kahve/Tarot/kamera-galeri/kayıt önbelleği/silme/kurtarma testleri tam grupta çalıştı. Dört sekme bekleyen eski test, yetkili beş sekme kararına göre güncellendi ve sekmelerin tam sırasını da denetliyor.

320×740 ve 390×844 boyutlarında sistem yazı ölçeği **1.6** ile gerçek uygulama başlangıcından sekme geçişi, Rüya Günlüğü → yaz/kaydet → kayıt aç/geri dön akışı çalıştırıldı. Yerel görseller `output/moon-ui/` altında; Ay Işığı, kaydedilmiş rüya ve Umay/not görünümü incelendi. Beş sekme için büyük yazıda menü yüksekliği artırılarak kesilme giderildi. Bunlar Flutter render görüntüleridir; telefon ekran görüntüsü değildir.

Fiziksel Türkçe sesin yüklü olması/kalitesi, gerçek cihazda uzun okuma, gerçek kamera çekimi ve yeni özelliklerin cihaz üzerinde kabulü yapılmadı. Yerel sentetik testler, gerçek model/telefon sesi ve canlı hizmet kanıtı olarak sunulmaz.

Telefon yalnız salt okunur sorgulandı: `test telefonu`, SM-A566B. Normal paket V54; diagnostic V152; ui_preview V140. Bunların hiçbiri kaldırılmadı, temizlenmedi veya güncellenmedi. `ui_preview` da harcanabilir sayılmadı. Hiçbir ücretli AI isteği veya gerçek özel rüya/fal metni kullanılmadı.

Kullanıcı yerel modeli seçti, canlı bağlantıyı sonraya bıraktı. Rüya yorum kotası açık karar olarak kaldı. Reklam, sembol kütüphanesi, Günün Niyeti ve Günün Sayısı eklenmedi.
