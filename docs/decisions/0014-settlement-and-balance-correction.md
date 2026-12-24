# 0014. Hesaplaşma ödemeleri, devreden borç ve bakiye düzeltme

- **Durum:** Kabul ([ADR-0013](0013-computed-account-balances.md)'ü tamamlar)
- **Tarih:** 2026-12-24

## Bağlam

Üyeler borçlarını ödediklerini kaydedemiyor, ödenmeyen borç ayın 1'inde siliniyordu. Ortak hesaptan
ödenen giderler üyeler arasında borç doğuruyordu. Bakiyeyi düzeltmek, sunucunun saydığı ama telefonun
görmediği bugünkü hareketler yüzünden bir sonraki eşitlemede yanlış sonuç veriyordu.

## Karar

- **Hesaplaşma ödemesi** ayrı bir kayıttır (`settlement_payments`): harcama değildir, borcu azaltır,
  kısmi olabilir.
- **Borç devreder.** Hesaplaşma, Aralık 2026'dan bu yana tüm ortak harcamaları, taksit paylarını ve
  ödemeleri sayar; öncesi uygulama dışında kapanmış kabul edilir. 400 günden eski, hesaplaşmaya giren
  giderler anlık görüntüde kalmaya devam eder; ayrı bir devir kaydı ya da özet yoktur.
- **Gider, o gün evde olanlar arasında bölünür.** Harcama ya da kayıt gününden geç olanı esas alınır;
  katılma günü dahildir, ödeyen her zaman katılır. Katılma tarihi bilinmeyen üye hep evdeymiş sayılır.
  Taksit payı, ayın sonu ile taksidin kayıt gününden geç olanına göre bölünür.
- **Ortak hesaptan ödenen gider kimsenin borcu değildir.** Bu, ödeme anında hesabın görünürlüğüne göre
  belirlenir ve `from_shared_money` ile saklanır. Hesap sonradan silinse, kişisel ya da ortak yapılsa
  da eski borçlar değişmez. Yedekten dönen ya da silinip geri alınan kayıt
  işaretini ve ilk kayıt zamanını korur (başka bir eve dönen kayıt, dönüş günü kaydedilmiş sayılır); işareti olmayan eski
  kayıtlarda hesabın görünürlüğü esas alınır.
- **Birikim iki kez ayrılmaz.** Transferi hedefe bağlayan bir kayıt yoktur; bu ay birikime aktarılan
  para, tarihi en yakın hedeflerin birikenine işlenmiş kabul edilir. Hedefe işlenmeyen bir transfer
  bu yüzden harcanabilir parayı olduğundan az gösterebilir, fazla göstermez.
- **Bakiye düzeltme:** anlık görüntü her hesap için son günlerde sunucunun saydığı günlük net tutarı
  (`counted_days`) ve ödenmiş ekstreleri (`paid_statements`) taşır. Telefon, göremediği bugünkü
  hareketleri yeni başlangıç tutarında hesaba katar.

## Alternatifler

- **Ay ay kapatma ya da devir bakiyesi saklamak:** eski kayıt düzeltilince devir bayatlar.
- **Yalnızca son 12 ayı saymak:** pencere kayınca, kaydı düşen harcamanın ödemesi ters borç doğurur.
- **Düzeltmeyi sunucuda hesaplamak:** telefonun gönderdiği başlangıç tutarıyla çakışır ve tekrar
  gönderimde sonradan yapılan harcamayı yutar.

## Sonuçlar

- **Olumlu:** devreden borç her zaman kayıtlardan yeniden hesaplanır.
- **Olumsuz / maliyet:** bölüşüm kuralı ya da gelirler değişirse açık ve kapanmış tüm aylar yeni
  oranla hesaplanır. Anlık görüntü yıllar içinde ortak giderlerle büyür. Düzeltme, telefonun son
  eşitlemesinden sonra başka bir üyenin yaptığı gizli harcamayı bilemez.
- **Takip:** `supabase/tests/database/money_correctness.test.sql`, `MoneyCorrectnessTests`.
