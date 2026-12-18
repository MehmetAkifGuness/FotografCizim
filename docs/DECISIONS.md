# Teknik kararlar

| Karar | Seçilme nedeni | Alternatifler | Dezavantajlar | Doğrulama durumu |
| --- | --- | --- | --- | --- |
| Flutter ve Dart ile Android öncelikli geliştirme, iOS'a uyarlanabilir platform sınırları | Tek Dart kod tabanıyla ilk cihaz akışını hızlı doğrulamak | Android için tamamen Kotlin, iki platformu eşzamanlı başlatmak | Bazı platform entegrasyonları ayrı uyarlama ister | Android başlangıç uygulaması fiziksel cihazda doğrulandı. iOS kapsamı doğrulanmadı. |
| Görüntü işlemeyi öncelikle cihazda yürütmek, fotoğrafları varsayılan olarak cihazda tutmak ve ücretli API/bulut hizmeti kullanmamak | Mahremiyet, çevrimdışı kullanım ve maliyet | Uzak işlem, karma işlem | Süre ve bellek ihtiyacı cihaza bağlı | Politika onaylı. Gerçek görüntülerde performans henüz ölçülmedi. |
| Önce Polygon Mask, ardından ayrı seçilebilen GrabCut. GrabCut başarısızsa Polygon Mask kullanılabilir | İlk yöntem öngörülebilir bir temel sağlar. İkinci yöntem nesne sınırını iyileştirebilir ve ortak sözleşmeyle yeni yöntem eklenebilir. | Yalnız çokgen, Flood Fill, cihaz içi segmentasyon modeli | Çokgen kullanıcının çizgisiyle sınırlı. GrabCut başlangıç seçimine duyarlı ve daha maliyetli. | Yöntem sırası ve geri dönüş kararı onaylı. Uygulama ve kalite ölçümü bekliyor. |

| Fotoğraf alma için Flutter ekibinin `image_picker` 1.2.4 paketi | Sistem kamera uygulaması, tekli fotoğraf seçici ve Android kayıp sonuç kurtarma aynı pakette. Kamera veya medya için geniş manifest izinleri gerektirmiyor. | Kamera ve galeri intent'lerini doğrudan Kotlin ile yönetmek, ayrı bir kamera paketi kullanmak | Kamera çıktısı geçici olabilir. Platform seçicisinin davranışı cihaza bağlıdır. Kamera arayüzü özelleştirilmez. | Flutter ≥3.41.0, Dart ≥3.11.0 ve Android API 24+ gereksinimleri doğrulandı. `image_picker_android` 0.8.13+17 çözümlendi. [Paket ve lisans](https://pub.dev/packages/image_picker/versions/1.2.4) (BSD-3-Clause ve Apache-2.0). |

## Açık kararlar

| Aday veya açık konu | Değerlendirme gerekçesi | Alternatifler | Dezavantajlar | Doğrulama durumu |
| --- | --- | --- | --- | --- |
| Android Kotlin ve Flutter platform kanalı üzerinden OpenCV | native işlemeyi Dart arayüzünden ayırabilmek | Dart FFI, mevcut bir Flutter bağlayıcısı | Paket boyutu, veri aktarımı ve iOS için ayrı uyarlama | Aday. Paketleme ve cihaz ölçümleri bekliyor. |
| Görüntü karşılaştırma ve puanlama yöntemi | Sonucun farklı ölçek ve çizim tarzlarında tutarlı olması gerekir | Kontur benzerliği, piksel ölçütleri, ölçütleri birleştirme | Her ölçüt farklı çizim biçimlerine karşı yanlılık gösterebilir | Kesinleşmedi. Sentetik örneklerle V0.3–V0.4'te değerlendirilecek. |
| İşleme çözünürlüğü ve yerel saklama biçimi | Bellek ve hız dengesi ile kaydetme ihtiyacı gerçek akışa bağlı | Tam/azaltılmış çözünürlük, dosya/yerel veritabanı | Kalite, alan, karmaşıklık ve geçiş maliyeti arasında ödünleşim | Kesinleşmedi. Özellik çalışmaları sırasında ölçülecek. |
