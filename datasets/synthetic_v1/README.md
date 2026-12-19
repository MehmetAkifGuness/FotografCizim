# Sentetik görsel veri seti V1

Bu set çizim referansı ve görüntü işleme doğruluk deneyi için 200 özgün vektör çizimi içerir. Her çizimin adı, kategorisi ve çizim seviyesi önceden [katalogda](../../tools/dataset_generator/catalog.txt) belirlendi. Katmanlar [tasarım dosyalarında](../../tools/dataset_generator/art/) elle tanımlandı. [200 Türkçe başlık](titles.md) ve [manifest](manifest.json) dosya kimlikleriyle eşleşir.

## Üretim ve doğrulama

Python 3.13 ve Pillow 12.1.1 ile depo kökünden çalıştırın. Bu doğrulamada Pillow'un libwebp 1.6.0 derlemesi kullanıldı.

```powershell
python -m pip install -r tools/dataset_generator/requirements.txt
python -B tools/dataset_generator/generate.py --pilot --output .dart_tool/synthetic_v1_pilot
python -B tools/dataset_generator/verify.py --pilot --output .dart_tool/synthetic_v1_pilot
python -B tools/dataset_generator/generate.py
python -B tools/dataset_generator/verify.py --reproduce
```

Pillow zaten kuruluysa ilk komutu atlayın. Pilot her seviyeden 5 örnek üretir. Tam üretim ve doğrulama aynı hedefi kullanır. Ayrı konum için iki komuta da aynı `--output` yolunu verin. `--reproduce` ayrı bir geçici dizinde yeniden üretir ve varlıkların, temas sayfalarının, başlık dizininin ve manifestin SHA-256 özetlerini karşılaştırır. Piksel ve dosya baytı doğrulamasında manifestteki Pillow ve libwebp sürümlerini kullanın.

Çizim dosyalarında `@id` bir tasarımı başlatır. Noktalı virgülle ayrılan işlemler sırayla katmanları boyar. `e` elips, `r` yuvarlatılabilir dikdörtgen, `p` çokgen, `v` uçları sivrilen yaprak ve `s` radyal yaprak veya taç yaprak dizisi çizer. Büyük harfli `M L Q C Z` komutları el yapımı yol konturlarını tanımlar. Palet harfinin ardından `!` gelirse kontur çizilmez. `renk/genişlik` yalnız çizgi çizer. `x` altındaki hedef katmanı saydamlaştırır.

## Dosyalar ve maske sözleşmesi

| Çıktı | Biçim ve kullanım |
| --- | --- |
| `references/<seviye>/` | Sade zemin üzerinde RGB WebP, kalite 88. Çizim referansı için sıkıştırılmış çıktı. |
| `scenes/<seviye>/` | Kayıpsız RGB WebP. Aynı hedef katmanı aynı kaynak konumunda kullanır. |
| `masks/<seviye>/` | Kayıpsız sekiz bit gri PNG. Kaynak sahne boyutunda, yalnızca 0 ve 255. |
| `contacts/` | Seviye başına 50 çizim içeren temas sayfası. Başlıklar bu sayfalarda ASCII karşılıklarıyla kısaltmasız gösterilir. |

Tuvalin uzun kenarı 1024 pikseldir. Tuval boyutları 1024 × 1024, 1024 × 864 veya 864 × 1024'tür. Hedef, yüksek çözünürlüklü saydam katmanda çizilir, Lanczos ile kaynak boyutuna örneklenir ve tek konumda iki farklı zemine yerleştirilir. Son örneklenen alfa değeri en az 128 olan piksel 255, diğerleri 0 olur. Bu eşik kontur yumuşatmasından sonraki örtücülüğe uygulanır. Saydam olarak tanımlanan boşluklar ve alfa eşiğinin altında kalan kenar örnekleri arka plandır.

Hedefe elle eklenen çizgiler, yüzey dokusu, iç gölgelendirme ve kompozisyon parçaları maskeye dahildir. Sahne zeminine düşen gölge, ufuk, desen, arka plan süsleri ve referans zemini maskenin dışındadır. Maske RGB görüntüden veya bir segmentasyon algoritmasından çıkarılmaz. Manifestteki `target_bbox_xyxy` sol ve üst dahil, sağ ve alt hariç kaynak piksel sınırlarıdır.

## Zorluk, test ayrımı ve kaynaklar

Çizim zorluğu kontur, parça sayısı, ince çizgi ve kompozisyon yoğunluğuna göre atanır. Segmentasyon zorluğu sahne profiline bağlıdır. Kolay sahneler sade zemin, orta sahneler birkaç arka plan biçimi, zor sahneler benzer renkler, aşırı zor sahneler ise benzer renkler ve ek çizgi/nokta dokusu kullanır. Bu etiketler ölçülmüş algoritma başarı sıralaması olarak kullanılmaz.

Her çizim seviyesinden 10 tasarım `held_out` olarak sabitlendi. Bu 40 tasarımı eşik, çalışma çözünürlüğü, iterasyon sayısı veya model parametresi ayarlamak için kullanmayın. Ayarlama için kalan 160 `development` kaydını kullanın. Görsel pilot yalnız bu gruptan seçilir.

Üretim yerel çizim tarifleri ve kayıtlı seed değerleriyle yapılır. Koleksiyon, üçüncü taraf fotoğraf, karakter veya oyun varlığı içermez. Çizimler bu proje için özgün üretildi. Ayrı bir yeniden dağıtım lisansı belirtilmedi.

Git; kaynak tarifleri, üretici, manifest, başlık dizini ve dört sıkıştırılmış temas sayfasını saklar. Kaynak referanslar, sahneler ve maskeler yerel olarak yeniden üretilir. V0.1 galerisi 200 referansın doğrulanmış WebP kopyalarını ayrı mobil varlık dizininde paketler. Veri setinin sahneleri, maskeleri ve temas sayfaları APK dışında kalır. [Mobil galeri hazırlığı](../../README.md#yeni-referans-ekleme).

## Sıkıştırma karşılaştırması

Geliştirme grubundan sekiz pilot tasarım 1024 × 1024 boyutta karşılaştırıldı. Referanslarda kalite 88, kalite 94'e göre toplam boyutu yaklaşık yüzde 31,5 azaltırken ortalama RGB PSNR değeri yaklaşık 1 dB düştü. Kalite 80 daha küçük çıktı verdi. Referanslar için 88, segmentasyon sahneleri için özgün piksel renklerini koruyan kayıpsız kayıt seçildi.

| Deneme | Sekiz dosyanın toplamı | Ortalama RGB PSNR |
| --- | ---: | ---: |
| Referans WebP 80 | 193.448 bayt | 41,55 dB |
| Referans WebP 88 | 260.148 bayt | 43,07 dB |
| Referans WebP 94 | 379.726 bayt | 44,03 dB |
| Sahne WebP kayıplı 88 | 397.830 bayt | — |
| Sahne WebP kayıpsız | 1.323.646 bayt | — |

| Tam üretim | Dosya | Toplam bayt |
| --- | ---: | ---: |
| Çizim referansları | 200 | 6.004.568 |
| Segmentasyon sahneleri | 200 | 30.186.580 |
| İkili maskeler | 200 | 775.392 |
| Temas sayfaları | 4 | 713.702 |
| Toplam görsel çıktı | 604 | 37.680.242 |

V1'in görsel değerlendirmesi stilize vektör çizimleriyle sınırlıdır. Seviye etiketleri çizgi ve kompozisyon incelemesine dayanır. Kullanıcı çizim süresi ve gerçek fotoğraflardaki algoritma doğruluğu bu sette ölçülmedi.
