# V160 — Kraliçe düzeni

17 Kasım 2026. Kullanıcının onayladığı Kraliçe/Cassiopeia örneği uygulandı. Başlangıç V159 (`db98c00`).

Yalnız `moon_home_buttons.dart` içindeki normal ekran yerleşimi ve bağlantı çizimi değişir. Soldan sağa Rüya Günlüğü → Dilek Feneri → Sezgi Oyunu → Burçların Tatlı Uyumu → Günlük Burcum sırası W oluşturur. Rüya Günlüğü en büyük, Günlük Burcum ikinci büyük, diğer üçü aynı küçük boyuttadır. Önceden onaylanan PNG'ler, yazı stilleri, callback ve etkinlik koşulları aynıdır.

Dört ince, soluk bakır segment görsellerin arkasında çizilir. Çizgi uçları dairelerin dışında durur; etiket alanları ilave boşlukla çizimden çıkarılır. Katman dokunma veya ekran okuyucu hedefi oluşturmaz. Tuş grubu altta, boş alan üstte kalır. V159'daki çok kısa ekran / büyük sistem yazısı uyarlamaları korunur.

Ay sembolü, merkez ve üst çubuktaki Ay Işığı başlıkları, açıklama, diğer sekmeler, alt gezinme ve alt sayfalar değişmez. Yeni varlık, bağımlılık, model, servis veya veri şeması eklenmez.

Doğrulama: mevcut geometri ve dokunma testlerine normal telefon boyutlarında W sırası ve bağlayıcı katmanın varlığı kontrolü eklendi. Daire eşitliği kontrolü kayan nokta hesaplarında 0,001 dp tolerans kullanır. Genel test, analiz, APK kimliği, imza, varlık ve üst/alt ekran karşılaştırmaları output/v160-delivery kayıtlarındadır.

Genel test sonucu: 927 başarılı, 22 mevcut isteğe bağlı test atlandı. Flutter analyze ve git diff --check temizdir. V159 ile uygulama render karşılaştırmasında üst alan, alt gezinme, 320 ve 390 genişlikte kayıtlı rüya ekranları piksel düzeyinde aynıdır.
