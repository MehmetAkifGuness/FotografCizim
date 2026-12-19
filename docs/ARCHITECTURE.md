# Mimari

Fotoğraf alma ve önizleme `lib/features/photo_acquisition/`, görüntü geometrisi `lib/features/image_geometry/` ve serbest alan seçimi `lib/features/area_selection/` altında uygulanır. Ayrıştırma plan aşamasındadır. Dizinler ve arayüzler, ilgili özellik geliştirildiğinde ihtiyaç kadar eklenir.

## Fotoğraf alma ve önizleme

`PhotoAcquisitionService`, üç işlemi arayüzden ayırır: kamera, galeriden tekli seçim ve Android'de kayıp sonuç kurtarma. `ImagePickerPhotoService` gerçek platform işlemlerini yürütür. Ekran açılırken kurtarma denenir ve kurtarılan dosya normal seçimle aynı önizleme doğrulamasından geçer.

Önizleme, kaynak dosyadan Flutter kod çözücüsüyle üretilir. Uzun kenar en fazla 1600 piksele indirilir, kaynak dosya değiştirilmez ve en-boy oranı korunur. Geçersiz dosya veya iptal mevcut önizlemeyi kaldırmaz. Ekranda tutulan önizleme değiştirilirken serbest bırakılır. Kamera dosyası geçici önbellekte kalabilir. Kaldırma işlemi yalnızca ekran seçimini temizler.

`PhotoPreview.sourceSize`, Flutter `ImageDescriptor` tarafından bildirilen yönü düzeltilmiş kaynak boyutudur. Boyut bilgisi için kaynak çözünürlüğünde ek bir kare çözülmez. `previewSize`, ekranda kullanılacak `ui.Image` nesnesinin gerçek, yuvarlanmış boyutudur. Flutter test motorunda sentetik JPEG'lerle sekiz EXIF yönü ve etiketsiz görüntü; kaynak boyutu, önizleme boyutu ve köşe renkleri açısından doğrulandı. Kod çözücü yönü ve aynalamayı uygular, uygulama ikinci bir yön dönüşümü yapmaz. Kaynak dosyaya yazılmaz, özgün EXIF etiketi dosyada kalır.

## Sorumluluklar ve veri akışı

| Sorumluluk | Planlanan sınır |
| --- | --- |
| Fotoğraf alma | Kamera ve galeri erişimini platforma uyarlayan katman. İptal, izin reddi ve okunamayan dosya ayrıştırılır. |
| Bölge seçme ve önizleme | Düzenleyici fotoğraf üzerinde serbest çizgiyi ve onaylanabilir alanı gösterir. Sonuç ayrıştırma önizlemesi sonraki aşamada eklenecek. |
| Koordinat dönüşümü ve maske | Görüntü işleme mantığı ekran dönüşümünden kaynak koordinatlarını hesaplar, seçimi doğrular ve maskeyi oluşturur. |
| Nesne ayrıştırma | Polygon Mask ve GrabCut aynı giriş ve sonuç sözleşmesine uyan iki ayrı yöntemdir. Kaynak fotoğraf ve seçim ortak girdilerdir. Sonuç maskeyi ve kullanılan yöntemi belirtir. |
| Çizim | V0.2'de çizgi verisini ve renkli veya siyah-beyaz modu yöneten ayrı bir özellik. Ayrıştırma sonucunu referans olarak kullanır. |
| Karşılaştırma ve puanlama | V0.3'te görüntü ön işleme ve ölçüm, V0.4'te ölçümlerin puana dönüştürülmesi. Arayüzden bağımsız geliştirilecek. |
| Yerel saklama | Kalıcı kayıt gerektiğinde dosya ve üst veri işlemleri arayüzden ayrılır. Depolama biçimi ve veritabanı seçimi bu aşamada açıktır. |

Planlanan akış fotoğraf seçimiyle başlar. Seçim, yönü düzeltilmiş kaynak koordinatlarına taşınır. Ayrıştırma yöntemi maskeyi ve önizlemeyi üretir.

## Koordinatlar ve maske

`ImageViewportTransform`, widget durumuna ve dosya erişimine ihtiyaç duymadan önizlemenin çizildiği dikdörtgeni hesaplar. Yerel görüntü alanıyla önizlemenin gerçek boyutlarına `applyBoxFit(BoxFit.contain, …)` ve `Alignment.center` uygulanır. Kaynak oranı, önizlemenin piksel yuvarlaması nedeniyle bu dikdörtgeni hesaplamak için kullanılmaz. Alan, dış panelin kenar boşlukları dahil edilmeden `RawImage` kutusundan alınır. Ekran konumları yerel mantıksal pikseldir. Cihaz piksel oranı dönüşüme girmez.

Çizim dikdörtgeni `(L, T, w, h)`, kaynak boyutu `(W, H)` olduğunda her eksen bağımsız çevrilir.

- Ekran → kaynak: `((x - L) / w × W, (y - T) / h × H)`.
- Kaynak → ekran: `(L + sx / W × w, T + sy / H × h)`.
- 4000 × 3000 kaynak ve 1600 × 1200 önizleme, 320 × 480 alanda `(0, 120, 320, 240)` dikdörtgenine çizilir. `(160, 240)` ekran noktası `(2000, 1500)` kaynak noktasına gider. `(80, 100)` kenar boşluğundadır.

Geometrik dönüşümler kapalı `[0, W] × [0, H]` aralığını kullanır. Sağ ve alt kenar sırasıyla `W` ve `H` değerlerine eşlenir. Bunlar piksel indeksi değildir. Piksel erişiminden önce `0 ≤ sx < W` ve `0 ≤ sy < H` doğrulanmalı, ardından `floor` uygulanmalıdır. Koordinatlar `double` olarak korunur. Fotoğraf dışı veya sonlu olmayan noktalar `null` döndürür. Sıfır, negatif veya sonlu olmayan boyutlar veya çöken bir çizim dikdörtgeni `ArgumentError` üretir. İleri ve geri dönüşüm testlerinde mutlak tolerans `1e-9` birimdir.

## Serbest alan seçimi

`PolygonSelection` yönü düzeltilmiş kaynak boyutunu ve değiştirilemez bir `List<Offset>` tutar. Noktalar `double` olarak kalır. Kapanış, son köşeyi ilk köşeye bağlayan örtük bir kenardır. Ardışık eş örnekler ve kapanışta tekrarlanan ilk nokta saklanmaz.

Düzenleyicide `Listener`, `RawImage` ve `CustomPainter` aynı yerel kutuyu kullanır. `ImageViewportTransform` dokunuşları kaynak noktalarına dönüştürür. Çizgi ve yarı saydam dolgu bu noktaların ekrana geri yansıtılmasıyla oluşturulur. Kenar boşluğunda başlayan hareket yok sayılır. Dışarı çıkış, ikinci parmak, pointer iptali veya yerleşim değişikliği aktif denemeyi iptal eder. Önceki geçerli çokgen korunur ve yeni görüntü alanına yeniden yansıtılır.

`SelectionStroke` ilk noktayı ve geçerli bitişi korur. Hareket örnekleri son kaydedilen noktadan en az 2 mantıksal piksel uzaktaysa eklenir. En çok 1024 nokta saklanır. Yeni bir nokta sınırı aşarsa deneme iptal edilir ve kullanıcıya mesaj gösterilir. Çizim sırasında yalnızca kaplama yeniden boyanır. Bu örnekleme ve nokta sınırı başlangıç değerleridir.

Parmak kalktığında kaynak sınırları, üç farklı köşe, en az 1 kaynak piksel karesi alan, kesişmeler ve kenar örtüşmeleri denetlenir. Shoelace hesabında sarım yönünden bağımsız mutlak alan kullanılır. Geometrik hesaplar uzun kaynak kenarına göre ölçeklenir. Kesişimde `1e-10` bağıl tolerans, kayan nokta farklarının yapay boşluklar oluşturmasını önler. Komşu kenarların yalnızca ortak uçta birleşmesi, doğrusal kenarların ise birbirinin üzerine dönmeden devam etmesi geçerlidir. Kenar çiftleri en kötü durumda O(n²) zamanda denetlenir. Bu işlem her harekette çalışmaz.

Onay, seçimi fotoğraf ekranına döndürür. Onay vermeden dönülürse önceki seçim korunur. Yeni fotoğraf başarılı biçimde yüklenince veya mevcut fotoğraf kaldırılınca ilişkili seçim temizlenir. Fotoğraf edinme iptali ve hatası mevcut seçimi etkilemez. Düzenleyici, geçiş animasyonu bitene kadar ayrı bir `ui.Image` tanıtıcısı kullanır. Seçim bellekte kalır.

### Sonraki aşamada maske

- OpenCV'ye aktarılacak piksel matrisi ve maske, burada kullanılan yönü düzeltilmiş kaynak uzayına hizalanmalı. Native kod çözücü EXIF'i uygulamıyorsa yön ve aynalama bir kez uygulanmalı. Uyguluyorsa aynı dönüşüm tekrarlanmamalı.
- Nihai maske, yönü düzeltilmiş kaynakla aynı en ve boydadır. Önizleme daha küçük çizilebilir. İşlem çözünürlüğü düşürülürse seçim aynı ölçekle dönüştürülür. Nihai etiket maskesi kaynak boyutuna en yakın komşu örneklemeyle taşınır ve kaynak piksellerle hizalanır.

## Yöntemler ve doğrulama

Polygon Mask, seçilen çokgenin içini ön plan olarak işaretler. GrabCut, seçimden türetilen başlangıç maskesiyle nesne sınırını iyileştirmeyi hedefler. Yöntemler ayrı ayrı seçilir ve Flutter widget'ı gerektirmeden test edilir. GrabCut hata verdiğinde veya geçerli sonuç üretemediğinde aynı seçimle Polygon Mask kullanılabilir. Önizleme hangi yöntemin sonuç ürettiğini gösterir. Kullanıcının iptali işleme hatası olarak değerlendirilmez.

CPU yoğun Dart işlerini ayrı bir isolate'ta yürütmek planlanıyor. Android'de OpenCV'yi Kotlin ile bağlamak ve Flutter'dan `MethodChannel` aracılığıyla çağırmak aday çözümdür. Native iş arka planda yürütülmeli. Paket boyutu, veri kopyalama, bellek, süre ve iOS'a uyarlama maliyeti küçük bir prototiple ölçülmeden bu yaklaşım seçilmeyecek. [Flutter platform kanalları](https://docs.flutter.dev/platform-integration/platform-channels)

EXIF köşeleri, kenar boşlukları ve dönüşüm sınırları sentetik testlerle, hesaplanan çizim dikdörtgeni ise `RawImage` piksel örnekleriyle doğrulandı. Maske hizası, yöntemlerin bağımsızlığı ve GrabCut hata yolu ileride test edilecek. Fiziksel Android cihazda fotoğraf alma kabulü ve EXIF önizlemesi için bekleyen kontroller [ilerleme belgesinde](PROGRESS.md) listelenir.
