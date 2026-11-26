# V161 — Kraliçe grubunun dikey dengesi

17 Kasım 2026. V160 üzerine yalnız Ay Işığı tuş grubunun dikey hizası değişti: alt kenara yaslamak yerine, açıklama ile alt gezinme arasındaki kalan alanda orta noktanın biraz altında tutulur (`Alignment(0, .30)`). Kullanılabilir ek boşluğun yaklaşık %65'i üstte, %35'i altta kalır; mevcut üst/alt kenar boşlukları korunur.

Tüm beş tuş ve W bağlantıları birlikte taşınır. Boyut, sıra, göreli konum, metin, görsel, çizgi ve callback değişmez. Ay sembolü, başlık, açıklama, alt gezinme ve diğer sayfalar aynı kalır. Kısa ekranlardaki uyarlamalar aynı hesapları kullanır.

Bu dar kapsam için mevcut 8 yerleşim/etkileşim/uygulama ekranı testi tekrar geçti; Flutter analyze temizdir. Genel 927 testlik grubun son tam çalışması V160'tadır. V161 APK ve emülatör doğrulaması output/v161-delivery kayıtlarında bulunur.
