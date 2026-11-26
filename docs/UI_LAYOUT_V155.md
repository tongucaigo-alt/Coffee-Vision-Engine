# V155 — Tuş hizalaması ve sabit Tarot ekranı

16 Kasım 2026. Yerel Android tanılama sürümü: `1.0.0-layout.155` / `155`.

- Kahve ve Tarot ana ekranlarının onaylanan görselleri korunur.
- Ay Işığı sayfaları, günlük, burçlar, notlar ve seslendirme değiştirilmez.
  Ortak tuş hizalaması rota kapsamında uygulanır; Ay Işığı sekmesinde kapalıdır.
- Yeni tuşların yazı ve simge grupları PNG'nin gölgesi ve saydam kenarı hariç
  görünen yüzeyine ortalanır. PNG dosyaları değiştirilmez.
- Kayıtlarım'daki Kahve/Tarot seçicisi tek krem gövde ve koyu seçili yarımdan
  oluşur. Filtre aralıkları azalır; mevcut seçim, kayıt önbelleği ve gezinme korunur.
- Tarot ruh hâli tuşları genişler; seçim işareti yazıyı kaydırmaz. Açıklama tek
  satırdır. Küçük ekranlarda veya büyük yazıda seçenekler seçim penceresinde açılır.
- Tarot kart seçimi ve yorum isteği sayfası sonlu ekrana yerleşir. Yorum çıktısı
  kaydırılabilir. Hazırlama, yeniden deneme ve hata aynı ayrılmış alanları kullanır.
  Sağlayıcı adı yerine mevcut küçük kahve animasyonu gösterilir.

Doğrulama: genel test turunda 887 geçti, 22 isteğe bağlı test atlandı. Son ortak
tuş ve kayıt hizalaması kontrollerinde 32 test geçti; statik analiz temizdir.
320×568–412×700 ve 384×832 ekranlar, büyük yazı ve azaltılmış hareket kontrol edilir.
Ay Işığı'nın önceki sürümden alınan beş görüntüsü birebir aynıdır. Korunan 307
dosyanın içeriği ve APK içindeki 63 tuş PNG'si ile üç model dosyası korunur.

Yalnız `Atlas_API36` emülatörü, aynı paket ve imza doğrulanarak `install -r` ile
güncellenir. Her yükseltmeden önce özel veri yedeği alınır; uygulama açılmadan
önce tüm dosyaların birebir aynı kaldığı doğrulanır (V154'te 15, V155'te 16 dosya).
Gerçek fal isteği yapılmaz.
Özel derleme tanımları, APK ve doğrulama/yedek dosyaları Git'e dahil edilmez.
