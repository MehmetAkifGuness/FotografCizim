# Mimari

Fotoğraf alma ve önizleme, `lib/features/photo_acquisition/` altında uygulanır. Diğer sorumluluklar plan aşamasındadır. Dizinler ve arayüzler, ilgili özellik geliştirildiğinde ihtiyaç kadar eklenir.

## Fotoğraf alma ve önizleme

`PhotoAcquisitionService`, üç işlemi arayüzden ayırır: kamera, galeriden tekli seçim ve Android'de kayıp sonuç kurtarma. `ImagePickerPhotoService` gerçek platform işlemlerini yürütür. Ekran açılırken kurtarma denenir ve kurtarılan dosya normal seçimle aynı önizleme doğrulamasından geçer.

Önizleme, kaynak dosyadan Flutter kod çözücüsüyle üretilir. Uzun kenar en fazla 1600 piksele indirilir, kaynak dosya değiştirilmez ve en-boy oranı korunur. Geçersiz dosya veya iptal mevcut önizlemeyi kaldırmaz. Ekranda tutulan önizleme değiştirilirken serbest bırakılır. Kamera dosyası geçici önbellekte kalabilir. Kaldırma işlemi yalnızca ekran seçimini temizler.

Önizleme, kod çözücünün EXIF yön davranışını kullanır. Yön ve aynalama için sentetik testler Flutter test motorunu kapsar. Kaynak piksel koordinatlarıyla eşleme ve EXIF normalizasyonu ayrı bir V0.1 görevidir.

## Sorumluluklar ve veri akışı

| Sorumluluk | Planlanan sınır |
| --- | --- |
| Fotoğraf alma | Kamera ve galeri erişimini platforma uyarlayan katman. İptal, izin reddi ve okunamayan dosya ayrıştırılır. |
| Bölge seçme ve önizleme | Flutter ekranı fotoğrafı, serbest çizilen seçimi, işleme durumunu ve sonucu gösterir. Durum yönetimi seçilen yöntemi ve gerçek sonucu takip eder. |
| Koordinat dönüşümü ve maske | Görüntü işleme mantığı ekran dönüşümünden kaynak koordinatlarını hesaplar, seçimi doğrular ve maskeyi oluşturur. |
| Nesne ayrıştırma | Polygon Mask ve GrabCut aynı giriş ve sonuç sözleşmesine uyan iki ayrı yöntemdir. Kaynak fotoğraf ve seçim ortak girdilerdir. Sonuç maskeyi ve kullanılan yöntemi belirtir. |
| Çizim | V0.2'de çizgi verisini ve renkli veya siyah-beyaz modu yöneten ayrı bir özellik. Ayrıştırma sonucunu referans olarak kullanır. |
| Karşılaştırma ve puanlama | V0.3'te görüntü ön işleme ve ölçüm, V0.4'te ölçümlerin puana dönüştürülmesi. Arayüzden bağımsız geliştirilecek. |
| Yerel saklama | Kalıcı kayıt gerektiğinde dosya ve üst veri işlemleri arayüzden ayrılır. Depolama biçimi ve veritabanı seçimi bu aşamada açıktır. |

Fotoğraf seçimi → yönü düzeltilmiş kaynak görüntü → kaynak piksel koordinatlarında seçim → seçilen ayrıştırma yöntemi → maske ve önizleme.

## Koordinatlar ve maske

- Bölge seçimi geliştirildiğinde EXIF yönünün, aynalama dahil, kaynak piksel uzayı kurulurken bir kez uygulanması planlanıyor. Ekrandaki fotoğraf, seçim ve tam çözünürlüklü maske aynı yönü düzeltilmiş piksel uzayına dayanır. En ve boy, düzeltme sonrasındaki boyutlardır.
- Dokunma noktaları widget'ın yerel mantıksal koordinatlarındadır. Gerçekte çizilen görüntü dikdörtgeni, en-boy oranı ve kenar boşlukları hesaba katılarak ters dönüşüm uygulanır. Sonradan yakınlaştırma veya kaydırma eklenirse bu dönüşüm de terslenir. Görüntünün dışındaki noktalar kaynak piksel olarak yorumlanmaz.
- Seçim kapalı bir çokgen olarak değerlendirilir. Yetersiz nokta veya sıfır alan gibi geçersiz seçimler algoritma çalıştırılmadan kullanıcıya bildirilir.
- Nihai maske, yönü düzeltilmiş kaynakla aynı en ve boydadır. Önizleme daha küçük çizilebilir. İşlem çözünürlüğü düşürülürse seçim aynı ölçekle dönüştürülür. Nihai etiket maskesi kaynak boyutuna en yakın komşu örneklemeyle taşınır ve kaynak piksellerle hizalanır.

## Yöntemler ve doğrulama

Polygon Mask, seçilen çokgenin içini ön plan olarak işaretler. GrabCut, seçimden türetilen başlangıç maskesiyle nesne sınırını iyileştirmeyi hedefler. Yöntemler ayrı ayrı seçilir ve Flutter widget'ı gerektirmeden test edilir. GrabCut hata verdiğinde veya geçerli sonuç üretemediğinde aynı seçimle Polygon Mask kullanılabilir. Önizleme hangi yöntemin sonuç ürettiğini gösterir. Kullanıcının iptali işleme hatası olarak değerlendirilmez.

CPU yoğun Dart işlerini ayrı bir isolate'ta yürütmek planlanıyor. Android'de OpenCV'yi Kotlin ile bağlamak ve Flutter'dan `MethodChannel` aracılığıyla çağırmak aday çözümdür. Native iş arka planda yürütülmeli. Paket boyutu, veri kopyalama, bellek, süre ve iOS'a uyarlama maliyeti küçük bir prototiple ölçülmeden bu yaklaşım seçilmeyecek. [Flutter platform kanalları](https://docs.flutter.dev/platform-integration/platform-channels)

İlk testler sentetik görsellerle EXIF dönüşümünü, kenar boşluklarını, kaynak ve maske hizasını, yöntemlerin bağımsızlığını ve GrabCut hata yolunu kapsayacak. Kamera ve galeri akışları ile native entegrasyon ayrıca Android cihazda doğrulanacak.
