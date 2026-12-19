# Fotoğraf Çizim

Fotoğraf Çizim, kullanıcıların referans görselleri çizdiği ve ileride çizimlerini karşılaştırarak yarışabileceği bir mobil oyun projesidir. İlk sürüm, kameradan veya galeriden alınan fotoğrafta bir bölge seçip ayrıştırmaya odaklanır.

## Geliştirme durumu

Android'de fotoğraf alma, serbest alan seçimi ve Polygon Mask önizlemesi kullanılabilir. Fotoğraflar cihazda kalır. Çizim araçları ve puanlama plan aşamasındadır.

- Flutter 3.41.3, Dart 3.11.1 ve `image_picker` 1.2.4 (Android API 24+)
- İlk hedef Android, iOS desteği ilerisi için değerlendirilecek
- Android araç zinciri için Android SDK ve JDK, proje yönetimi için Git
- Geçici Android uygulama kimliği `com.example.fotograf_cizim`. Yayın öncesinde kalıcı kimlik seçilecek.

## Kurulum ve çalıştırma

Flutter SDK ve Android araç zincirini hazırlayın. Android telefonu USB hata ayıklamasıyla bağlayın veya Android emülatörünü başlatın. Proje kökünde çalıştırın:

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

## Android cihaz kabul kontrolü

Android 13 telefonda uygulama, kamera ve sistem fotoğraf seçicisi açıldı. Kamera ve galeriden ayrı ayrı iptal edilip uygulamaya dönüldü. Kullanıcı ek fiziksel cihaz testi bildirmedi. Süreç sonlandırma sonrası seçim kurtarma da henüz doğrulanmadı. [Emülatör denemesi ve test durumu](docs/PROGRESS.md). Aşağıdaki kabul kontrolleri bekliyor.

- Kamerayla kişisel bilgi içermeyen bir nesneyi çekip önizlemenin açıldığını doğrulayın.
- Galeriden güvenli bir dikey, yatay ve büyük (örneğin 12 MP) test görseli seçin. Kenarların kırpılmadığını, yönün doğru göründüğünü ve uygulamanın yanıt verdiğini kontrol edin. Varsa aynalı EXIF örneğini de deneyin.
- Önizleme açıkken kamera ve galeriyi ayrı ayrı iptal edin. Önceki fotoğrafın yerinde kaldığını doğrulayın. Yeni fotoğrafla değiştirin ve **Fotoğrafı kaldır** ile temizleyin. Kaynak dosyanın galeride kaldığını kontrol edin.
- Fotoğraf alma düğmelerine art arda dokunun. Tek bir kamera veya seçici açılmalı.

[Proje bağlamı](docs/PROJECT_CONTEXT.md) · [Mimari](docs/ARCHITECTURE.md) · [Yol haritası](docs/ROADMAP.md) · [Kararlar](docs/DECISIONS.md) · [İlerleme](docs/PROGRESS.md) · [Geliştirme kuralları](AGENTS.md)
