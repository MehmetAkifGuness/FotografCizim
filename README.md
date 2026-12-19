# Fotoğraf Çizim

Fotoğraf Çizim, kullanıcıların referans görselleri çizdiği ve ileride çizimlerini karşılaştırarak yarışabileceği bir mobil oyun projesidir. İlk sürüm, kameradan veya galeriden alınan fotoğrafta bir bölge seçip ayrıştırmaya odaklanır.

## Geliştirme durumu

Android'de fotoğraf alma, serbest alan seçimi, Polygon Mask önizlemesi, GrabCut ve fırçayla maske düzeltme bulunur. Fiziksel cihaz kabulü bekliyor. Fotoğraflar cihazda kalır. Çizim araçları ve puanlama plan aşamasındadır.

- Flutter 3.41.3, Dart 3.11.1 ve `image_picker` 1.2.4 (Android API 24+)
- Android prototipi için Maven Central üzerinden OpenCV 4.13.0 (Apache-2.0)
- İlk hedef Android, iOS desteği ilerisi için değerlendirilecek
- Android araç zinciri için Android SDK ve JDK, proje yönetimi için Git
- Geçici Android uygulama kimliği `com.example.fotograf_cizim`. Yayın öncesinde kalıcı kimlik seçilecek.

## Kurulum ve çalıştırma

Flutter SDK ve Android araç zincirini hazırlayın. Yerel çalıştırma için Android emülatörünü kullanın. Fiziksel telefona APK kurmak için kullanıcı açıkça onay vermelidir. Proje kökünde çalıştırın:

```sh
flutter doctor -v
flutter pub get
flutter devices
flutter run -d <cihaz-kimliği>
```

Cihaz kimliğini `flutter devices` çıktısından alın. Debug APK için `flutter build apk --debug` çalıştırın.

## Kontroller

```sh
flutter analyze
flutter test
```

## Polygon Mask

Fotoğrafı açtıktan sonra **Alan Seç** ile bir çokgen çizin ve onaylayın. **Alanı Ayır** seçimin dışını şeffaf gösterir. Yöntem nesneyi otomatik tanımaz. Seçim içindeki arka plan, fotoğrafın diğer pikselleriyle birlikte korunur.

Kaynak maske en fazla 32 milyon piksel için üretilir. Ayrıştırma sonucu, önizleme boyutunda ve dama deseninin üzerinde gösterilir. Tam çözünürlüklü PNG dışa aktarma bu sürümde yoktur. [Piksel kuralları, performans ve sınırlamalar](docs/ARCHITECTURE.md#polygon-mask).

## GrabCut

Alanı onayladıktan sonra **GrabCut** ile seçim içindeki nesne sınırlarını iyileştirmeyi deneyin. Sonuç ekranı kullanılan yöntemi gösterir. Aynı fotoğraf ve seçimle diğer yönteme geçebilir veya geri dönüp seçimi düzenleyebilirsiniz. GrabCut sonuç üretemezse ekranda hata ve **Polygon Mask ile devam et** seçeneği gösterilir.

GrabCut için geçici varsayılanlar 768 piksel uzun kenar ve 3 iterasyondur. Piksel ve renk benzerliği sonucu etkiler. [Maske kuralları ve sentetik doğrulama](docs/ARCHITECTURE.md#grabcut).

**Maskeyi düzelt** ile orijinal fotoğraf üzerinde yeşil fırçayla nesneye piksel ekleyin veya kırmızı fırçayla arka planı işaretleyin. Üç fırça boyutu, geri alma, ileri alma ve temizleme seçenekleri bulunur. **Düzeltmeyi uygula** işlemi başlatır. Bütün işaretleri temizleyip uygularsanız ilk GrabCut sonucuna dönersiniz. [Manuel düzeltme ve ölçümler](docs/ARCHITECTURE.md#manuel-maske-düzeltme).

İzole `Pixel_6` emülatöründe 18 Android entegrasyon senaryosu geçti. İki sentetik maske hatasında IoU sırasıyla 0,9243'ten 0,9930'a ve 0,9358'den 1,0000'a yükseldi. [Kabul ölçümleri](docs/ARCHITECTURE.md#manuel-düzeltme-kabul-ölçümleri).

## Android OpenCV prototipi

Kotlin köprüsü gerçek JNI sürümünü ve sentetik RGBA verisinin renk, EXIF ve maske sonuçlarını doğrular. Uygulamanın Polygon Mask akışı bu köprüye bağlı değildir. [Veri sözleşmesi, lisanslar, APK ve ölçümler](docs/ARCHITECTURE.md#android-opencv-prototipi).

OpenCV'nin debug ve ARM64 release APK boyutlarına etkisi ayrı kaynak kopyalarından ölçüldü. [APK karşılaştırması](docs/ARCHITECTURE.md#temiz-kopyalarda-apk-boyutu).

## Android entegrasyon testi

Otomatik Android testleri, kullanıcının kişisel veri içermediğini onayladığı ayrı bir emülatörde çalışır. [Olay analizi](docs/PROGRESS.md#android-test-olayı).

1. Ayrı bir Git çalışma kopyası hazırlayın. Yalnızca o kopyadaki `android/app/build.gradle.kts` içinde `namespace` ve `applicationId` değerlerini aynı, kullanılmamış test kimliğine ayarlayın (örneğin `com.example.fotograf_cizim.integrationtest`). O kopyanın `AndroidManifest.xml` dosyasında `.MainActivity` adını `com.example.fotograf_cizim.MainActivity` olarak tam belirtin.
2. Test kopyasında `flutter build apk --debug --target integration_test/opencv_bridge_test.dart` çalıştırın. Bu hedef OpenCV köprüsünü, otomatik GrabCut'ı ve manuel fırça kabul senaryolarını sınar. İsteğe bağlı OpenCV süre ölçümü için derleme komutuna `--dart-define=OPENCV_BENCHMARK=true` ekleyin.
3. Ana çalışma kopyasında aşağıdaki komutla ön kontrolü çalıştırın. SDK otomatik bulunmuyorsa `-AndroidSdk` ile yolunu belirtin.

```powershell
$testOptions = @{
    DeviceId = 'emulator-5554'
    ExpectedAvd = 'FotografCizim_Test'
    TestProject = 'C:\Projects\fotografCizim-test'
    TestApplicationId = 'com.example.fotograf_cizim.integrationtest'
    ConfirmIsolatedEmulator = $true
}
.\scripts\run_android_integration.ps1 @testOptions
```

Ön kontrol başarılı olduğunda aynı komutu açıkça `-Run` ile çalıştırabilirsiniz. Çalıştırıcı doğruladığı APK'yı `flutter drive` komutuna verir ve test paketini emülatörde bırakır. Sonraki koşu için kullanılmamış bir test kimliği veya ayrı bir test emülatörü gerekir. Çalıştırıcının sahte komut çıktılarıyla testleri `powershell -File scripts/tests/run_android_integration_test.ps1` ile çalışır.

## Android cihaz kabul kontrolü

Android 13 telefonda uygulama, kamera ve sistem fotoğraf seçicisi açıldı. Kamera ve galeriden ayrı ayrı iptal edilip uygulamaya dönüldü. Kullanıcı ek fiziksel cihaz testi bildirmedi. Süreç sonlandırma sonrası seçim kurtarma da henüz doğrulanmadı. [Emülatör denemesi ve test durumu](docs/PROGRESS.md). Aşağıdaki kabul kontrolleri bekliyor.

- Kamerayla kişisel bilgi içermeyen bir nesneyi çekip önizlemenin açıldığını doğrulayın.
- Galeriden güvenli bir dikey, yatay ve büyük (örneğin 12 MP) test görseli seçin. Kenarların kırpılmadığını, yönün doğru göründüğünü ve uygulamanın yanıt verdiğini kontrol edin. Varsa aynalı EXIF örneğini de deneyin.
- Önizleme açıkken kamera ve galeriyi ayrı ayrı iptal edin. Önceki fotoğrafın yerinde kaldığını doğrulayın. Yeni fotoğrafla değiştirin ve **Fotoğrafı kaldır** ile temizleyin. Kaynak dosyanın galeride kaldığını kontrol edin.
- Fotoğraf alma düğmelerine art arda dokunun. Tek bir kamera veya seçici açılmalı.
- Fiziksel cihazda GrabCut sonucunu iki fırçayla düzeltin. Seçim sınırını, cihaz döndürülünce işaretlerin yerini, geri alma ve ileri almayı, temizleyip ilk sonuca dönmeyi ve iptalde uygulanmış maskenin korunmasını kontrol edin.

[Proje bağlamı](docs/PROJECT_CONTEXT.md) · [Mimari](docs/ARCHITECTURE.md) · [Yol haritası](docs/ROADMAP.md) · [Kararlar](docs/DECISIONS.md) · [İlerleme](docs/PROGRESS.md) · [Geliştirme kuralları](AGENTS.md)
