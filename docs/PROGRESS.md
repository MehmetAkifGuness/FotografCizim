# İlerleme

## Tamamlanan görevler

- Windows üzerinde Flutter, Android araç zinciri ve fiziksel Android 13 cihaz doğrulandı.
- Android odaklı Flutter iskeleti oluşturuldu. Bağımlılıklar çözümlendi, statik analiz ve standart sayaç testi geçti. Debug APK telefona kuruldu ve başlangıç ekranı görüldü.
- Standart uygulama ve Git dışlama kuralları ilk committe kaydedildi.
- Fotoğraf alma ekranı için bağımlılık çözümleme, biçimlendirme, statik analiz, 16 otomatik test ve debug APK derlemesi tamamlandı.
- Debug APK Android 13 telefona kuruldu. Başlangıç ekranı, kamera ve sistem fotoğraf seçicisinin açılması ile her ikisinin iptalinden sonra ekrana dönüş doğrulandı. Kullanıcı bu denemeler dışında ek fiziksel cihaz doğrulaması bildirmedi.
- Kabul kontrolünde mevcut 16 test korundu. Eklenen sentetik JPEG testi, 3200 × 1800 piksel kaynak ve EXIF yönü 6 ile 900 × 1600 piksel önizlemeyi ve kaynak dosyanın değişmediğini doğruladı. Toplam 17 otomatik test geçti.
- Yönü düzeltilmiş kaynak boyutu, önizleme boyutu ve yerel çizim dikdörtgeni ayrıldı. Çift yönlü görüntü geometrisi, sekiz EXIF yönü, etiketsiz JPEG ve piksel karşılaştırmalı `RawImage` testi eklendi. Toplam 34 otomatik test geçti.
- Serbest alan seçimi, çokgen doğrulaması ve fotoğraf başına seçim durumu eklendi. 34 mevcut test korundu ve 21 yeni testle toplam 55 otomatik test geçti.
- Fiziksel Android 13 telefonda, ayrı debug uygulamasının önbelleğine yüklenen sentetik JPEG ile alan düzenleyicisi açıldı. Dokunuşlarla çizilen çokgen kapandı, yarı saydam dolgu ve onay doğrulandı. Düzenleyici yeniden açıldığında çizilen çokgen aynı piksel konumlarında görüntülendi.
- Polygon Mask için 55 mevcut test korundu ve 25 yeni testle toplam 80 otomatik test geçti. Windows ve Android ön performans ölçümleri [mimari belgede](ARCHITECTURE.md#ön-performans-ölçümü) kaydedildi.
- Android 13 telefonda ayrı debug paketi ve uygulama önbelleğindeki sentetik JPEG ile iki farklı alan seçilip ayrıştırıldı. Seçim içi renkler ve dışarıdaki dama gösterimi fiziksel ekranın piksel örnekleriyle doğrulandı. İkinci seçim sonucu değişti ve kaynak dosyanın baytları korundu.
- Resmi OpenCV 4.13.0 AAR'ı Android Kotlin köprüsüne bağlandı. Mevcut 80 test korundu ve dokuz yeni Dart testiyle toplam 89 test geçti. Debug APK oluşturuldu. [Bağımlılık, paket boyutu ve 16 KB hizalama](ARCHITECTURE.md#android-opencv-prototipi).
- Android 13 `arm64-v8a` telefonda geçici test paketiyle altı entegrasyon testi geçti. JNI 4.13.0 sürümünü, beklenen örnek maskeyi ve BGR köşelerini döndürdü. Native girdi denetimi, sentetik EXIF 2 ve 6, kaynak baytlarının korunması ve straight RGBA doğrulandı. Üç çözünürlükte [performans ölçümü](ARCHITECTURE.md#fiziksel-android-ölçümleri) alındı.

## Mevcut görev

Polygon Mask kaynak boyutlu ikili maske ve şeffaf ayrıştırma önizlemesi üretiyor. OpenCV köprüsü, mevcut akıştan bağımsız Android doğrulama prototipidir. Fotoğraf alma modülünün önceki fiziksel kabul kapsamı yalnızca açılış ve iptal denemeleriyle sınırlı.

## Bekleyen görevler

- Fiziksel Android cihazda fotoğraf çekip onaylama, galeriden güvenli bir görsel seçme, dikey/yatay ve büyük görseller, EXIF yönü ve aynalama, mevcut önizlemeyi koruyarak iptal, fotoğraf değiştirme/kaldırma ve seri dokunuşlar bekliyor. Fiziksel telefonda süreç sonlandırma sonrası kurtarma da bekliyor. [Cihaz kabul adımları](../README.md#android-cihaz-kabul-kontrolü).
- V0.1 için GrabCut ve yöntemler arası geri dönüş. Örnekleme, nokta ve maske boyutu sınırlarının farklı cihazlarda değerlendirilmesi.
- OpenCV'nin 16 KB sayfalı Android ortamında çalışma zamanını doğrulamak ve kalıcı uygulama kimliğini yayın öncesi seçmek.

## Tespit edilen sorunlar

OneDrive altındaki önceki çalışma konumu Windows Denetimli Klasör Erişimi nedeniyle yazılamıyordu. Çalışma yeni proje konumunda doğrulandı. Bu Android akışı uygulama düzeyinde kamera veya medya izni istemediği için gerçek izin reddi testi uygulanmadı. İzin reddi ve kayıp veri sonucu sahte servisle test edildi. Kurulu `image_picker_android` 0.8.13+17 sürümünün tekli fotoğraf hata kodları servisle karşılaştırıldı. Kamera izni, kamera bulunamaması ve geçersiz görsel URI kodları karşılanıyor. `already_active` ve `no_activity` genel hata yoluna düşüyor.

İzole Pixel 6 emülatöründe (API 37) sentetik JPEG, sistem seçicisinde açıldı. Uygulama süreci seçici açıkken sonlandırıldı. Android, kaydedilmiş etkinlik durumu bulunmadığı için uygulamanın etkinliğini kaldırdı ve JPEG seçimi sonrasında uygulamayı yeniden başlatmadı. Tekrar denemesinde de düşük bellek nedeniyle süreç kaybedildi. Bu deneme gerçek seçim kurtarmasını doğrulamadı.

Android 13 telefonda geçici test APK'sının ilk kurulumu `INSTALL_FAILED_USER_RESTRICTED` ile reddedildi. Kullanıcının kurulum onayından sonra yeniden deneme başarılı oldu. Önceki kamera ve galeri kabul senaryoları bu denemede çalıştırılmadı.

OpenCV doğrulamasında Flutter 3.41.3, APK'sı henüz üretilmemiş geçici çalışma kopyası için test kapanışında Android `namespace` değerini kullandı. Android paket kayıtları, ilk testin geçici APK ile çalıştığını ve kapanışta önceden kurulu ana `com.example.fotograf_cizim` paketini kaldırdığını gösterdi. İkinci çalıştırmanın kapanışında, APK dosyasından okunan geçici paket kaldırıldı. Fiziksel test adımlarına önceden debug APK üretme ve paket adını doğrulama eklendi.

## Sonraki adım

Fiziksel Android fotoğraf kabul kontrollerini tamamlamak. Sonraki ayrıştırma yönteminde aynı yönü düzeltilmiş kaynak piksel uzayını korumak.
