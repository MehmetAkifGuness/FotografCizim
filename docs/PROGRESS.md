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
- Android test çalıştırıcısının 17 güvenlik senaryosu sahte komut çıktılarıyla PowerShell 7 ve Windows PowerShell 5.1'de doğrulandı. Geçici kopyada entegrasyon APK'sı derlendi ve `aapt` ile test kimliği, debug niteliği ve açılış etkinliği doğrulandı. Mevcut 89 Flutter testi geçti. Önceki altı OpenCV entegrasyon senaryosu mevcut. Bu doğrulamada fiziksel cihaz veya emülatörde test çalıştırılmadı.
- İki temiz kaynak kopyasında debug ve yalnız ARM64 içeren release APK'lar ölçüldü. ARM64 release APK boyutu 15.383.772 bayttan 40.744.231 bayta çıktı. Standart Gradle yapılandırması OpenCV 4.13.0'ı çözümledi. [Bileşen boyutları ve Maven doğrulaması](ARCHITECTURE.md#temiz-kopyalarda-apk-boyutu).
- GrabCut, Android OpenCV köprüsü ve mevcut Polygon Mask sonuç ekranıyla bütünleştirildi. Mevcut 89 Flutter testi korundu ve 21 yeni testle toplam 110 test geçti. Önceki 17 PowerShell güvenlik senaryosu iki PowerShell sürümünde geçti. Standart debug APK ve GrabCut entegrasyon testi hedefi derlendi. Ayrı test APK'sının geçici kimliği, debug niteliği ve açılış etkinliği `aapt` ile doğrulandı.
- Kullanıcı onaylı Pixel 6 emülatöründe beş OpenCV ve yedi GrabCut senaryosu geçti. OpenCV 4.13.0 JNI, x86_64 üzerinde 16 KB sayfalı ortamda çalıştı. Altı sentetik örnekte GrabCut IoU 1,0000, yanlış ve kayıp ön plan sayıları sıfırdı. [Kalite sonuçları](ARCHITECTURE.md#kalite-ve-ölçüm).
- Gerçek AVD adı yanıtında `OK` öncesinde boş bir satır geldiği için ilk güvenli ön kontrol kurulumu durdurdu. Çalıştırıcıya bu yanıt biçimi ve bir regresyon testi eklendi. AVD adı, seri ve paket kimliği denetimleri aynen uygulandı.
- Aynı izole emülatörde ayrı benchmark APK'sıyla dokuz kombinasyonun her birinde bir ısınma ve üç ölçüm tamamlandı. Varsayılan 768/3 için medyan toplam 2399,0 ms. İşlemler öncesinde, sırasında ve sonrasında yaklaşık PSS örnekleri alındı. 111 Flutter testi ve 18 güvenlik senaryosu geçti. [Süre ve bellek](ARCHITECTURE.md#kalite-ve-ölçüm).
- Manuel maske düzeltme, iki fırça, üç boyut ve hareket düzeyinde geri alma ile eklendi. 111 mevcut Flutter testi korundu ve 13 yeni testle toplam 124 test geçti. Statik analiz, 18 Android güvenlik senaryosu (PowerShell 5.1 ve 7) ve standart debug APK derlemesi başarılı.
- İlk izole Pixel 6 koşusunda 16 entegrasyon senaryosu geçti. İki EXIF hizalama örneğinde boş maske oluştu. Çevresinde arka plan payı bulunan asimetrik bir JPEG hazırlandı. Yeni geçici kimlikle yapılan ikinci onaylı koşuda 18 senaryonun tamamı geçti. Eksik ve fazla ön plan örneklerinde IoU yükseldi. Çakışma önceliği, çokgen sınırı, EXIF 2 ve 6 hizası ve kaynak JPEG baytları korundu. [IoU, süre ve bellek değerlendirmesi](ARCHITECTURE.md#manuel-düzeltme-kabul-ölçümleri).

## Mevcut görev

V0.1 kabulü, fotoğraf alma, çevrimdışı hazır görsel galerisi, alan seçimi, Polygon Mask, GrabCut ve manuel düzeltmeyi kapsar. GrabCut çalışma ayarı 768 piksel ve 3 iterasyon. [Fiziksel kabul adımları](../README.md#android-cihaz-kabul-kontrolü).

## Sentetik V1 veri seti

200 tasarım yedi kategori ve dört çizim seviyesi için kataloglandı. Her tasarımın sade çizim referansı, segmentasyon sahnesi ve kaynak katmanlarından türetilen ikili maskesi var. Pilot üretimde her seviyeden beş çizim ve tam üretimde dört temas sayfası incelendi. İtfaiye aracının merdiven bağlantıları ve ahtapotun kol ayrımları netleştirildi. Ayrılmış değerlendirme grubu her seviyeden 10 tasarım içeriyor. Yerel görsel çıktılar 37,68 MB, Git'te tutulan temas sayfaları toplam 0,71 MB. Bağımsız ikinci üretimde 606 dosyanın SHA-256 özeti eşleşti. Flutter statik analizi ve 124 Flutter testi başarılı. [Katalog, temas sayfaları ve doğrulama](../datasets/synthetic_v1/README.md).

## V0.1 hazır görsel galerisi

200 kaynak WebP, manifest boyutu, SHA-256 ve çözülmüş piksel boyutuyla doğrulandı. Her zorlukta 50 referans var. Katalogla birlikte mobil varlıklar 6.047.739 bayt. Kategori, zorluk ve Türkçe ad araması birlikte çalışır. Hazır görsel ana önizlemeye alındıktan sonra alan seçimi ve ayrıştırma isteğe bağlıdır.

Flutter 3.41.3 ile Windows test motorunda 412 × 850 mantıksal piksel ve 2× yoğunlukta galeri açma, hızlı kaydırma, filtreleme, art arda seçim, seri dokunuş ve tekrar açma denendi. Tek koşuda ilk görüntülerin gelmesi 863 ms, tekrar açma 213 ms, kategori 85 ms, zorluk 108 ms ve arama 193 ms sürdü. Bu süreler widget testindeki bekleme ve çizim adımlarını içerir. Flutter küçük görsel önbelleği ilk açılışta 3,40 MB, kaydırma ve filtreleme sonrasında 13,29 MB oldu. Ana ekrana dönüldüğünde önbellekte sıfır canlı küçük görsel izleyicisi kaldı. İptal, geciken çözme ve görsel değiştirme senaryolarında tam önizleme tutamaçları serbest bırakıldı.

Aynı Flutter sürümü ve üç Android ABI ile temiz paketleme çıktılarında standart debug APK 249.710.722 bayttan 255.790.802 bayta çıktı (+6.080.080 bayt, %2,43). APK içindeki 200 WebP ve katalog girdisi, kaynak mobil dosyalarla bayt düzeyinde eşleşti. Sıkıştırılmış galeri girdileri 6.010.271 bayt. Veri seti sahneleri, maskeler ve temas sayfaları APK dışında kaldı.

## V0.1 kabul durumu

| Alan | Başarılı | Başarısız | Denenmedi |
| --- | --- | --- | --- |
| Hazır Görseller | Katalog, filtreler, önizleme, iptal, seçim sıfırlama, kaynak bırakma, alan seçimi ve Polygon Mask Flutter testlerinde doğrulandı. | Son koşuda hata yok. | Android çalışma zamanı, hazır referansla gerçek JNI GrabCut, Android kare süreleri ve PSS. |
| Fiziksel telefonda fotoğraf alma | V0.1 sonucu bekleniyor. | V0.1 hata bildirimi yok. | Kamera çekimi ve onayı, galeri seçimi, iptaller, fotoğrafı koruma/değiştirme/kaldırma, dikey/yatay, büyük ve EXIF etiketli görseller, seri dokunuş ve kaynak dosya kontrolü. |
| Fiziksel telefonda gerçek fotoğraf kalitesi | Sonuç bekleniyor. | Hata bildirimi yok. | Altı fotoğraf kategorisinde aynı seçim üzerinden üç yöntemin değerlendirmesi. |
| Fiziksel telefonda manuel düzeltme | Sonuç bekleniyor. | Hata bildirimi yok. | Fırçalar, üç boyut, geçmiş, temizleme, iptal, yeniden uygulama, kenar, döndürme ve oturum sıfırlama. |
| Fiziksel telefonda kullanıcı bekleme süresi | Ölçüm bekleniyor. | Ölçüm yok. | Önizleme, Polygon Mask, otomatik GrabCut ve manuel düzeltme süreleri. |
| İzole Pixel 6 üzerinde native regresyon | Mevcut 18 senaryo ve boş otomatik maskeyi ön plan fırçasıyla kurtaran yeni senaryo geçti. | Önceki dört renkli EXIF 2 ve 6 örneklerinde arka plan düzeltmesi yeniden boş maske üretti. Bu, eski örneklerde gözlenen kontrollü algoritma sonucudur. | Fiziksel ARM64 16 KiB çalışma zamanı. |
| İzole Pixel 6 üzerinde süreç kaybı | Dosya seçici açıkken Android test uygulamasını `LOW_MEMORY` nedeniyle sonlandırdı. Sentetik JPEG seçildiğinde yeni süreçte önizleme açıldı. Kaynak JPEG'in önce/sonra özeti ve kurtarılan önbellek kopyasının SHA-256 özeti eşleşti. | Emülatörün System UI bileşeni başlangıçta bir kez yanıt vermedi. Bekleme sonrası senaryo tamamlandı. | Kamerayla süreç kaybı ve fiziksel telefon davranışı. |

Önceki Android 13 telefon denemelerinde kamera ve sistem seçicisi açılıp iptal edilebildi. Bu denemeler önceki sürüme aittir. Fiziksel ARM64 üzerinde 16 KiB sayfalı çalışma zamanı ayrıca bekliyor.

Galeri dahil V0.1 için 139 Flutter testi, statik analiz ve PowerShell 5.1 ile 7'de 18 Android güvenlik senaryosu geçti. Standart debug APK derlendi. `aapt` paket kimliğini `com.example.fotograf_cizim`, `apksigner` Android APK İmza Şeması v2 imzasını doğruladı. V0.1 fiziksel kabulü kullanıcı sonuçlarını bekliyor. [Emülatör ölçümleri](ARCHITECTURE.md#v01-stabilizasyonu).

## Bekleyen görevler

- Fiziksel Android cihazda fotoğraf çekip onaylama, galeriden güvenli bir görsel seçme, dikey/yatay ve büyük görseller, EXIF yönü ve aynalama, mevcut önizlemeyi koruyarak iptal, fotoğraf değiştirme/kaldırma ve seri dokunuşlar bekliyor. Süreç sonlandırma sonrası galeri kurtarması izole emülatörde doğrulandı. [Cihaz kabul adımları](../README.md#android-cihaz-kabul-kontrolü).
- Fiziksel cihazda GrabCut kabulü ve varsayılan çalışma boyutu ile iterasyonun farklı görüntülerde değerlendirilmesi.
- Fiziksel cihazda manuel maske düzeltme, ekran döndürme, dokunma ve gerçek fotoğraf performansı kabulü.
- OpenCV için 16 KB çalışma zamanı x86_64 emülatöründe doğrulandı. Fiziksel ARM64 doğrulaması ve yayın kimliği seçimi açık.

## Tespit edilen sorunlar

OneDrive altındaki önceki çalışma konumu Windows Denetimli Klasör Erişimi nedeniyle yazılamıyordu. Çalışma yeni proje konumunda doğrulandı. Bu Android akışı uygulama düzeyinde kamera veya medya izni istemediği için gerçek izin reddi testi uygulanmadı. İzin reddi ve kayıp veri sonucu sahte servisle test edildi. Kurulu `image_picker_android` 0.8.13+17 sürümünün tekli fotoğraf hata kodları servisle karşılaştırıldı. Kamera izni, kamera bulunamaması ve geçersiz görsel URI kodları karşılanıyor. `already_active` ve `no_activity` genel hata yoluna düşüyor.

İzole Pixel 6 emülatöründe (API 37) sentetik JPEG, sistem seçicisinde açıldı. Uygulama süreci seçici açıkken sonlandırıldı. Android, kaydedilmiş etkinlik durumu bulunmadığı için uygulamanın etkinliğini kaldırdı ve JPEG seçimi sonrasında uygulamayı yeniden başlatmadı. Tekrar denemesinde de düşük bellek nedeniyle süreç kaybedildi. Bu deneme gerçek seçim kurtarmasını doğrulamadı.

Android 13 telefonda geçici test APK'sının ilk kurulumu `INSTALL_FAILED_USER_RESTRICTED` ile reddedildi. Kullanıcının kurulum onayından sonra yeniden deneme başarılı oldu. Önceki kamera ve galeri kabul senaryoları bu denemede çalıştırılmadı.

## Android test olayı

İlk OpenCV testinde geçici Gradle `applicationId` kullanıldı ve `namespace` ana uygulama kimliğini taşıyordu. Flutter 3.41.3, APK henüz mevcut olmadığından test başında paketi Android manifestinden ve `namespace` değerinden çıkardı. Android cihaz başlatılırken yeni APK'nın geçici kimliği kullanıldı. Test kapanışı, başlangıçta saklanan paket nesnesine işlem uyguladı. Android paket kayıtları, bu aşamada önceden kurulu `com.example.fotograf_cizim` paketinin kaldırıldığını doğruladı. İkinci koşuda hazır APK'dan okunan geçici paket kaldırıldı. [Flutter 3.41.3 APK çözümleme kodu](https://github.com/flutter/flutter/blob/48c32af034/packages/flutter_tools/lib/src/android/application_package.dart) · [Test yaşam döngüsü](https://github.com/flutter/flutter/blob/48c32af034/packages/flutter_tools/lib/src/test/integration_test_device.dart).

Önceki uygulamaya özel verilerin kurtarıldığı doğrulanmadı. Bu görevde telefona APK kurulmadı ve cihaza müdahale edilmedi. Test akışı, [ayrı çalışma kopyası ve izole emülatör ön kontrolüne](../README.md#android-entegrasyon-testi) taşındı.

## Sonraki adım

Fiziksel fotoğraf kabulü, ARM64 performansı ve 16 KB ARM64 çalışma zamanı doğrulaması açık.
