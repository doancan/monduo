# 0012. Kullanıcının kendi iCloud'unda yedek, tema ve uygulama dili

- **Durum:** Kabul
- **Tarih:** 2026-12-23

## Bağlam

Kullanıcı verisinin bir kopyasını kendinde tutmak istiyor. Sunucu tek doğru kaynak; ev birden çok
kişinin ortak verisi. Mağaza (`HouseholdStore`) yalnızca son harcamaları tutar.

## Karar

- Yedek, uygulamanın iCloud Drive klasöründe JSON dosyasıdır (`HouseholdBackup`, sürüm numaralı).
  Dışa aktarma aynı biçimi kullanır. Sunucumuza gitmez.
- Yedek ve geri yükleme sunucudaki bütün kayıtlarla çalışır, mağazayla değil.
- Geri yükleme yalnızca ekler: var olan kayıt değişmez, silinmez. Başka bir eve yüklenen kayıtlar
  eski kimliklerinden türetilen yeni kimlikler alır; ikinci yükleme kopya oluşturmaz.
- Aynı eve yüklerken alışveriş listesi ve kart ekstreleri atlanır: alınan ürün
  silindiği, ödenen ekstre sunucudan dönmediği için yeniden açık görünürdü. Yeni eve yüklerken el değmemiş limit ve ayarlar da gelir.
- Dosya adı ev ve gün taşır; ev başına son 10 yedek kalır. Günlük yedek isteğe bağlıdır.
- Uygulama dili iOS'un uygulama başına dil ayarının yerinde (`AppleLanguages`) tutulur ve açılışta
  okunur. Temalar yalnızca zemin, metin ve vurgu renklerini değiştirir; gelir, gider ve uyarı
  renkleri anlam taşıdığı için sabittir.

## Alternatifler

- **CloudKit:** kayıt düzeyinde eşitleme ikinci bir doğru kaynak yaratır.
- **Yedekle değiştirme:** ortak evde başkalarının sonraki kayıtlarını silerdi.
- **Dili anında değiştirme:** `String(localized:)` metinleri açılıştaki dilde kalır, ekran yarım çevrilir.

## Sonuçlar

- **Olumlu:** hesabını silip yeniden başlayan kişi kayıtlarını geri getirebilir.
- **Olumsuz:** hesap silinince yedekler iCloud'da kalır; silme ekranı ve gizlilik politikası bunu söyler.
  Bilerek silinmiş bir kayıt eski yedekten geri gelebilir.
