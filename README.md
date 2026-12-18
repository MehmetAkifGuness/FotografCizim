# Fotoğraf Çizim

Fotoğraf Çizim, kullanıcıların referans görselleri çizdiği ve ileride çizimlerini karşılaştırarak yarışabileceği bir mobil oyun projesidir. İlk sürüm, kameradan veya galeriden alınan fotoğrafta bir bölge seçip ayrıştırmaya odaklanır.

## Geliştirme durumu

Android proje iskeleti hazırdır. Standart Flutter sayaç ekranı Android 13 cihazda doğrulandı. Fotoğraf alma, nesne ayrıştırma, çizim araçları ve puanlama plan aşamasındadır.

- Flutter 3.41.3 ve Dart 3.11.1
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

[Proje bağlamı](docs/PROJECT_CONTEXT.md) · [Mimari](docs/ARCHITECTURE.md) · [Yol haritası](docs/ROADMAP.md) · [Kararlar](docs/DECISIONS.md) · [İlerleme](docs/PROGRESS.md) · [Geliştirme kuralları](AGENTS.md)
