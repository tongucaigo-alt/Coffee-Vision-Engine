# V166 — Ay Işığı tasarım bütünlüğü

17 Kasım 2026. Temel kaynak V162 `dbc6efd`. Çalışma dalı
`codex/atlas-moon-polish-v163`; Android teslim sürümü `1.0.0-moon.166`.

Kullanıcının onayladığı tasarım düzenlemeleri yalnız Ay Işığı alt sayfalarına
uygulandı. Onaylı W ana ekranının gövdesi, medalyonları, üst çubuğu ve gezinme
yapısı kaynak karşılaştırmasında aynı kaldı. Ortak tema ve tuş çizimleri,
kahve/Tarot, profil, AI, reklam veya depolama politikaları değiştirilmedi.

- **Uyum:** iki burç kompakt Atlas tuşları ve mevcut profil seçimiyle aynı
  alt liste diliyle seçilir. İlişki/Arkadaşlık, krem kapsül ve seçili kahve
  yüzeyini kullanır. Büyük yazıda seçimler alt alta açılır. Alan adları ekran
  okuyucu düğme adlarında korunur. Slogan ikincil, çift ve hikâye önceliklidir.
- **Sezgi:** üç özdeş taş krem/adaçayı malzeme, bakır kontur, hafif mineral
  çizgileri ve gölgeyle çizilir. Yönerge, taş ve sonuç birlikte dengelenir;
  sonuç Atlas kartındadır. Taş gövdesindeki iki renkli lineer geçiş, Android'de
  çok duraklı geçişlerde görülen ince kesik çizgileri önler. Ekran okuyucu
  dokunma eylemi eklenmiştir. İlk dokunuş kilidi, 9 saniyelik açılma, rastgele
  yıldız konumu ve tekrar oynama davranışı korunur.
- **Rüya:** takvim ve yıldız filtresi aynı Atlas yüzey ailesini kullanır.
  Boş defter kısa ve sıcak bir yönlendirme gösterir. Yazma alanı kısa ekran
  veya klavyede 3, normal ekranda 5 satırdan başlayıp büyür. Pasif kaydet
  başlığı okunur kalır; etkinlik kuralı değişmez.
- **Günlük burç:** normal yazıda iki, büyük yazıda tek sütun seçim sunar.
  Tarihler gösterimde Türkçeleştirilir; kayıt/servis gün anahtarları aynı ISO
  biçiminde saklanmaya devam eder.
- **Dilek:** göl alanı kullanılabilir yüksekliğe göre ayarlanır. Bırakmada
  görünüm göle döner ve gerçek sahne yüksekliği 400 ms'de yumuşakça büyür;
  fener hedef boyuta çizilip eski boyuta kırpılmaz. Kaydırmada sahne korunur.
  Dileklerim daha dar ikincil eylemdir. Dalga maskesi ve fenerin uzak konumu,
  fotoğrafın kırpmasından hesaplanan kıyı çizgisini izler; daha yüksek sahnede
  fener karaya çıkmaz ve kıyı dalgalanmaz. V162 dalga formülleri, 15 saniyelik
  yolculuk, uzak ışık, hareket azaltma ve rota/arka plan duraklatması korunur.

Yeni görsel, video, model veya bağımlılık eklenmedi. Rüya/dilek kayıtları,
runtime, oyun tur modeli, burç servisi ve yerel hikâye dosyaları değişmedi.
V162 kaynaklı aynı sürüm/tanımlar ile ayrı çalışma ağacında karşılaştırma
APK'sı alındı; sonuçlar `output/v166-delivery/protected-comparison.json` içinde.

Doğrulama: dar ekran (320×568), normal ekran (390×844), 2× yazı, klavye,
son burca kaydırma, seçim/sekme koruma, semantik eylem, özdeş taş raster'ı,
ilk animasyon kareleri ve yerel kayıt akışları denetlendi. Yüksek sahne için
eklenen raster testi kıyıda sıfır değişim, suda gerçek piksel hareketi ve
uzak fener/ışık halesinin karaya çıkmamasını doğrular. Analiz ve
`git diff --check` temiz. Testler yalnız sentetik geçici veriler kullanır.

Son tam tarama: **949 başarılı, 22 mevcut isteğe bağlı atlama**, Ay Işığı
dışındaki `gateway_product_flows_test.dart` içindeki bir bildirim testi
başarısız oldu. Aynı dosyanın izole tekrarında **10/10 geçti**; dosya veya
ilgili ürün kodu değiştirilmedi. Son su/fener ve yeni responsive tasarım
testleri ayrıca **14/14 geçti**. Tam tarama logu ve izole tekrar logu birlikte
teslim edilir; ilk tarama tamamen başarılıymış gibi raporlanmaz.

Teslim paketinin kimliği, SHA-256'sı, boyutu, kaynak kaydı, Android kurulum
doğrulaması ve görselleri teslim klasöründeki manifestte bulunur. Fiziksel
telefon kurulumu veya fiziksel cihazda akıcılık kabulü bu işin kapsamında
yapılmadı.

Emülatör grafik sınırı: varsayılan/SwiftShader GLES yolunda qemu host süreci
görüntü alma sırasında ve görüntü alınmadan kapanabildi. Windows olay kaydı
`0xc0000005`, modül `unknown` bildirir; dump içerikleri okunmadı. Sebep
kanıtlanmadı. Aynı AVD verileri silinmeden `-gpu host -feature -Vulkan` ile
açıldığında AMD RX 9070 XT OpenGL yolunda yolculuk tamamlandı, kapanış ve
iki ekran görüntüsünden sonra uygulama açık kaldı. Bunlar fiziksel cihaz
akıcılık kabulü veya bütün grafik sürücülerine ilişkin güvence değildir.
Çalıştırma seçenekleri dışında kalıcı AVD ayarı değiştirilmedi.

V166, paket/imza/artmış sürüm kontrolü ve doğrulanmış özel yedek sonrasında
yalnız `install -r` ile kuruldu. Açılış öncesindeki **20 kalıcı dosyanın
tamamı birebir aynı**, ilk kurulum zamanı korunmuştu. Sentetik Android
önizlemeleri kaydetme seçeneği kapalı yürütüldü.

Son V166 Android kontrolünde yolculuk tamamlandı, **23,5 saniye** sonrasında
uygulama ve ekran görüntüsü alma çalışıyordu. Tamamlanan sahnede iki kare
arasında kıyı bölgesinde **0**, su bölgesinde **306.120 değişen piksel**
ölçüldü; uzak fenerin fotoğraftaki su üzerinde kaldığı görsel olarak doğrulandı.
