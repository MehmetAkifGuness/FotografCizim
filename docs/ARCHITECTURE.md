# Mimari

Fotoğraf alma ve önizleme `lib/features/photo_acquisition/`, görüntü geometrisi `lib/features/image_geometry/` ve serbest alan seçimi `lib/features/area_selection/` altında uygulanır. Polygon Mask ayrıştırması `lib/features/image_segmentation/` altında uygulanır. Dizinler ve arayüzler, ilgili özellik geliştirildiğinde ihtiyaç kadar eklenir.

## Fotoğraf alma ve önizleme

V0.1 kabulünde ayrı debug uygulaması, izole `Pixel_6` üzerinde sentetik bir JPEG ile sınandı. Android, dosya seçicisi açıkken arka plandaki uygulama sürecini `LOW_MEMORY` nedeniyle sonlandırdı. Uygulama etkinliğinin durumu kaydedilmişti. Seçimden sonra uygulama yeni PID ile açıldı ve fotoğraf önizlemesini gösterdi. Kaynak JPEG ile eklentinin kurtardığı kopyanın SHA-256 özetleri eşleşti. [V0.1 kabul durumu](PROGRESS.md#v01-kabul-durumu).

`PhotoAcquisitionService`, üç işlemi arayüzden ayırır: kamera, galeriden tekli seçim ve Android'de kayıp sonuç kurtarma. `ImagePickerPhotoService` gerçek platform işlemlerini yürütür. Ekran açılırken kurtarma denenir ve kurtarılan dosya normal seçimle aynı önizleme doğrulamasından geçer.

Önizleme, Flutter kod çözücüsünde `FilePhotoSource` için dosya tamponundan ve `AssetPhotoSource` için Flutter `AssetBundle` tamponundan üretilir. Uzun kenar en fazla 1600 piksele indirilir, kaynak dosya değiştirilmez ve en-boy oranı korunur. Geçersiz dosya veya iptal mevcut önizlemeyi kaldırmaz. Ekranda tutulan önizleme değiştirilirken serbest bırakılır. Kamera dosyası geçici önbellekte kalabilir. Kaldırma işlemi yalnızca ekran seçimini temizler.

`PhotoPreview.sourceSize`, Flutter `ImageDescriptor` tarafından bildirilen yönü düzeltilmiş kaynak boyutudur. Boyut bilgisi için kaynak çözünürlüğünde ek bir kare çözülmez. `previewSize`, ekranda kullanılacak `ui.Image` nesnesinin gerçek, yuvarlanmış boyutudur. Flutter test motorunda sentetik JPEG'lerle sekiz EXIF yönü ve etiketsiz görüntü; kaynak boyutu, önizleme boyutu ve köşe renkleri açısından doğrulandı. Kod çözücü yönü ve aynalamayı uygular, uygulama ikinci bir yön dönüşümü yapmaz. Kaynak dosyaya yazılmaz, özgün EXIF etiketi dosyada kalır.

## Sorumluluklar ve veri akışı

| Sorumluluk | Planlanan sınır |
| --- | --- |
| Fotoğraf alma | Kamera ve galeri erişimini platforma uyarlayan katman. İptal, izin reddi ve okunamayan dosya ayrıştırılır. |
| Hazır Görseller | Paket içindeki referansların kataloğunu, birleşik filtreleri ve seçilen varlığın ortak fotoğraf önizlemesine aktarılmasını yönetir. |
| Bölge seçme ve önizleme | Düzenleyici, onaylanabilir serbest seçimi gösterir. Ayrı bir ekran, seçimin dışı şeffaf olan Polygon Mask sonucunu gösterir. |
| Koordinat dönüşümü ve maske | Görüntü işleme mantığı ekran dönüşümünden kaynak koordinatlarını hesaplar, seçimi doğrular ve maskeyi oluşturur. |
| Nesne ayrıştırma | Polygon Mask kaynak seçimini korur. GrabCut Android OpenCV ile aynı seçim içindeki ön planı iyileştirmeyi dener. İkisi de kaynak boyutlu maske ve şeffaf önizleme üretir. |
| Çizim | V0.2'de çizgi verisini ve renkli veya siyah-beyaz modu yöneten ayrı bir özellik. Ayrıştırma sonucunu referans olarak kullanır. |
| Karşılaştırma ve puanlama | V0.3'te görüntü ön işleme ve ölçüm, V0.4'te ölçümlerin puana dönüştürülmesi. Arayüzden bağımsız geliştirilecek. |
| Yerel saklama | Kalıcı kayıt gerektiğinde dosya ve üst veri işlemleri arayüzden ayrılır. Depolama biçimi ve veritabanı seçimi bu aşamada açıktır. |

Akış fotoğraf seçimiyle başlar. Seçim, yönü düzeltilmiş kaynak koordinatlarına taşınır. Polygon Mask kaynak boyutlu maskeyi ve ayrıştırılmış önizlemeyi üretir.

## Sentetik görsel veri seti

`tools/dataset_generator/` kataloğu ve yerelde işlenen vektör katmanları, çizim referansı için sade zeminli bir WebP ve segmentasyon testi için aynı hedefi içeren kayıpsız bir WebP üretir. Yüksek çözünürlüklü hedef katmanı kaynak tuvaline Lanczos ile yerleştirilir. Son alfa değeri 128 ve üzerindeyse maske pikseli 255, öbür durumlarda 0 olur. Arka plan ve zemine düşen gölge ayrı katmanlarda bileştirilir. Kaynak boyutlu maske bu bileştirmeden önce hesaplanır.

Manifest çizim karmaşıklığı ile sahne kaynaklı segmentasyon zorluğunu ayrı saklar. Çizim seviyesi kontur ve parça yoğunluğunu, segmentasyon seviyesi arka plan rengi ve doku profilini gösterir. Her çizim seviyesindeki 10 ayrılmış tasarım, parametre ayarlaması dışındaki değerlendirmeler için işaretlenir. Mobil galeri için yalnız `references/` altındaki WebP dosyalarının bayt eşdeğeri kopyaları ve küçük bir katalog paketlenir. Veri setinin kaynak klasörleri, segmentasyon sahneleri, maskeler ve temas sayfaları uygulamanın varlık listesinin dışındadır. [Üretim, metadata ve maske sözleşmesi](../datasets/synthetic_v1/README.md).

## Hazır görsel galerisi

`ReferenceCatalog`, paket içindeki `catalog.json` dosyasını yedi alandan okur (`id`, `titleTr`, `category`, `difficulty`, `width`, `height`, `assetPath`). Kategori ve zorluk enum değerleridir. Yüklemede kimlikler, alanlar, doğru klasör, boyutlar ve `AssetManifest` üyeliği denetlenir. V1 kataloğunda 200 özgün kimlik ve seviye başına 50 kayıt bulunur. Arama, Türkçe noktalı ve noktasız i ile aksanlı harfleri arama için eşitler. Kategori, seviye ve ad koşulları birlikte uygulanır.

`ReferenceGalleryScreen`, açıldığında yalnız katalog verisini okur. İki sütunlu `SliverGrid` kartları ihtiyaç üzerine oluşturur. Küçük görsel genişliği kutunun boyutuna ve piksel yoğunluğuna göre hesaplanır ve en fazla 512 pikseldir. `BoxFit.contain` görselleri kırpılmadan gösterir. `ReferencePreviewScreen` yalnız açılan kaydı ortak 1600 piksel kuralıyla çözer ve kaynak piksel boyutunu katalogla karşılaştırır.

Önizleme varlık tamponunu geçici dosya açmadan okur. Kullanıcı onayında `ui.Image.clone()` ile ayrı bir görüntü tutamacı döner. Ayrıntı kapanırken kendi tutamacını bırakır ve ana ekran önceki görüntüyü serbest bırakıp alan seçimini sıfırlar. İptal halinde fotoğraf ve alan seçimi korunur. Yeni referansı alan seçimi olmadan kullanmak mümkündür. Aynı kaynak boyutu sözleşmesi, varlıkla yapılacak Polygon Mask ve GrabCut işlemlerinde de geçerlidir.

[Yeni referans ekleme ve doğrulama](../README.md#yeni-referans-ekleme).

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

Polygon Mask'in CPU yoğun aşamaları ayrı bir isolate'ta yürütülür. Android OpenCV prototipi ayrı bir Kotlin köprüsünde çalışır. Polygon Mask, yerel kütüphane yüklenemese de Flutter hattını kullanır.

EXIF köşeleri, kenar boşlukları ve dönüşüm sınırları sentetik testlerle, hesaplanan çizim dikdörtgeni ise `RawImage` piksel örnekleriyle doğrulandı. Flutter testleri iki yöntemin aynı fotoğraf ve seçimle kullanılabildiğini, GrabCut hatasında Polygon Mask'e geçişin kullanıcı eylemine bağlı olduğunu ve eski sonuçların atıldığını doğrular. Fiziksel kabul durumu [ilerleme belgesinde](PROGRESS.md) listelenir.

## GrabCut

- `SegmentationResult` gerçek yöntemi, EXIF yönü düzeltilmiş kaynak boyutunda satır sıralı ikili maskeyi ve önizleme boyutundaki şeffaf görüntüyü taşır. Kaynak maske en fazla 32 milyon piksel ve her piksel 0 veya 255'tir.
- GrabCut çalışma görüntüsü mevcut `PhotoPreview` piksellerinden hazırlanır. En-boy oranına göre yuvarlanan boyutlar fiilen kullanılır ve küçük görseller büyütülmez. Kaynak, önizleme ve çalışma boyutları ayrıdır. Geçici varsayılanlar 768 piksel uzun kenar ve 3 iterasyon. Üst sınırlar 1024 piksel ve 5 iterasyon, en az bir iterasyon gerekir.
- Kaynak çokgen mevcut Polygon Mask tarayıcısıyla işlenir. Maske piksel merkezlerinde nearest-neighbor ile çalışma boyutuna taşınır. Görünür iç pikseller `GC_PR_FGD` (3), dış veya tamamen şeffaf pikseller `GC_BGD` (0) olur. Her iki grupta en az beş örnek gerekir. Eşik OpenCV'nin beş bileşenli GMM başlatması için seçildi. [OpenCV 4.13.0 GrabCut kaynak kodu](https://github.com/opencv/opencv/blob/4.13.0/modules/imgproc/src/grabcut.cpp).
- `grabCutRgba` genişlik, yükseklik, straight RGBA, etiketler ve iterasyonu Android'e gönderir. Kotlin boyutları, uzunlukları, etiketleri, alpha kuralını ve örnek gruplarını bağımsız doğrular. Seri `TaskQueue` üzerinde RGBA → BGR dönüşümü yapılır ve `GC_INIT_WITH_MASK` her çağrıda iki yeni GMM modeliyle çalışır. Yanıt dört etiket ve native süreyi içerir. Tüm `Mat` kaynakları serbest bırakılır.
- Dart isolate'ları etiketleri ve son maskeyi işler. Etiket 1 veya 3, 255'e ve etiket 0 veya 2, 0'a çevrilir. Sonuç kaynak boyutuna nearest-neighbor ile taşınır ve Polygon Mask ile kesiştirilir. Boş ön plan hatadır. Seçim maskesi değişmediyse sonuç ekranı bunu bildirir. Ön plandaki orijinal önizleme RGBA ve alpha baytları korunur, diğer pikseller sıfırlanır.
- GrabCut isteği eşzamanlı çağrılara kapalıdır. Ekran kapanınca veya fotoğraf ve seçim değişince eski sonuç atılır. Başlamış native çağrı tamamlanana kadar devam eder. Başarısızlıkta mevcut seçimle Polygon Mask'i kullanıcı seçer.

### Kalite ve ölçüm

Onaylı `Pixel_6` emülatöründe Android 17 (API 37), x86_64 ve 16 KB sayfa boyutuyla beş OpenCV ve yedi GrabCut senaryosu geçti. JNI, OpenCV 4.13.0 sürümünü döndürdü. GrabCut bütün kalite örneklerinde seçim içinde kaldı. Native etiket testinde beş kesin arka plan ve üç kesin ön plan pikseli korundu. Tam ön plan, yetersiz örnek ve geçersiz girdi kontrollü hatalar verdi.

| Sentetik örnek | Polygon IoU | GrabCut IoU | IoU farkı | Polygon ön plan / yanlış / kayıp | GrabCut ön plan / yanlış / kayıp |
| --- | ---: | ---: | ---: | ---: | ---: |
| Düz nesne | 0,7143 | 1,0000 | +0,2857 | 672 / 192 / 0 | 480 / 0 / 0 |
| Geniş seçim | 0,2871 | 1,0000 | +0,7129 | 1672 / 1192 / 0 | 480 / 0 / 0 |
| Düzensiz şekil | 0,2207 | 1,0000 | +0,7793 | 1672 / 1303 / 0 | 369 / 0 / 0 |
| Benzer renkler | 0,2871 | 1,0000 | +0,7129 | 1672 / 1192 / 0 | 480 / 0 / 0 |
| EXIF 2 | 1,0000 | 1,0000 | 0,0000 | 128 / 0 / 0 | 128 / 0 / 0 |
| EXIF 6 | 1,0000 | 1,0000 | 0,0000 | 128 / 0 / 0 | 128 / 0 / 0 |

Yanlış, referansın dışında kalan ön planı gösterir. Kayıp, referans ön planının arka plan olarak işaretlenen pikselleridir. Benzer renkli örnek sabit ve birbirine çok yakın iki renkten oluşur. Bu sonuçlar doğal fotoğraf doğruluğuna genellenemez.

`GRABCUT_BENCHMARK_ONLY=true` ile derlenen ayrı test APK'sı önce 768 piksel ve 3 iterasyonu, ardından 512, 768 ve 1024 uzun kenarın 1, 3 ve 5 iterasyon kombinasyonlarını ölçer. Her kombinasyon için bir ısınma ve üç ölçüm hedeflenir. İşlem grupları üç dakikalık bütçe içinde başlatılır. Başlangıç maskesi, native GrabCut, kaynak boyutuna dönüş, önizleme, toplam ve IoU ayrı kaydedilir. [Güvenli emülatör prosedürü](../README.md#android-entegrasyon-testi).

Ölçüm, dört konuk işlemci ve yaklaşık 2 GiB konuk RAM ile çalışan x86_64 emülatöründe debug APK ile yapıldı. Bütün kombinasyonlarda aynı 1024 × 768 sentetik kaynak ve seçim kullanıldı. Varsayılan 768/3 ilk ölçüldü. Dokuz kombinasyonun her birinde bir ısınma ve üç ölçüm tamamlandı. Polygon Mask referans IoU'su 0,4091, 27 GrabCut ölçümünün IoU'su 1,0000.

Süreler milisaniye cinsinden minimum / medyan / maksimum sırasındadır. Native sütunu `Imgproc.grabCut` çağrısını ölçer. Toplam, piksel çıkarımı ve platform aktarımı dahil uçtan uca süredir.

| Uzun kenar | İterasyon | Başlangıç maskesi | Native | Kaynak maskesi | Önizleme | Toplam | IoU |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 512 | 1 | 29,4 / 35,9 / 59,3 | 235,7 / 255,0 / 260,8 | 23,6 / 73,6 / 110,6 | 70,4 / 88,5 / 99,7 | 559,4 / 636,2 / 683,4 | 1,0000 |
| 512 | 3 | 6,7 / 16,4 / 18,4 | 456,8 / 590,1 / 689,2 | 38,8 / 43,5 / 111,5 | 90,0 / 103,9 / 144,6 | 861,5 / 936,1 / 1.100,8 | 1,0000 |
| 512 | 5 | 10,4 / 13,8 / 14,0 | 880,4 / 959,0 / 960,9 | 24,6 / 26,6 / 30,0 | 69,2 / 75,1 / 103,3 | 1.124,9 / 1.241,6 / 1.263,0 | 1,0000 |
| 768 | 1 | 9,0 / 10,9 / 16,5 | 923,1 / 927,1 / 949,2 | 38,1 / 67,2 / 82,9 | 99,0 / 131,9 / 132,6 | 1.266,7 / 1.301,7 / 1.312,5 | 1,0000 |
| 768 | 3 | 22,0 / 33,7 / 60,4 | 1.706,8 / 1.968,3 / 2.311,3 | 46,4 / 87,2 / 90,2 | 85,8 / 94,5 / 97,4 | 2.102,3 / 2.399,0 / 2.698,0 | 1,0000 |
| 768 | 5 | 22,1 / 26,6 / 49,0 | 1.943,0 / 2.153,0 / 2.166,5 | 22,9 / 31,3 / 37,5 | 82,5 / 95,9 / 112,6 | 2.214,4 / 2.589,1 / 2.592,0 | 1,0000 |
| 1024 | 1 | 22,4 / 28,3 / 42,6 | 1.746,9 / 1.862,6 / 1.922,8 | 44,3 / 44,4 / 51,2 | 79,4 / 105,3 / 120,6 | 2.098,3 / 2.282,0 / 2.302,9 | 1,0000 |
| 1024 | 3 | 5,4 / 5,7 / 24,1 | 975,8 / 1.091,9 / 3.484,4 | 12,4 / 15,9 / 23,8 | 29,4 / 41,5 / 46,5 | 1.125,4 / 1.227,1 / 3.793,3 | 1,0000 |
| 1024 | 5 | 4,7 / 6,2 / 8,4 | 1.156,4 / 1.163,1 / 1.307,0 | 14,2 / 17,9 / 18,0 | 32,8 / 37,4 / 52,6 | 1.281,5 / 1.303,3 / 1.466,7 | 1,0000 |

512 pikselde iterasyonla medyan süre arttı. 1024 pikselde bu ilişki düzenli değildi. 1024/3'ün toplam süre aralığı 1125,4–3793,3 ms. Bu koşu, ayarların genel sıralamasını belirlemek için yeterli değil. En kısa medyan 512/1'de 636,2 ms. Varsayılan 768/3'ün medyanı 2399,0 ms. Tek sentetik görüntü ve emülatör ölçümüyle varsayılanı 768/3 olarak korumak önerilir.

#### Bellek

`adb dumpsys meminfo` ile test sürecinden yaklaşık iki ila üç saniyede bir PSS örneği alındı. İlk örnek sentetik fotoğraf ve Polygon Mask hazırlanıp ilk GrabCut çağrısı başlamadan alındı. Son üç örnek GrabCut matrisi tamamlandıktan sonra alındı. Değerler KiB cinsinden minimum / medyan / maksimum sırasındadır. [Android bellek ölçümü](https://developer.android.com/tools/dumpsys#meminfo).

| Aşama | Örnek | Toplam PSS | Native heap PSS |
| --- | ---: | ---: | ---: |
| Önce | 1 | 184.738 / 184.738 / 184.738 | 26.204 / 26.204 / 26.204 |
| İşlem sırasında | 27 | 194.818 / 231.349 / 371.501 | 29.520 / 55.780 / 205.872 |
| Sonra | 3 | 193.261 / 199.402 / 206.198 | 37.076 / 43.460 / 43.468 |

En yüksek **örneklenen** toplam PSS 1024/3 sırasında 371.501 KiB. Sürekli izleme yapılmadığından gerçek tepe bilinmiyor. Son üç örnekte toplam PSS 206.198 → 199.402 → 193.261 KiB, native heap PSS 43.460 → 43.468 → 37.076 KiB olarak düştü. İşlemler boyunca PSS dalgalandı. Bu kısa koşuda sürekli büyüme gözlenmedi. Native çağrı tamamlanmadan önce `Mat` nesneleri Kotlin `finally` bloklarında bırakılır. PSS düşüşü geçici tahsislerin azaldığıyla uyumludur. Uzun süreli sızıntı profili ve fiziksel ARM64 performansı açık.

### Manuel maske düzeltme

- Düzeltme ekranı orijinal fotoğrafı ve çokgeni gösterir. `ImageViewportTransform` ekran noktalarını EXIF yönü uygulanmış kaynak piksel uzayına taşır. Her hareket fırça türünü, noktaları ve kaynak yarıçapını değiştirilemez olarak saklar. Hareket başına 256 nokta, oturum başına 64 hareket ve geçmişte toplam 4096 nokta sınırı vardır. Bu sınırlar yarıçaplı çizgi parçalarının işlem yükünü ve geçmiş belleğini sınırlar. Geri alınan kayıtlar ileri alınana veya yeni hareketle silinene kadar bütçeye dahildir.
- Arka plan işçisi, tek dokunuşu disk ve ardışık noktaları fırça yarıçaplı kapsüller halinde çalışma pikseli merkezlerinde tarar. X ve Y örnekleme aralıklarını kaynak boyutuna göre ayrı hesaplar. Son geçerli hareket örtüşen çalışma pikselinin etiketini belirler. Çokgen dışı ve alpha değeri sıfır olan pikseller her zaman kesin arka plandır. Çalışma piksellerine ulaşmayan işaretler için arayüz geri bildirim verir.
- İlk geçerli otomatik GrabCut maskesi oturum boyunca sabit kalır. Sonuçtaki ön plan `GC_PR_FGD` (3), çokgen içindeki diğer görünür pikseller `GC_PR_BGD` (2) olur. İlk otomatik işlem başarısızsa başlangıç etiketi çokgenden türetilir. Fırçalar sırayla `GC_FGD` (1) veya `GC_BGD` (0) yazar. Örnek eşiği fırçalardan sonra denetlenir. Native taraf her istek için yeni modellerle `GC_INIT_WITH_MASK` kullanır. Kesin etiketler native çıkışta doğrulanır ve kaynak maskesi yeniden çokgenle kesiştirilir. Çalışma varsayılanı 768 piksel ve 3 iterasyondur.
- Geri alma, ileri alma ve temizleme hareket geçmişini düzenler. Uygulama ancak onayla sonuca geçer. Başarısız işlem son geçerli maskeyi ve düzenleme geçmişini korur. Kullanıcı yeniden deneyebilir, iptal edebilir veya Polygon Mask'e geçebilir. Yeni seçim veya fotoğraf oturumu geçersiz kılar. Gecikmiş yanıtın önizlemesi serbest bırakılır.
- Geçmişte 4096 noktanın iki 64 bit koordinatı 64 KiB sayısal veri eder. Nesne ve liste üstverileri bu hesaba dahil değildir. Sabit referans ve görüntü, fırça geçmişinin kopyalarıyla paylaşılır. Geri alma adımında maske veya RGBA kopyası ayrılmaz. Uygulama sırasında ek uygunluk tamponu ile çalışma boyutuna indirilen referansın her biri 1024² sınırında en fazla 1 MiB'dir. Kaynak boyutlu ikili maske mevcut çıktı temsili olarak korunur.

#### Manuel düzeltme kabul ölçümleri

İzole `Pixel_6` emülatöründe Android API 37, x86_64 ve 16 KiB sayfa boyutuyla debug APK üzerinden 18 entegrasyon senaryosu geçti. Test çalıştırıcısı kapanış adımıyla birlikte 19 başarı bildirdi. OpenCV 4.13.0 gerçek JNI üzerinden çalıştı. Çalıştırıcı iki koşuda da ayrı kopyadaki APK'nın kimliğini, debug niteliğini, AVD adını ve yeni test paketinin kullanılmamış olduğunu doğruladı. Her koşuda `namespace` ve `applicationId` aynı geçici kimliği kullandı.

| Sentetik örnek | IoU önce → sonra | Yanlış ön plan önce → sonra | Kayıp ön plan önce → sonra | Otomatik toplam (ms) | Fırça taraması (ms) | Düzeltme toplamı (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Kamufle olan eksik ön plan | 0,9243 → 0,9930 | 0 → 4 | 43 → 0 | 90,207 | 48,202 | 140,003 |
| Nesneyle aynı renkli arka plan | 0,9358 → 1,0000 | 36 → 0 | 0 → 0 | 70,816 | 0,104 | 53,733 |
| Çakışma, son hareket ön plan | 1,0000 → 0,9633 | 0 → 20 | 0 → 0 | 95,105 | 0,266 | 65,448 |
| Çakışma, son hareket arka plan | 1,0000 → 0,9394 | 0 → 20 | 0 → 13 | 95,105 | 0,226 | 78,039 |
| EXIF 2 fırça hizası | 1,0000 → 0,9913 | 0 → 0 | 0 → 5 | 74,111 | 5,155 | 69,066 |
| EXIF 6 fırça hizası | 1,0000 → 0,9913 | 0 → 0 | 0 → 5 | 72,306 | 0,119 | 64,761 |
| 1024 × 768 kaynak, 768/3, ısınma sonrası | 0,9749 → 0,9974 | 3408 → 340 | 0 → 0 | 2214,519 | 0,825 | 962,527 |

Çakışma ve EXIF örneklerinde işaretler doğru nesne maskesini kasıtlı olarak değiştirdi. Alçalan IoU, hedefe uygulanan kesin etiketlerin etkisini yansıtır. Çakışma testi seçimin dışından başlayıp sınırı geçen fırçanın dış piksellere etki etmediğini de doğruladı. İlk koşudaki dört renkli EXIF örneklerinde arka plan fırçasından sonra maske boş kaldı. İkinci koşu, arka plan payı olan asimetrik bir JPEG ile iki EXIF yönünde fırça hizasını ve kaynak baytlarını doğruladı. Fırça süresi toplam düzeltme süresinin içindedir. Isınma sonrası değer tek emülatör ölçümüdür. Fiziksel cihazda süre ve süreç belleği ölçümü bekliyor.

#### V0.1 stabilizasyonu

İzole `Pixel_6` emülatöründe aynı API 37, x86_64 ve 16 KiB çalışma ortamında 19 native entegrasyon senaryosu geçti. Çalıştırıcı kapanışla birlikte 20 başarı bildirdi. Yeni regresyonda tek renkli 64 × 48 kaynakta otomatik GrabCut `emptyResult` döndürdü. Ön plan fırçası, referans maske olmadan beklenen çalışma piksellerini ön plan yaptı ve çokgenin dışına taşmadı. Bu çalıştırmada fırça taraması 28,352 ms ve toplam düzeltme 296,645 ms sürdü.

İlk EXIF örnekleri aynı seçim ve fırçayla tekrar çalıştırıldı. EXIF 2 ve 6 için otomatik işlem maske üretti. Arka plan işareti uygulandığında iki örnek de kontrollü `emptyResult` verdi. Ayrı hizalama örnekleri geçti. 1024 × 768 kaynakta 768/3 ayarıyla otomatik işlem 2224,231 ms, ısınma sonrası fırça taraması 9,616 ms ve toplam düzeltme 2250,356 ms sürdü. Bunlar tek debug emülatör ölçümüdür. Fiziksel cihaz süreleri ve ardışık işlemlerde süreç belleği hakkında henüz ölçüm yoktur.

## Android OpenCV prototipi

- `OpenCvBridge.getStatus` Kotlin'de ilk istekte `OpenCVLoader.initLocal()` çağırır ve JNI üzerinden `Core.getVersionString()` sonucunu döndürür. Başlatma süresi mikrosaniye cinsindedir. Köprüde sürüm önbelleğe alındığında başlatma süresi sıfır gelir. Eksik kanal veya bulunamayan native kütüphane Dart'ta sürümsüz durum döndürür.
- `probeRgba`, `width`, `height` ve `rgbaBytes` alır. Satırlar yukarıdan aşağıya, pikseller soldan sağa ve kanallar straight RGBA sırasındadır. `Uint8List`, standart Flutter codec üzerinden `ByteArray` olarak taşınır. İki tarafta kenarlar 1–1600 aralığında ve bayt uzunluğu tam `width × height × 4` olmalıdır. Kotlin çarpımı geniş tamsayı ile doğrular.
- Girdi `CV_8UC4` Mat'e yazılır ve `COLOR_RGBA2BGR` ile dönüştürülür. Yanıt, boyutları, her piksel için bir 0 veya 255 bayt içeren satır sıralı maskeyi, 12 BGR köşe baytını (sol üst, sağ üst, sol alt, sağ alt) ve native süreleri taşır. Test maskesi kırmızı tonları seçen sabit bir OpenCV eşiğidir.
- `probeImage`, mevcut `PhotoPreview.image` örneğini `rawStraightRgba` olarak çıkarır. Mat ve maske önizleme piksel uzayında yer alır. EXIF yönü ve aynalama Flutter kod çözücüsünden gelir. Android dosyayı açmaz. 1600 piksel sınırı bu probe'a aittir. GrabCut, ayrı çalışma boyutu sınırını kullanır.
- `MainActivity` köprüyü Flutter engine'e bağlar ve engine temizliğinde handler'ı kaldırır. Android'de seri arka plan `TaskQueue` tüm native çağrıları sıraya alır. Dart, isolate başına tek görüntü isteğine izin verir. Bütün Mat'ler `finally` ile serbest bırakılır. İstemcinin beklemeyi bırakması, kabul edilen native çağrıyı iptal etmez. [Flutter platform kanalları](https://docs.flutter.dev/platform-integration/platform-channels).

Gradle bağımlılığı `org.opencv:opencv:4.13.0` olarak sabitlendi. OpenCV AAR minimum API 21 bildirir ve `arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86` dizinlerinde `libopencv_java4.so` ile `libc++_shared.so` içerir. POM, `kotlin-stdlib-jdk8:1.5.20` bildirir. Debug çalışma zamanında Gradle, `kotlin-stdlib-jdk8` ve `kotlin-stdlib-jdk7` için 1.8.20, `kotlin-stdlib` için 2.2.20 çözümledi. Araç zinciri AGP 8.11.1, Kotlin 2.2.20, Gradle 8.14, compile/target API 36, minimum API 24 ve NDK 28.2.13676358 kullanır. APK'da `assets/licenses/opencv/` altında OpenCV'nin Apache-2.0 lisansı, resmi Android SDK'nın üçüncü taraf bildirimleri ve AAR'daki C++ çalışma zamanı için LLVM lisansları bulunur. SDK bildirim dizini isteğe bağlı bileşenlerin bildirimlerini de içerir. [Maven Central](https://central.sonatype.com/artifact/org.opencv/opencv/4.13.0) · [OpenCV lisansı](https://opencv.org/License/) · [OpenCV 4.13.0 Android SDK](https://github.com/opencv/opencv/releases/tag/4.13.0) · [LLVM lisans kaynakları](https://android.googlesource.com/toolchain/llvm-project/+/d8003a456d14a3deb8054cdaa529ffbf02d9b262/).

### APK ve 16 KB sayfa hizası

Aynı debug derlemesinde APK 159.116.550 bayttan 272.615.268 bayta çıktı (+113.498.718 bayt, %71,33). İlk Gradle indirmesi Maven Central DNS hatasıyla durdu. Yeniden derlemede Maven Central SHA-256 değeriyle eşleşen resmi AAR geçici yerel Maven dizininden okundu.

APK'da `arm64-v8a`, `armeabi-v7a` ve `x86_64` bulunur. `zipalign -c -P 16 -v 4` doğrulaması başarılı. `llvm-readelf -lW` ile iki OpenCV native dosyasının bütün LOAD bölümleri iki 64 bit ABI'de `0x4000`, 32 bit `armeabi-v7a` için `0x1000` hizalı bulundu. AAR'daki 32 bit `x86` dosyaları da `0x1000` hizalı ve APK'da yer almıyor. APK'daki diğer 64 bit kütüphanelerin LOAD hizası `0x10000`. 16 KB sayfa kullanan bir Android çalışma zamanı bu görevde test edilmedi. [Android 16 KB sayfa gereksinimleri](https://developer.android.com/guide/practices/page-sizes).

### Fiziksel Android ölçümleri

Model 2209116AG, Android 13 (API 33), arm64-v8a, 4 KB sayfa. Ayrı uygulama kimliğiyle debug paketi kullanıldı. Üç çözünürlüğün her birinde üç ısınma ve on ölçüm yapıldı. JNI soğuk başlatma ilk çalıştırmada 16,442 ms, bellek örnekleri için yapılan ikinci çalıştırmada 39,911 ms sürdü. Önbellekteki sürüm için ilk çalıştırmadaki Dart kanal çağrısı medyan 0,968 ms (0,904–1,573).

Aşağıdaki değerler milisaniye cinsinden medyan (minimum–maksimum) olarak verildi.

| Boyut | Flutter piksel çıkarma | Kanal gidiş–dönüş | Kanal ek süresi | Mat + renk | Maske | Native toplam | Uçtan uca |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 512 × 384 | 7,09 (6,32–9,64) | 8,02 (3,91–43,85) | 5,63 (2,75–19,42) | 1,08 (0,44–23,65) | 0,48 (0,43–1,34) | 2,50 (1,16–24,43) | 15,09 (11,81–50,96) |
| 1024 × 768 | 24,17 (21,57–33,43) | 21,32 (19,29–60,05) | 13,06 (8,71–49,09) | 4,27 (2,66–17,30) | 1,75 (1,62–4,81) | 10,04 (5,66–19,83) | 47,84 (42,10–84,44) |
| 1600 × 1200 | 51,98 (47,45–57,61) | 45,05 (28,15–77,25) | 21,77 (16,97–44,38) | 11,68 (3,36–19,86) | 5,84 (4,06–14,00) | 19,79 (9,37–32,87) | 96,30 (75,76–134,45) |

Kanal gidiş–dönüş süresi native çalışmayı içerir. Kanal ek süresi, her örnekte native sürenin gidiş–dönüş süresinden çıkarılmasıyla hesaplandı ve kodlama, kuyruk ile aktarımın iki yönünü birlikte kapsar. Gidiş ve dönüş süreleri ayrı ayrı ölçülemedi. Mat ve renk sütunu RGBA Mat'e yazmayı ve BGR dönüşümünü, maske sütunu eşiklemeyi ölçer. Native toplam, köşe ve maske verisini okumayı ve Mat'lerin serbest bırakılmasını da içerir. Sonuçlar sentetik OpenCV prototipine aittir.

İkinci çalıştırmada ADB `dumpsys meminfo` ile debug test sürecinin PSS değeri OpenCV yüklenmeden önce 249.191 KiB (~243,4 MiB), üç boyuttaki işlemler tamamlandıktan sonra 351.769 KiB (~343,5 MiB) ölçüldü. Bu iki yaklaşık anlık örnek, Flutter test süreci ve Android bellek muhasebesini birlikte yansıtır. Ölçüm tepe bellek tüketimini veya OpenCV'ye özel tahsisleri ayırmaz.

## Android entegrasyon testi güvenliği

PowerShell çalıştırıcısı, ayrı test kopyasındaki `namespace`, `applicationId` ve varsa manifest paket adını aynı test kimliğine bağlar. `aapt dump badging` ile önceden derlenen APK'nın gerçek kimliğini ve debug niteliğini doğrular. Kontrol ve çalıştırma süresince APK yazmaya karşı kilitlenir. Emülatör seri numarası, Android emülatör özelliği, AVD adı, Android kullanıcı kimliği ve test paketinin kurulu olmaması ADB üzerinden okunur. Kullanıcı izole AVD onayını açıkça verir.

Varsayılan ön kontrol kurulum yapmaz. Açık `-Run` modu, doğrulanan APK'yı ve cihazı `flutter drive --use-application-binary` ile seçer. `--keep-app-running` Flutter'ın normal test kapanışında paketi kaldırmasını engeller. Kullanılmamış paket kimliği denetimi, yükleme hatasında Flutter'ın eski bir kurulumu kaldırarak yeniden deneme yoluna karşı koruma sağlar. Fiziksel telefonlar bu akışın dışında kalır. [Çalıştırma adımları](../README.md#android-entegrasyon-testi).

## Temiz kopyalarda APK boyutu

OpenCV öncesi `499f8d930fb7c426cf10e6b986093c563cc3d74a` ve sonrası `41f52abb5bab0dd5ba9bc6d2631ea95abfaedfd7` ayrı kaynak kopyalarından Flutter 3.41.3 ile derlendi. Debug için `flutter build apk --debug` kullanıldı. Release denemesinde yalnız `--target-platform android-arm64` verildiğinde OpenCV'nin ARM32 ve x86_64 kütüphaneleri de APK'ya girdi. ARM64 ölçümünde `flutter build apk --release --target-platform android-arm64 --split-per-abi` ve sonrasında `aapt dump badging` ile ABI kontrolü kullanıldı. Release derlemesi projedeki mevcut debug imzalama yapılandırmasıyla alındı. [Flutter APK derleme seçenekleri](https://docs.flutter.dev/deployment/android#build-an-apk).

APK dosyasının toplamı ZIP girdilerine ek olarak arşiv başlıkları, hizalama ve imza alanlarını da içerir. Aşağıdaki ZIP sütunu arşivdeki baytları, ham sütunu açılmış girdilerin baytlarını gösterir. Mağaza indirme boyutu ölçülmedi.

| APK | Dosya boyutu | ZIP girdileri | Ham girdiler | Arşiv ek yükü |
| --- | ---: | ---: | ---: | ---: |
| Debug önce | 145.251.647 | 145.188.766 | 186.750.525 | 62.881 |
| Debug sonra | 249.652.982 | 249.505.819 | 293.684.279 | 147.163 |
| ARM64 release önce | 15.383.772 | 15.336.263 | 15.893.638 | 47.509 |
| ARM64 release sonra | 40.744.231 | 40.688.286 | 41.389.233 | 55.945 |

Debug APK farkı 104.401.335 bayt (%71,88). ARM64 release farkı 25.360.459 bayt (%164,85). ARM64 release APK'larında yalnızca `arm64-v8a` doğrulandı. Farka `libopencv_java4.so` 23.972.544 bayt, `libc++_shared.so` 1.292.904 bayt ekledi. Release Flutter motoru ve Dart AOT dosyası her iki sürümde aynı boyutta.

Bileşen boyutları ZIP / ham bayt olarak gösterilmiştir.

| Bileşen | Debug önce | Debug sonra | ARM64 release önce | ARM64 release sonra |
| --- | ---: | ---: | ---: | ---: |
| Flutter motoru (`libflutter.so`) | 107.150.388 / 107.150.388 | 107.150.388 / 107.150.388 | 11.317.584 / 11.317.584 | 11.317.584 / 11.317.584 |
| Vulkan doğrulama katmanı | 15.254.624 / 15.254.624 | 15.254.624 / 15.254.624 | — | — |
| OpenCV (`libopencv_java4.so`) | — | 99.076.184 / 99.076.184 | — | 23.972.544 / 23.972.544 |
| C++ çalışma zamanı (`libc++_shared.so`) | — | 3.417.856 / 3.417.856 | — | 1.292.904 / 1.292.904 |
| Dart JIT kod ve anlık görüntüler | 18.678.897 / 53.710.971 | 18.678.900 / 53.710.947 | — | — |
| Dart AOT (`libapp.so`) | — | — | 3.474.352 / 3.474.352 | 3.474.352 / 3.474.352 |
| Android DEX kodu | 3.175.015 / 8.425.652 | 4.900.296 / 12.629.244 | 267.294 / 592.244 | 270.904 / 599.972 |
| Android lisans varlıkları | — | 91.018 / 221.981 | — | 82.626 / 221.981 |
| Diğer varlıklar | 834.830 / 2.047.758 | 834.944 / 2.047.954 | 230.618 / 404.810 | 230.711 / 405.004 |
| Kaynaklar ve üstveri | 95.012 / 161.132 | 101.609 / 175.101 | 46.415 / 104.648 | 46.661 / 104.892 |

ABI başına toplam native kütüphane boyutları ZIP / ham bayt olarak gösterilmiştir.

| ABI | Debug önce | Debug sonra | ARM64 release önce | ARM64 release sonra |
| --- | ---: | ---: | ---: | ---: |
| `arm64-v8a` | 52.417.952 / 52.417.952 | 77.683.400 / 77.683.400 | 14.791.936 / 14.791.936 | 40.057.384 / 40.057.384 |
| `armeabi-v7a` | 31.628.100 / 31.628.100 | 48.311.996 / 48.311.996 | — | — |
| `x86_64` | 38.358.960 / 38.358.960 | 98.903.656 / 98.903.656 | — | — |

Disk alanı ilk ABI ayırma denemesi sırasında doldu. Yalnızca geçici Flutter çalışma kopyalarının ürettiği çıktılar temizlendikten sonra iki release derlemesi sırayla tamamlandı.

### Maven çözümlemesi

Gradle `org.opencv:opencv:4.13.0` bağımlılığını standart `mavenCentral()` yapılandırmasıyla çözümledi. Hem temiz kaynak kopyasında hem mevcut çalışma ağacında standart debug derlemesi geçti. Maven Central'ın yayımladığı AAR SHA-256 değeri, Gradle önbelleğindeki AAR ile eşleşti. Bu doğrulamada önceki geçici yerel Maven dizini devreye alınmadı. Standart klonun bağımlılığı çözebilmesi için Maven Central erişimi veya daha önce doldurulmuş Gradle önbelleği gerekir. [OpenCV Maven Central kaydı](https://central.sonatype.com/artifact/org.opencv/opencv/4.13.0).
