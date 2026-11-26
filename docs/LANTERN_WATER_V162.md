# V162 — Dilek Feneri su ve ışık animasyonu

17 Kasım 2026. Temel: V161 `de0f902`. Ayrı çalışma ağacı/dal:
`2026-11-17/atlas-lantern-water-v162`, `codex/atlas-lantern-water-v162`.
Kullanıcı dalga, doğal süzülme, suya temas ve kırılan sıcak yansıma önerisini
onayladı. Son karede uzakta bir ışığın kalması esas alındı.

- Mevcut göl fotoğrafının yalnız su bölgesi küçük bir yerel fragment shader ile
  hareket eder. Kıyı ve çerçeve sabittir; aynı `BoxFit.cover` kırpması korunur.
- Yeni vektör fener: kâğıt gövde, ince taban, yumuşak iç ışık ve küçük yalpa.
  Suya yerleşirken iki halka bir kez yayılır. Eğri akıntı üzerinde 15 saniyede
  uzaklaşır; arkasındaki iz ve altındaki parçalı yansıma konumunu takip eder.
- Yolculuk tamamlanınca uzaktaki ışık kalır. Su saati 24 saniyede kesintisiz
  döner; fenerin yolculuğunu yeniden başlatmaz. Kapanış yazısı yavaşça belirir.
- Başka rota, `TickerMode` veya uygulamanın arka plana geçmesi suyu ve devam
  eden yolculuğu durdurur; dönüşte aynı ilerlemeden sürer. Hareket azaltma
  tercihinde tamamlanmış, sabit ve erişilebilir kapanış gösterilir.
- Shader kullanılamazsa aynı fotoğraf, vektör fener ve yansıma erişilebilir
  kalır. Testler gerçek shader yüklenmesini ayrıca zorunlu doğrular.

Kayıt seçeneği, isteğe bağlı yerel kayıt/silme, diğer Ay Işığı sayfaları,
V161 W düzeni, onaylı tuşlar, kahve/Tarot, AI ve reklam kuralları değişmez.
Yeni bağımlılık, görsel veya video eklenmedi. Dilek metni animasyon katmanına
aktarılmaz; başarılı bırakmadan sonra geçici editör metni yine temizlenir.

Doğrulama: **936 test başarılı, 22 mevcut isteğe bağlı test atlandı**;
`flutter analyze --no-pub` ve `git diff --check` temiz. Dokuz yeni test gerçek
shader raster'ında sabit kıyı/hareketli suyu, hareket azaltmayı, döngü
sürekliliğini, rota/yaşam döngüsünü, dispose temizliğini ve gerçek yerel kayıtla
yarım yolculukta gidip dönmeyi denetler. Mevcut 19 ek özellik testi de geçti.

`Atlas_API36` emülatörü paket/imza/artmış sürüm doğrulanarak yalnız `install -r`
ile güncellendi; öncesindeki **20 kalıcı dosya** açılıştan önce birebir korundu.
Kaydetme seçeneği kapalı sentetik dilekle gerçek Android akışı 0,8 / 3 / 8 /
15,5 / 21. saniyelerde görüntülendi; yolculuk tamamlandı ve Atlas açık kaldı.
İlk video kayıt denemesinde qemu host süreci kapandı. Aynı AVD veriler
temizlenmeden yeniden açıldı; video olmadan tekrar normal akış tamamlandı.
Kapanmanın nedeni kanıtlanmadı. Fiziksel telefonda akıcılık kabulü yapılmadı.
Telefon kurulumu, veri temizleme, canlı ücretli AI veya dış yayın yapılmadı.

Aynı giriş noktası, debug türü, özel tanımlar ve sürüm adı/numarasıyla alınan
önce/sonra APK: **504.652.214 → 504.652.308 bayt (+94 bayt)**. Tarihsel V161
teslimine göre fark **24.038 bayt**. Derleme önceki yerel fotoğraf modellerini
ve bağlantı ayarlarını korur. Paket, SHA-256, kaynak kaydı, loglar ve korunan
varlık karşılaştırması `output/v162-delivery/manifest.json` içindedir.
