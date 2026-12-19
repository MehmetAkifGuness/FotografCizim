# Fotoğraf Çizim

Fotoğraf Çizim, kullanıcıların referans görselleri çizdiği ve ileride çizimlerini karşılaştırarak yarışabileceği bir mobil oyun projesidir. İlk sürüm, kamera ve telefon galerisinden fotoğraf almayı, çevrimdışı çizim referansı seçmeyi ve görüntüde bir bölgeyi ayırmayı kapsar.

## Geliştirme durumu

Android'de fotoğraf alma, serbest alan seçimi, Polygon Mask önizlemesi, GrabCut ve fırçayla maske düzeltme bulunur. V0.1 emülatör kabulünde boş GrabCut maskesinden ve Android süreç kaybından kurtarma doğrulandı. Fiziksel cihaz kabulü bekliyor. Fotoğraflar cihazda kalır. Çizim araçları ve puanlama plan aşamasındadır.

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

## Hazır Görseller

Ana ekranda **Hazır Görseller** düğmesiyle V0.1'deki 200 özgün referansı açın. Kategori ve zorluk filtrelerini ad aramasıyla birlikte kullanabilirsiniz. Ayrıntıda **Görseli kullan** seçilen referansı ana önizlemeye aktarır. Alan seçimi, Polygon Mask ve GrabCut isteğe bağlıdır. Geri dönerek çıkarsanız mevcut fotoğraf ve çokgen korunur.

Mobil referanslar ve katalog depoda bulunur. Yeni bir klonda Flutter derlemesi için Python kurulumu gerekmez. Galeri bütünüyle çevrimdışı çalışır ve ek Android izni istemez.

### Yeni referans ekleme

1. Kalıcı ve benzersiz bir kimlik, Türkçe başlık, kategori, çizim zorluğu ve katman çizimini [üretici kaynaklarına](tools/dataset_generator/) ekleyin. [Veri seti üretim kurallarını](datasets/synthetic_v1/README.md) izleyin.
2. Üretici ortamında depo kökünden `python -B tools/dataset_generator/generate.py` çalıştırın. Ardından `python -B tools/dataset_generator/verify.py` ile yeni manifesti ve kaynak çıktıları doğrulayın. Yeni setin sayıları değişirse üretici doğrulayıcısını, mobil hazırlık betiğini, `ReferenceCatalog` ve ilgili test beklentilerini birlikte güncelleyin. Yeni varlık klasörü açarsanız `pubspec.yaml` kaydını da ekleyin.
3. `python -B scripts/prepare_reference_gallery.py` ile kataloğu ve mobil WebP kopyalarını üretin. `python -B scripts/prepare_reference_gallery.py --check` ile çıktıları tekrar yazmadan doğrulayın.
4. Değişen üretici kaynakları ile manifesti ve `assets/reference_gallery/` altındaki mobil çıktıları kaydedin. `flutter test` ve `flutter build apk --debug` çalıştırıp APK'daki referans listesini doğrulayın.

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

V0.1 fiziksel kabulünü telefonda elle gerçekleştirin. Standart debug APK `build/app/outputs/flutter-apk/app-debug.apk` konumundadır. Kimliği `com.example.fotograf_cizim` olan APK'yı telefonda açın. Android paket veya imza uyuşmazlığı bildirirse kurulumu durdurun ve mesajı kaydedin. Mevcut uygulamayı ve verilerini koruyun.

### Fotoğraf alma

1. Kamerayla kişisel bilgi içermeyen bir nesne çekin ve onaylayın. Önizlemeyi kontrol edin.
2. Galeriden farklı bir görsel seçin. Önizlemenin seçtiğiniz görseli gösterdiğini doğrulayın.
3. Önizleme açıkken kamerayı açın ve çekimi iptal edin.
4. Galeriyi açın ve seçim yapmadan dönün.
5. Her iki iptalden sonra önceki fotoğrafın yerinde kaldığını doğrulayın.
6. Yeni fotoğraf seçin. Önizleme değişmeli ve önceki alan seçimi sıfırlanmalı.
7. **Fotoğrafı kaldır** ile önizlemeyi temizleyin. Kaynağın galeride kaldığını kontrol edin.
8. Birer dikey ve yatay fotoğraf seçin. Kenarları ve yönü kontrol edin.
9. Yaklaşık 12 MP veya daha büyük bir fotoğraf seçin. Açılış süresini ve arayüzün yanıtını kaydedin.
10. Varsa EXIF yönü 2 olan aynalı ve 6 olan döndürülmüş örnekleri seçin. Belirgin bir işaretin doğru köşede olduğunu kontrol edin.
11. Kamera ve galeri düğmelerine ayrı ayrı art arda dokunun. Her seferinde tek bir seçici açılmalı.
12. Deneme öncesi ve sonrası kaynak dosyanın galerideki konumunu ve içeriğini kontrol edin. Mümkünse boyutunu ve SHA-256 özetini karşılaştırın.

### Gerçek fotoğraf kalitesi

Birer basit düz arka planlı, karmaşık arka planlı, arka planla benzer renkli, ince detaylı, gölgeli ve iç boşluklu nesne hazırlayın. Fotoğraflar arasında dikey, yatay ve yüksek çözünürlüklü örnekler olsun. Fotoğrafları cihazda tutun. Sonuçları `F01` gibi kimliklerle paylaşın.

1. Nesnenin çevresinde biraz arka plan kalacak şekilde alanı seçin ve onaylayın.
2. **Polygon Mask** sonucunu gözlemleyin. **GrabCut ile devam et** ile aynı alanı otomatik işleyin.
3. **Maskeyi düzelt** ile gereken yerleri işaretleyin ve uygulayın. Her uygulamayı ve sonucu ayrı kaydedin.
4. Her aşama için eksik nesneyi, fazla arka planı, ince detayları, seçim dışına taşmayı ve istenen sonuca ulaşılıp ulaşılmadığını yazın. Uygulanan manuel düzeltme sayısını kaydedin. Bu gözlemleri nitel olarak yazın. IoU için bağımsız referans maske gerekir.

### Manuel maske düzeltme

1. Yeşil ön plan ve kırmızı arka plan fırçalarını üç boyutta deneyin. Bir hareketi geri alın ve ileri alın. Geri aldıktan sonra yeni hareket çizerek ileri alma geçmişini kontrol edin.
2. İşaretleri temizleyip iptal edin. Önceki uygulanmış sonuç korunmalı. Tekrar açın, temizleyip uygulayın ve ilk GrabCut sonucuna dönüşü kontrol edin.
3. Birden fazla düzeltmeyi art arda uygulayın. Bir fırçayı çokgen dışından içine sürükleyin ve seçim dışına taşma olup olmadığını kontrol edin.
4. Tamamlanmış bir işaretten sonra ekranı döndürün. İşaretin fotoğraftaki yerini kontrol edin. Fotoğrafı değiştirip yeni alan seçin ve eski işaretlerin görünmediğini doğrulayın.
5. Geçerli GrabCut sonucundan sonra küçük bir seçimde görünür ön planı kırmızı fırçayla kapatıp uygulamayı deneyin. Yetersiz ön plan veya boş maske hatası oluşursa işaretlerin kaldığını ve iptal sonrasında son geçerli sonucun korunduğunu kontrol edin. Hata oluşmazsa bunu kaydedin.

Telefon modeli ve Android sürümüyle birlikte her kontrolü **başarılı**, **başarısız** veya **denenmedi** olarak kaydedin. Mümkünse önizleme için fotoğrafı onayladığınız anda, maske veya düzeltme için ilgili düğmeye dokunduğunuz anda kronometreyi başlatın. Sonuç görününce durdurup yaklaşık bekleme süresini yazın. Takılma, kapanma veya yanlış sonuçta aynı sorunu üreten adımları kaydedin. [V0.1 kabul durumu](docs/PROGRESS.md#v01-kabul-durumu).

[Proje bağlamı](docs/PROJECT_CONTEXT.md) · [Mimari](docs/ARCHITECTURE.md) · [Yol haritası](docs/ROADMAP.md) · [Kararlar](docs/DECISIONS.md) · [İlerleme](docs/PROGRESS.md) · [Geliştirme kuralları](AGENTS.md)
