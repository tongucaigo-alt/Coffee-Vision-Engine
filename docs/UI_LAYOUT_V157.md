# V157 — Görsel tarama bulgularının düzeltilmesi

16 Kasım 2026 · Android tanılama sürümü `1.0.0-ui.157` / `157`.

- Fotoğraf eylemlerinde simge ve yazı, tuş yüzeyinin içinde en az 4 dp boşlukla
  ortalanır. Dar alanda yarım tuşlar yerine oklarla tam eylem grupları açılır;
  çok uzun başlıklar için sabit boyutlu bir işlem menüsü kullanılır.
- Büyük yazıda Tarot ruh hâli ve diğer yeni tuşların iç boşlukları korunur.
  PNG'nin kenar ve gölgesi kırpılmadan kendilerine ayrılan alana sığdırılır.
- Açılır pencereler ve sembol seçimi güncel tuş temasını devralır. Sembol
  penceresinin alt eylemleri sabittir; yalnız liste kendi alanında kaydırılır.
  Klavye açıkken arama ve çıkış eylemi görünür kalır.
- Büyük yazı/dar ekran alt menüsünde seçili sekmenin tam adı tek geniş satırda
  gösterilir. Beş hedefin erişilebilir adları ve en az 48 dp dokunma alanları
  korunur; normal görünüm ve menünün toplam yüksekliği değiştirilmez.
- Ayarlar, Görünüm / Araçlar / Destek gruplarıyla sabit ekranlara ayrılır.
  Bilgilerim, dört kısa bölüm kullanır. Değerler bölüm geçişlerinde korunur;
  kaydetme, yaş doğrulama, isteğe bağlı alanlar ve silme davranışı değişmez.
  Uzun burç/medeni durum seçenekleri çok satırlı, okunabilir seçim alanındadır.
- Kullanım rehberinin salt okunur örnekleri mevcut tuş görselleriyle çizilir;
  bölüm açıklamaları yeni gezinmeyle eşleştirilir.

Doğrulama: genel turda **900 test geçti, 22 isteğe bağlı test atlandı**. Son
gölge/tuş güncellemesinden sonra ilgili **55 test** tekrar geçti. Kamera
yerleşiminin **5 testi** geçti; 1,3× ve 1,6× ara yazı boyutları da
ölçülen içerik yüksekliğiyle doğrulanır; `flutter analyze --no-pub` temizdir. 320×568,
412 piksel genişlik, iki kat yazı, klavye ve bölümler arası veri koruma kontrol
edilir. Eski gezinme testleri yeni görünür bölüm/sayfa eylemlerini kullanır;
önceki ana ekran ölçü referansı değiştirilmez.

Korunan 307 dosyanın içeriği değişmez: Ay Işığı sayfaları, rüya/burç işleyişi,
ortak not/seslendirme, kamera/analiz paketleri ve tuş PNG'leri korunur. Ay Işığı
görüntü karşılaştırmasındaki fark yalnız istenen ortak alt menüdedir; sayfa
içeriği, rüya ve not görüntüleri değişmez. 63 PNG ve üç model APK içinde V155 ile
birebir karşılaştırılır.

Yalnız `Atlas_API36` emülatörü aynı paket/imza ve artan sürüm doğrulanarak
`install -r` ile güncellenir. Öncesinde özel yedek alınır; açılıştan önce 16
uygulama dosyasının birebir korunduğu doğrulanır. Gerçek fotoğrafın çerçevesi
V155 ile piksel düzeyinde aynıdır. Özel derleme tanımları, APK, kayıt yedeği ve
kontrol artefaktları Git'e eklenmez.
