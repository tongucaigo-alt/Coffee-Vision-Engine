# V167 — Ay Işığı boşluk ve yerleşim dengesi

18 Kasım 2026. Temel: V166 `6464f00`. Çalışma dalı
`codex/atlas-moon-spacing-v167`. Kullanıcı, boşluk dağılımı hakkındaki
tasarım değerlendirmesinin uygulanmasını onayladı.

- **Sezgi:** appbar altındaki yönerge, ortadaki taş sahnesi ve alttaki
  kart/tekrar alanı üç bölge olarak yerleşir. Mevcut nefes alma yönlendirmesi
  başlangıçta sonuç kartındadır; aynı kart bekleme ve sonuca dönüşür.
  Metin ölçeğine göre alan baştan ayrılır. İlk seçim, bekleme, sonuç ve
  yeniden tur sırasında taşların konumu değişmez. Gizli etkileşimli eylem
  oluşturulmaz. Taş painter'ı ve oyun turu modeli birebir korunmuştur.
- **Dilek:** tamamlanan sahne normal yazıda daha fazla alan kullanır;
  kapanış yazıları birlikte durur ve Dileklerim alt güvenli alana oturur.
  Kısa ekran/büyük yazıda içerik kaydırılır. Editörün doğal yüksekliği
  korunur; yalnız kapanış görünümü kalan yüksekliği kullanır. Gölün state'i
  yerleşim değişiminde korunur; su saati veya fener yolculuğu yeniden başlamaz.
- **Uyum:** yönerge, seçim ve sekmelerin arası sıkılaştırıldı; hikâyenin
  önündeki ayrım korundu. Seçim, sekme ve hikâye davranışı değişmedi.

Onaylı W ana ekranı, Rüya/Günlük Burcum sayfaları, ortak tema, tuşlar,
görseller, shader ve su/fener renderer'ı değiştirilmedi. Veri saklama,
AI, reklam, profil, kamera ve motor paketleri kapsam dışındadır.

Doğrulama: ilgili altı dosyada **39 test başarılı**, Flutter analizi ve
`git diff --check` temiz. Testler 390×844 ve 320×568, 1×/2× yazı, klavye,
kayıt akışları, semantik seçim, sabit taş konumları, alt eylemin hizası ve
göl state'inin bırakma boyunca korunmasını kapsar. Gerçek fontlarla ilk,
bekleme ve sonuç görüntüleri incelendi. Bu sınırlı UI değişikliğinde tüm
uygulama test paketi yeniden çalıştırılmadı.

V166 kaynaklı aynı sürüm adı/numarası ve tanımlarla ayrı çalışma ağacında
karşılaştırma APK'sı alındı. **220 kod dışı APK varlığı birebir aynı**;
W dahil korunan Moon dosyaları ve taş painter'ı aynı kaldı. Boyutlar ve
SHA-256 `output/v167-delivery/protected-comparison.json` içindedir.

V167, paket/imza/artmış sürüm kontrolü ve doğrulanmış özel yedek sonrasında
yalnız `install -r` ile emülatöre kuruldu. Açılış öncesindeki **20 kalıcı
dosya birebir aynı**, ilk kurulum zamanı korunmuştu. Mevcut host GPU
oturumu kullanıldı; kalıcı AVD ayarı değiştirilmedi. Fiziksel telefona
kurulum ve fiziksel cihazda akıcılık kabulü yapılmadı. Teslim paketi
`1.0.0-moon.167` adlı debug/diagnostic önizlemedir.

Android kontrolünde üç taşın seçim öncesi ve sonrasındaki sınırları birebir
aynı kaldı. Fener akışı tamamlandı ve 22,8 saniye sonrasında uygulama açıktı.
Dileklerim düğmesinin alt sınırı 2400 piksel ekranda 2285 pikseldeydi.
İki tamamlanmış kare arasında kıyıda 0, su bölgesinde 244.880 piksel değişti.
Sentetik dilek kaydedilmedi. Simülatör yeni turun Sezgi ekranında bırakıldı.
