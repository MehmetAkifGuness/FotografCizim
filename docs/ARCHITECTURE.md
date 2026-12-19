# Mimari

Fotoğraf alma ve önizleme `lib/features/photo_acquisition/`, görüntü geometrisi `lib/features/image_geometry/` ve serbest alan seçimi `lib/features/area_selection/` altında uygulanır. Polygon Mask ayrıştırması `lib/features/image_segmentation/` altında uygulanır. Dizinler ve arayüzler, ilgili özellik geliştirildiğinde ihtiyaç kadar eklenir.

## Fotoğraf alma ve önizleme

`PhotoAcquisitionService`, üç işlemi arayüzden ayırır: kamera, galeriden tekli seçim ve Android'de kayıp sonuç kurtarma. `ImagePickerPhotoService` gerçek platform işlemlerini yürütür. Ekran açılırken kurtarma denenir ve kurtarılan dosya normal seçimle aynı önizleme doğrulamasından geçer.

Önizleme, kaynak dosyadan Flutter kod çözücüsüyle üretilir. Uzun kenar en fazla 1600 piksele indirilir, kaynak dosya değiştirilmez ve en-boy oranı korunur. Geçersiz dosya veya iptal mevcut önizlemeyi kaldırmaz. Ekranda tutulan önizleme değiştirilirken serbest bırakılır. Kamera dosyası geçici önbellekte kalabilir. Kaldırma işlemi yalnızca ekran seçimini temizler.

`PhotoPreview.sourceSize`, Flutter `ImageDescriptor` tarafından bildirilen yönü düzeltilmiş kaynak boyutudur. Boyut bilgisi için kaynak çözünürlüğünde ek bir kare çözülmez. `previewSize`, ekranda kullanılacak `ui.Image` nesnesinin gerçek, yuvarlanmış boyutudur. Flutter test motorunda sentetik JPEG'lerle sekiz EXIF yönü ve etiketsiz görüntü; kaynak boyutu, önizleme boyutu ve köşe renkleri açısından doğrulandı. Kod çözücü yönü ve aynalamayı uygular, uygulama ikinci bir yön dönüşümü yapmaz. Kaynak dosyaya yazılmaz, özgün EXIF etiketi dosyada kalır.

## Sorumluluklar ve veri akışı

| Sorumluluk | Planlanan sınır |
| --- | --- |
| Fotoğraf alma | Kamera ve galeri erişimini platforma uyarlayan katman. İptal, izin reddi ve okunamayan dosya ayrıştırılır. |
| Bölge seçme ve önizleme | Düzenleyici, onaylanabilir serbest seçimi gösterir. Ayrı bir ekran, seçimin dışı şeffaf olan Polygon Mask sonucunu gösterir. |
| Koordinat dönüşümü ve maske | Görüntü işleme mantığı ekran dönüşümünden kaynak koordinatlarını hesaplar, seçimi doğrular ve maskeyi oluşturur. |
| Nesne ayrıştırma | Polygon Mask, doğrulanmış kaynak çokgeninden bir maske ve şeffaf önizleme üretir. GrabCut ayrı bir yöntem olarak planlanıyor. |
| Çizim | V0.2'de çizgi verisini ve renkli veya siyah-beyaz modu yöneten ayrı bir özellik. Ayrıştırma sonucunu referans olarak kullanır. |
| Karşılaştırma ve puanlama | V0.3'te görüntü ön işleme ve ölçüm, V0.4'te ölçümlerin puana dönüştürülmesi. Arayüzden bağımsız geliştirilecek. |
| Yerel saklama | Kalıcı kayıt gerektiğinde dosya ve üst veri işlemleri arayüzden ayrılır. Depolama biçimi ve veritabanı seçimi bu aşamada açıktır. |

Akış fotoğraf seçimiyle başlar. Seçim, yönü düzeltilmiş kaynak koordinatlarına taşınır. Polygon Mask kaynak boyutlu maskeyi ve ayrıştırılmış önizlemeyi üretir.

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

## Polygon Mask

`BinaryMask`, yönü düzeltilmiş kaynak görüntüyle aynı tam sayı en ve boya sahiptir. Tek kanallı, salt okunur `Uint8List` satır sırasındadır. Piksel indeksi `y * width + x`, veri uzunluğu `width * height`, arka plan `0` ve ön plan `255` değerindedir. Salt okunur görünüm tamponu kopyalamaz.

`PolygonMaskRasterizer` yalnızca çokgenin sınır kutusuna düşen satırları ve o satırlardaki etkin kenarları işler. Her `scanY = y + 0.5` için yatay kenarlar atlanır. Diğer kenarlar `minY ≤ scanY < maxY` kuralıyla kesişir. Sıralanmış kesişimler çiftler halinde doldurulur. Bir piksel `left ≤ x + 0.5 < right` ise ön plandadır. Doldurma sınırları `ceil(edge - 0.5)` ile piksel indeksine taşınır ve görüntü boyutuna sıkıştırılır. Ortak köşe, kesişim aralığının bir ucunda sayılır. İçbükey çokgenler ve iki sarım yönü desteklenir. Maskede kenar yumuşatma uygulanmaz.

`PolygonMaskProcessor`, kaynak boyutunu bellek ayırmadan önce denetler. Geçici sınır 32.000.000 pikseldir. Ön plansız kaynak maske hata üretir. Tamamı ön plan olan maske geçerlidir. `Isolate.run` işçisine sayısal boyutlar, çokgen noktaları ve aktarılabilir küçük önizleme baytları gönderilir. Tam boyutlu RGBA tamponu oluşturulmaz. Önizleme sonucu ve kaynak maskesi işçi tamamlandıktan sonra döner.

Hedef önizleme pikselinin merkezi kaynakta `floor((x + 0.5) * W / previewW)` ve `floor((y + 0.5) * H / previewH)` ile örneklenir. Eşit boyutlarda kaynak maske görünümü doğrudan kullanılır. İşçi, `rawRgba` önizleme tamponunda arka planın dört kanalını sıfırlar. Ön planın premultiplied renk ve alpha baytları olduğu gibi kalır. `PixelFormat.rgba8888` ile sonuç görüntüsü üretilir. Dama deseni ekranda ayrı çizilir. [Flutter görüntü bayt biçimleri](https://api.flutter.dev/flutter/dart-ui/ImageByteFormat.html)

Aynı anda bir ayırma işi çalışır. Sonuç ekranı kapatılırsa çalışan isolate baştan sona iptal edilmez. Geç dönen sonuç atılır ve görüntü tanıtıcısı serbest bırakılır. Fotoğrafın kaynak dosyası ve EXIF bilgisi korunur.

Polygon Mask nesneyi tanımaz ve çokgen içindeki arka planı kaldırmaz. Çok küçük kaynak seçimler önizleme örneklemesinde tamamen kaybolabilir. Çıktı yalnızca önizleme boyutundadır. Gelecekte OpenCV'ye verilecek piksel matrisi ve maske, aynı EXIF yönü düzeltilmiş kaynak uzayına hizalanmalı.

### Ön performans ölçümü

Windows 11 üzerinde Intel Core i5-12500H ile Flutter test motorunda ölçüldü. Tablodaki değerler milisaniye cinsinden yedi ölçümün medyanı. İlk iki çalıştırma ısınma için ayrıldı. Son sütun alpha maskelemesini ve sonuç `ui.Image` oluşturmayı içerir. Kaynak fotoğraf decode süresi, isolate başlatma ve tampon aktarımı ölçüme dahil değildir.

| Kaynak | Önizleme | Köşe | Maske (ms) | Yeniden örnekleme (ms) | Önizleme (ms) |
| --- | --- | ---: | ---: | ---: | ---: |
| 1280x720 | 1280x720 | 4 | 1.392 | 0.003 | 4.871 |
| 1280x720 | 1280x720 | 256 | 3.182 | 0.003 | 4.912 |
| 1920x1080 | 1600x900 | 4 | 0.979 | 2.945 | 8.153 |
| 1920x1080 | 1600x900 | 256 | 4.466 | 4.796 | 6.915 |
| 4000x3000 | 1600x1200 | 4 | 5.338 | 5.120 | 9.415 |
| 4000x3000 | 1600x1200 | 256 | 16.411 | 4.076 | 9.018 |

1280 × 720 örneklerinde önizleme kaynakla aynı boyutta olduğundan yeniden örnekleme tamponu oluşturulmadı. Bu tablo Android cihaz süresini temsil etmez.

Fiziksel Android 13 (2209116AG) telefonda ayrı debug paketinde, sentetik ve EXIF ile döndürülmüş tek JPEG ile iki farklı seçim ölçüldü. Son sütun alpha maskelemesi ve sonuç görüntüsü oluşturma sürelerinin toplamıdır. Bunlar tekil debug ölçümleridir.

| Kaynak | Önizleme | Köşe | Maske (ms) | Yeniden örnekleme (ms) | Önizleme (ms) |
| --- | --- | ---: | ---: | ---: | ---: |
| 1800x3200 | 900x1600 | 5 | 98.119 | 18.164 | 95.080 |
| 1800x3200 | 900x1600 | 4 | 10.779 | 79.345 | 77.762 |


## Yöntemler ve doğrulama

Polygon Mask, seçilen çokgenin içini ön plan olarak işaretler. GrabCut, seçimden türetilen başlangıç maskesiyle nesne sınırını iyileştirmeyi hedefler. Yöntemler ayrı ayrı seçilir ve Flutter widget'ı gerektirmeden test edilir. GrabCut hata verdiğinde veya geçerli sonuç üretemediğinde aynı seçimle Polygon Mask kullanılabilir. Önizleme hangi yöntemin sonuç ürettiğini gösterir. Kullanıcının iptali işleme hatası olarak değerlendirilmez.

Polygon Mask'in CPU yoğun aşamaları ayrı bir isolate'ta yürütülür. Android'de OpenCV'yi Kotlin ile bağlamak ve Flutter'dan `MethodChannel` aracılığıyla çağırmak aday çözümdür. Native iş arka planda yürütülmeli. Paket boyutu, veri kopyalama, bellek, süre ve iOS'a uyarlama maliyeti küçük bir prototiple ölçülmeden bu yaklaşım seçilmeyecek. [Flutter platform kanalları](https://docs.flutter.dev/platform-integration/platform-channels)

EXIF köşeleri, kenar boşlukları ve dönüşüm sınırları sentetik testlerle, hesaplanan çizim dikdörtgeni ise `RawImage` piksel örnekleriyle doğrulandı. Polygon Mask'in piksel ve EXIF hizası sentetik görüntülerle doğrulanır. GrabCut hata yolu ve yöntemlerin birlikte çalışması ileride test edilecek. Fiziksel Android cihazda fotoğraf alma kabulü ve EXIF önizlemesi için bekleyen kontroller [ilerleme belgesinde](PROGRESS.md) listelenir.
