# Ay Işığı — yerel servis hazırlığı

## V168 günlük yayın kurulumu

Günlük Burcum, V168 testinde kahve falında kullanılan Kimi K2.6 ile üretilir. Yayıncı yalnız tarih ve burcu modele gönderir. Okuma uç noktası Atlas erişim anahtarıyla hazır metni sunar.

- Yayıncı özel gateway yapılandırmasındaki `horoscopes.directory` ve `horoscopes.model` alanlarını kullanır. Model nesnesinde `baseUrl`, `model`, `apiKey` ve `noThink` bulunur. Mevcut `horoscopes.modelAlias` ayarı da kullanılabilir. Kimi anahtarı ve Atlas testçi anahtarları özel yapılandırmada kalır.
- Windows'taki **Atlas Daily Horoscope** görevi İstanbul saatiyle 00.01'de ve kullanıcının oturum açışında `tool/run-horoscope-publisher.ps1` çalıştırır. Aynı günün tamamlanmış dosyası varsa üretim yapılmaz. **Atlas AI Gateway Local** görevi oturum açılışında okuma servisini başlatır. Yerel test görevleri Windows kullanıcı oturumu gerektirir.
- 12 burç doğrulanınca yayın tek dosya olarak görünür. Başarılı yayından sonra önceki günlük dosyalar ve üretim kayıtları temizlenir. Başarısız çalıştırmada yeni set yayına girmez. Yayıncı gün, durum, tamamlanan burç sayısı ve hata nedenini özel yapılandırmanın yanındaki `horoscope-publisher.log` dosyasına yazar.
- Sonucu belirsiz model isteği otomatik tekrarlanmaz. Aynı günün kilidi süreç çöktüğünde kalmışsa çalışan yayıncı olmadığı doğrulanmadan kilide dokunulmaz. Servis taşınırken özel ayarlar ve geçerli yayın dizini birlikte taşınır. Yeni zamanlayıcı ve servis doğrulandıktan sonra eski yayıncı durdurulur.

## 13 Kasım 2026 hazırlık kaydı

13 Kasım 2026. Kullanıcı günlük burç için mevcut yerel modeli seçti, ardından canlı bağlantının sonraya bırakılmasını istedi. Bu belge bir yayın/kurulum yapıldığını ifade etmez. Gerçek model üretimi, tünel açma, servis yeniden başlatma ve zamanlayıcı kaydı bu çalışmada yapılmadı.

## Mevcut yapı ve maliyet

Var olan gateway, token ile kimlik doğrulanan tek üretim kuyruğunu kullanır. Rüya için aynı kuyruğa ayrı `atlas-dream-context-v1` ve `atlas-dream-prompt-v1` sözleşmesi eklendi; bir açık istek bir deneme yapar. Kahve ve Tarot'un bağlamları/promptları korunur. Rüya metni ve sonucu mevcut kuyruk gibi yalnız RAM'de tutulur; istek içerikleri loglanmaz. Telefon yalnız kullanıcının yorum isteğinde seçilen rüyanın metnini gönderir. Profil, kişisel not, takvim ve eski rüyalar gönderilmez.

Mevcut özel yapılandırmadan yalnız gizli olmayan alanlar kontrol edildi: `atlas` takma adı, `qwen3-14b`, `127.0.0.1:1234`, gateway portu 8787. Ayarlar değiştirilmedi. Model API'si bu çalışmada erişilebilir değildi; `lms` aracı kullanılabilir kurulum/daemon bulamadı. Gerçek model kalitesi ve canlı erişim henüz doğrulanmadı.

Günlük burç yerel modelle hazırlandığında sağlayıcı API ücreti yoktur; bilgisayar/GPU, elektrik ve servis barındırma giderleri devam eder. Her gün en fazla 12 istek, istek başına 700 çıktı token sınırı: en fazla 8.400 çıktı token/gün, 30 günde 360 istek. Düşünme tokenları ve gerçek üretim süresi modele bağlıdır; bu sayı çalışma süresi veya toplam işlem maliyeti garantisi değildir. Ekran açma ve tekrar okuma üretim başlatmaz.

## Canlı kurulum yapılacağı zaman

1. Mevcut LM Studio kurulumunu ve **kullanıcının zaten kullandığı** modeli aç. Yeni model indirmek veya kurulum değiştirmek bu teslimin parçası değildir. Yerel API'nin çalıştığını doğrula.
2. Özel `gateway.json` dosyasına, mevcut `models` ve `testers` alanlarını koruyarak aşağıdaki nesneyi ekle. `directory` tek yayıncı ve gateway'in ortak kullandığı, yedeklenen **kalıcı** yerel dizin olmalıdır. Bu örnekte hiçbir token/API anahtarı bulunmaz.

```json
"horoscopes": {
  "modelAlias": "atlas",
  "directory": "%USERPROFILE%/AppData/Local/AtlasAiBeta/daily-horoscopes"
}
```

3. Güncel kaynakla gateway'i mevcut güvenli başlatma yolundan çalıştır. Başka çalışan gateway'i kendiliğinden durdurma. Bu kaynak `/api/ai/v1/capabilities` içinde rüya prompt sürümü/özetini duyurur.
4. Tek seferlik günlük yayın komutu, PowerShell'de:

```powershell
$env:ATLAS_AI_CONFIG = Join-Path $env:LOCALAPPDATA 'AtlasAiBeta/gateway.json'
node ./tool/publish-horoscopes.mjs --generate
```

Bu komut modeli gerçekten çalıştırır; bu çalışmada yalnız sentetik üreticiyle test edildi. `--generate` olmadan üretim yapmaz. Model adresi yalnız loopback HTTP veya HTTPS olabilir. `modelAlias` hazır yerel modele işaret etmelidir.

5. Çıktıda günün 12 burcu tamamlandığında gateway aynı gün için metin sunar. Telefonun Ayarlar bölümünde mevcut **Atlas servisi** profili ve testçiye ait erişim bilgisi kullanılır; üretim modeli bağlantısı günlük burç okuma servisi olarak kullanılmaz. Burç eksikse uygulama yalnız burç seçtirir; kahve için burç kullanım tercihini değiştirmez.
6. Daha sonra aynı komutu İstanbul günü başında tek kez çalıştıran sunucu/işletim sistemi zamanlayıcısı kurulabilir. Bu teslimde zamanlayıcı kaydedilmedi. Bilgisayar uyuyorsa içerik hazır olmayabilir; ekran dünün metnini bugün olarak sunmaz. Quick Tunnel geçicidir; sürekli erişim/dağıtım değildir.

## Tarih, tekrar ve arıza davranışı

- Yayın günü `Europe/Istanbul`. API günün tarihini sunucuda belirler. Telefon aynı İstanbul günü için önbellek tutar; ekran açıkken gece yarısı ve uygulamaya dönüşte gün yeniden kontrol edilir.
- `GET /api/ai/v1/horoscopes/:sign` yalnız dosya okur. Token sahipleri aynı gün/burç için aynı metni alır. Kaynak yoksa 503 döner; üretim başlatmaz.
- Tamamlanan günlük dosya değişmez. Yeniden çalıştırmak 12 metni yeniden üretmez. Aynı gün iki yayıncının çalışmasını özel dosya kilidi önler. Bu çözüm tek makine ve tek kalıcı dosya sistemi içindir; dağıtık veritabanı iddiası yoktur.
- Her burç isteğinden **önce** diske `started` işareti yazılır. Sonuç doğrulanıp diske yazılmadan süreç kesilirse aynı burç otomatik yeniden denenmez. Operatör, sonucu belirsiz işlemi ve modelin boşta olduğunu incelemelidir. Kilit/checkpoint dosyalarını körlemesine silmek çift üretime yol açabilir.
- İşlem ortasında gün değişirse eksik/eski gün yeni gün diye yayımlanmaz. 12 burç tamamlanmadan günlük dosya görünür olmaz. Hatalı veya kısmi dosya sıfırlanmaz.
- Telefon bugünün geçerli önbelleğini çevrimdışıyken okuyabilir. Önceki gün dosyası bugünün yorumu olamaz. Cihaz saati yanlışsa gün doğrulaması başarısız olabilir; saat ayarı uygulama tarafından değiştirilmez.

## Açık kararlar ve gerçek kabul

Rüya yorumunun günlük ücretsiz kotası/reklam kuralı seçilmedi. Hiçbir gelir modeli, reklam veya günlük hak politikası eklenmedi. Uzak yayın öncesinde bu karar ele alınmalıdır.

Canlı kabul: gerçek yerel modelle 12 Türkçe metnin insan kontrolü, bilgisayar yeniden açılışı, kalıcı dizin/yedekleme, gerçek zamanlayıcı, iki ayrı telefonun aynı metni görmesi ve mobil ağdan erişim. Bunlar sentetik testlerin yerine geçmez.
