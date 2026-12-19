# Geliştirme kuralları

1. Göreve başlamadan önce [README.md](README.md) ve [proje bağlamı](docs/PROJECT_CONTEXT.md), [mimari](docs/ARCHITECTURE.md), [yol haritası](docs/ROADMAP.md), [kararlar](docs/DECISIONS.md) ve [ilerleme](docs/PROGRESS.md) belgelerini oku.
2. Yalnızca verilen görevin kapsamında çalış.
3. Gereksiz bağımlılık ekleme.
4. Yeni mimari kararları gerekçelendir.
5. Ağır görüntü işleme işlerini arka planda yürüt, kullanıcı arayüzünün ana iş parçacığını bloke etme.
6. Hataları ve istisnaları yönet. Kullanıcıya ne olduğunu ve mümkünse nasıl devam edebileceğini bildir.
7. Test edilebilir kod yaz.
8. Dosya ve sınıf adlarında İngilizce kullan.
9. Kullanıcıya sunulan görev raporlarını Türkçe yaz.
10. Görev sonunda `flutter analyze` çalıştır.
11. Görev sonunda ilgili testleri çalıştır.
12. Test edilmemiş bir özelliği tamamlanmış gösterme.
13. Gizli bilgileri kaynak koda veya Git'e ekleme.
14. Mevcut kullanıcı değişikliklerini izinsiz silme.
15. Tamamlanan görevleri [PROGRESS.md](docs/PROGRESS.md) içinde kaydet.
16. Onaylanmış teknik kararları gerekçeleriyle [DECISIONS.md](docs/DECISIONS.md) içinde kaydet.
17. Açık talimat olmadan commit veya push yapma.
18. Kullanıcı fotoğraflarını test verisi olarak depoya ekleme. Testlerde sentetik veya ekipçe onaylanmış, lisansı uygun görseller kullan. Kişisel deneme görsellerini Git dışında tut. Yerel denemeler için dışlanan `local_photos/` ve `test/local_photos/` dizinleri kullanılabilir.

## Android cihaz güvenliği

- Fiziksel telefonlarda otomatik entegrasyon testi çalıştırma.
- Kullanıcı açıkça onaylamadan fiziksel cihaza APK yükleme.
- Kullanıcı açıkça onaylamadan `adb uninstall`, `pm clear` veya veri silen komutlar çalıştırma.
- Cihazı değiştiren ADB işlemlerinde hedefi `-s <cihaz-kimliği>` ile açıkça belirt.
- Mevcut uygulamaları izinsiz kaldırma.
- Kişisel veri içeren emülatörlerde test yapma.
- Uygulama kimliği ve test ortamı doğrulanmadan cihaz üzerinde test başlatma.
- Test amacıyla üretim uygulamasının kimliğini veya imzalama yapılandırmasını değiştirme.

Otomatik Android entegrasyon testleri için [README'deki izole emülatör çalışma akışını](README.md#android-entegrasyon-testi) ve `scripts/run_android_integration.ps1` çalıştırıcısını kullan.
