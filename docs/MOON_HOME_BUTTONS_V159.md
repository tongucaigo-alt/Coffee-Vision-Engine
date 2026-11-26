# V159 — Ay Işığı ana tuşları

17 Kasım 2026. Başlangıç V158 (`772c8f7`). Kullanıcının onayladığı beş PNG doğrudan eklendi; yeniden çizim, renk veya dosya içeriği değişikliği yapılmadı.

## Uygulanan kapsam

Yalnız Ay Işığı ana ekranındaki beş tuşun görünümü ve yerleşimi değişti. Normal telefon görünümünde Rüya Günlüğü sol üstte en büyük, Günlük Burcum sağ altta ikinci büyük; Dilek Feneri, Sezgi Oyunu ve Burçların Tatlı Uyumu küçük dairelerdir. Grup kalan içerik alanının altına dayanır; kullanılmayan boşluk üstte kalır. Etiketler dairelerin dışında, aynı hizada ve okunabilir metindir. Dokunma sırasında yalnız hafif ölçek hareketi vardır; yeni basılı durum çerçevesi yoktur.

312 dp içerik genişliğindeki temel çaplar 112 / 96 / 64 dp'dir. Genişliğe göre orantılı uyarlanır. Kısa ekranlarda tuş görselleri küçülür; 48 dp altına inilmez. Çok kısa normal yazılı ekranlarda iki ana tuşun etiketleri yanlarına geçer. Büyük sistem yazısında iki sütun kullanılır. Kullanıcının değiştirilmemesini istediği mevcut büyük başlık alanı ile tüm etiketlerin aynı anda sığmadığı uç boyutlarda, önceki erişilebilir kaydırma davranışı korunur; sistem yazısı küçültülmez veya kesilmez.

Ay sembolü, Ay Işığı başlığı, mevcut açıklama, üst uygulama çubuğu, alt gezinme, diğer sekmeler ve Ay Işığı alt sayfaları korunur. Beş tuşun eski callback, rota ve etkinlik koşulları aynıdır. Kahve/Tarot, kayıtlar, kamera, modeller, AI bağlantısı ve veri depolarında değişiklik yoktur.

## Doğrulama

- Genel Flutter testleri: 927 başarılı, 22 mevcut isteğe bağlı test atlandı.
- Yeni 8 widget testi: 320×568, 360×740, 384×832 ve 390×844; 0,9 / 1 / 1,6 / 2 yazı ölçekleri; hedefler en az 48 dp; tam etiketler; çakışmama; öncelik sırası; görsel ve yazıdan aynı eyleme dokunma; devre dışı Rüya tuşu.
- Flutter analyze temiz; git diff --check temiz.
- V158 öncesi/sonrası gerçek uygulama widget render karşılaştırmasında üst alan ve alt gezinme piksel düzeyinde aynı. Ay ikonu (24,120,336,44), başlık (24,180,336,36), açıklama (24,228,336,21), gezinme (0,708,384,76) sınırları değişmedi; ölçüler 384×832, 0,9 ölçek içindir.
- 320 ve 390 genişlikte kayıtlı rüya ekranları tamamen aynı. DreamJournalPage ve devamındaki mevcut kaynak aynı. Beş PNG SHA-256 değeri onaylı tasarım dosyalarıyla birebir aynı.

V159 yerel Android test APK'sı önceki V158 ile aynı giriş noktası ve derleme tanımlarıyla hazırlanır. Gizli tanımlar dosyası raporlara veya Git'e eklenmez. Ayrıntılı loglar ve paket kimliği output/v159-delivery altında tutulur.

Bu kabul, Flutter render/test doğrulamasıdır. Çalışma sırasında ADB'de bağlı cihaz yoktu; telefon kurulumu ve fiziksel cihaz kabulü yapılmadı. Gerçek kullanıcı verisine, araştırma aktarımına veya canlı AI hizmetine dokunulmadı. GitHub/mağaza yayını yapılmadı.
