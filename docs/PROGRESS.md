# İlerleme

## Tamamlanan görevler

- Windows üzerinde Flutter, Android araç zinciri ve fiziksel Android 13 cihaz doğrulandı.
- Android odaklı Flutter iskeleti oluşturuldu. Bağımlılıklar çözümlendi, statik analiz ve standart sayaç testi geçti. Debug APK telefona kuruldu ve başlangıç ekranı görüldü.
- Standart uygulama ve Git dışlama kuralları ilk committe kaydedildi.
- Fotoğraf alma ekranı için bağımlılık çözümleme, biçimlendirme, statik analiz, 16 otomatik test ve debug APK derlemesi tamamlandı.
- Debug APK Android 13 telefona kuruldu. Başlangıç ekranı, kamera ve sistem fotoğraf seçicisinin açılması ile her ikisinin iptalinden sonra ekrana dönüş doğrulandı. Kullanıcı bu denemeler dışında ek fiziksel cihaz doğrulaması bildirmedi.
- Kabul kontrolünde mevcut 16 test korundu. Eklenen sentetik JPEG testi, 3200 × 1800 piksel kaynak ve EXIF yönü 6 ile 900 × 1600 piksel önizlemeyi ve kaynak dosyanın değişmediğini doğruladı. Toplam 17 otomatik test geçti.
- Yönü düzeltilmiş kaynak boyutu, önizleme boyutu ve yerel çizim dikdörtgeni ayrıldı. Çift yönlü görüntü geometrisi, sekiz EXIF yönü, etiketsiz JPEG ve piksel karşılaştırmalı `RawImage` testi eklendi. Toplam 34 otomatik test geçti.

## Mevcut görev

Görüntü geometrisi altyapısı tamamlandı. Fotoğraf alma modülünün fiziksel cihaz kabulü, yalnızca açılış ve iptal denemeleriyle sınırlı.

## Bekleyen görevler

- Fiziksel Android cihazda fotoğraf çekip onaylama, galeriden güvenli bir görsel seçme, dikey/yatay ve büyük görseller, EXIF yönü ve aynalama, mevcut önizlemeyi koruyarak iptal, fotoğraf değiştirme/kaldırma ve seri dokunuşlar bekliyor. Fiziksel telefonda süreç sonlandırma sonrası kurtarma da bekliyor. [Cihaz kabul adımları](../README.md#android-cihaz-kabul-kontrolü).
- V0.1 için serbest seçim, Polygon Mask, GrabCut ve ayrıştırma sonucu önizleme.
- OpenCV entegrasyon adayını cihazda doğrulamak, kalıcı uygulama kimliğini yayın öncesi seçmek.

## Tespit edilen sorunlar

OneDrive altındaki önceki çalışma konumu Windows Denetimli Klasör Erişimi nedeniyle yazılamıyordu. Çalışma yeni proje konumunda doğrulandı. Bu Android akışı uygulama düzeyinde kamera veya medya izni istemediği için gerçek izin reddi testi uygulanmadı. İzin reddi ve kayıp veri sonucu sahte servisle test edildi. Kurulu `image_picker_android` 0.8.13+17 sürümünün tekli fotoğraf hata kodları servisle karşılaştırıldı. Kamera izni, kamera bulunamaması ve geçersiz görsel URI kodları karşılanıyor. `already_active` ve `no_activity` genel hata yoluna düşüyor. OpenCV paketleme ve görüntü işleme performansı henüz ölçülmedi.

İzole Pixel 6 emülatöründe (API 37) sentetik JPEG, sistem seçicisinde açıldı. Uygulama süreci seçici açıkken sonlandırıldı. Android, kaydedilmiş etkinlik durumu bulunmadığı için uygulamanın etkinliğini kaldırdı ve JPEG seçimi sonrasında uygulamayı yeniden başlatmadı. Tekrar denemesinde de düşük bellek nedeniyle süreç kaybedildi. Bu deneme gerçek seçim kurtarmasını doğrulamadı.

## Sonraki adım

Fiziksel Android kabul kontrollerini tamamlamak. Sonraki görevde serbest alan seçimini doğrulanmış görüntü geometrisiyle kaynak uzayına bağlamak. Polygon Mask veya GrabCut geliştirilirken kaynak ve maske yönünü aynı piksel uzayında doğrulamak.
