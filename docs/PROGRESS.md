# İlerleme

## Tamamlanan görevler

- Windows üzerinde Flutter, Android araç zinciri ve fiziksel Android 13 cihaz doğrulandı.
- Android odaklı Flutter iskeleti oluşturuldu. Bağımlılıklar çözümlendi, statik analiz ve standart sayaç testi geçti. Debug APK telefona kuruldu ve başlangıç ekranı görüldü.
- Standart uygulama ve Git dışlama kuralları ilk committe kaydedildi.
- Fotoğraf alma ekranı için bağımlılık çözümleme, biçimlendirme, statik analiz, 16 otomatik test ve debug APK derlemesi tamamlandı.
- Debug APK Android 13 telefona kuruldu. Başlangıç ekranı, kamera ve sistem fotoğraf seçicisinin açılması ile her ikisinin iptalinden sonra ekrana dönüş doğrulandı.

## Mevcut görev

Kamera ve galeri seçimi, fotoğraf önizleme, değiştirme ve kaldırma, hata yönetimi ve Android kayıp veri kurtarma eklendi. Standart sayaç ekranı bu akışla değiştirildi.

## Bekleyen görevler

- Fiziksel Android cihazda fotoğraf çekip onaylama, galeriden güvenli bir görsel seçme, dikey/yatay ve büyük görseller, EXIF yönü ve aynalama, mevcut önizlemeyi koruyarak iptal, fotoğraf değiştirme/kaldırma ve seri dokunuşlar bekliyor. Gerçek süreç sonlandırma da cihazda denenmedi. [Cihaz kabul adımları](../README.md#android-cihaz-kabul-kontrolü).
- V0.1 için serbest seçim, Polygon Mask, GrabCut ve ayrıştırma sonucu önizleme.
- OpenCV entegrasyon adayını cihazda doğrulamak, kalıcı uygulama kimliğini yayın öncesi seçmek.

## Tespit edilen sorunlar

OneDrive altındaki önceki çalışma konumu Windows Denetimli Klasör Erişimi nedeniyle yazılamıyordu. Çalışma yeni proje konumunda doğrulandı. Bu Android akışı uygulama düzeyinde kamera veya medya izni istemediği için gerçek izin reddi testi uygulanmadı. İzin reddi ve kayıp veri sonucu sahte servisle test edildi. OpenCV paketleme ve görüntü işleme performansı henüz ölçülmedi.

## Sonraki adım

Fiziksel Android kabul kontrollerini tamamlamak. Polygon Mask çalışmasından önce yönü düzeltilmiş kaynak piksel uzayını ve ekran koordinatlarıyla eşlemesini doğrulamak.
