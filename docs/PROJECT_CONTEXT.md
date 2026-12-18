# Proje bağlamı

Fotoğraf Çizim, referans görsel üzerinden çizim pratiği ve rekabet için tasarlanan bir mobil oyundur. Kullanıcı kendi fotoğrafından bir nesneyi ayrıştırıp referans olarak kullanabilecektir. İleride çizimler görüntü işleme ile karşılaştırılacak ve 100 üzerinden puanlanabilecektir.

## Kullanıcı senaryoları

- Kullanıcı kameradan fotoğraf çeker veya galeriden bir fotoğraf seçer. Ekranda nesnenin çevresini serbest çizgiyle işaretler, bir ayrıştırma yöntemi seçer ve sonucu önizler.
- GrabCut sonucu üretilemezse kullanıcı Polygon Mask sonucuyla devam edebilir.
- Çizim araçları eklendiğinde kullanıcı renkli veya siyah-beyaz modda referansı çizer. Karşılaştırma, puanlama ve rekabet sonraki sürümlerdedir.

## İlk sürüm (V0.1)

Android'de fotoğraf alma, serbest çizimle bölge seçme, Polygon Mask ve ardından GrabCut ile ayrıştırma, yöntem seçimi ve sonuç önizleme. Fotoğraf iptali, geçersiz seçim ve işleme hatası yönetilir. Fotoğraflar varsayılan olarak cihazda kalır.

## Kapsam dışı

V0.1; çizim araçlarını, ön işleme ve puanlamayı, hazır referansları, kullanıcı hesaplarını, çizim geçmişini, arkadaşlık sistemini ve çok oyunculu yarışmaları kapsamaz. iOS ilk hedefin dışındadır. Ücretli API ve bulut hizmetleri kullanılmaz. Ayrıntılı sıralama [yol haritasında](ROADMAP.md) yer alır.
