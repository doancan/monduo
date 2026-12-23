# 0013. Hesap bakiyesini hareketlerden hesapla, kart harcamasını hesaba bağlama

- **Durum:** Kabul ([ADR-0009](0009-household-finance-ledger-model.md) hesap kısmını uygular)
- **Tarih:** 2026-12-24

## Bağlam

1.0'da "hesaplardaki para" elle yazılan tek bir toplamdır. Harcama onu düşürmez, bu yüzden "güvenle
harcanabilir" gün içinde eskir. Toplamı her harcamada yazmak ise iki sorun çıkarır: aynı anda işlem
yapan iki üyeden birinin kaydı kaybolur, kartla yapılan harcama da hem o gün hem ekstre ödenince
düşer.

## Karar

- **Hesap:** ad, tür (`bank`, `cash`, `savings`), ortak ya da kişisel. IBAN ve kart numarası yoktur.
- **Bakiye saklanmaz.** Girilen tutar (`opening_kurus`) ve girildiği gün (`opened_on`) saklanır.
  Bakiye = girilen tutar − o günden itibaren hesaptan ödenen gider ve ekstreler ± transferler. Daha
  eski tarihli kayıt bakiyeyi değiştirmez; girilen tutar onu zaten içerir.
- **Bakiyeyi düzeltmek** yeni bir başlangıç yazar: bugün, ve bugünün hareketleri hariç tutar.
- **Kartla ödenen giderin hesabı boştur.** Para, ekstre bir hesaptan ödenince düşer.
- **Kişisel hesabı yalnızca sahibi görür.** Ortak hesaptan yapılan kişisel harcamayı diğer üyeler
  görmez, yalnızca bakiyenin düştüğünü görür.
- **Güvenle harcanabilir** yalnızca ortak banka ve nakit hesaplarını sayar; birikim ve kişisel
  hesaplar girmez.
- **1.0 telefonları:** `cash_kurus` artık bir görünümdür. Sunucu okurken ortak harcanabilir toplamı
  verir; 1.0 yeni toplam yazınca aradaki fark en eski ortak hesaba işlenir.

## Alternatifler

- **Bakiyeyi stok gibi hareketlerle güncellemek:** eşzamanlılığı çözer. Ama 1.0 bir gideri silince ya
  da düzeltince hareket oluşmaz ve bakiye yanlış kalır.
- **Her gideri bakiyeden düşmek:** kart harcamasını iki kez sayar.

## Sonuçlar

- **Olumlu:** yazılacak toplam olmadığı için çakışma yoktur; gideri silmek ya da düzeltmek bakiyeyi de
  düzeltir.
- **Olumsuz / maliyet:** 1.0 toplamı yazarken 1.1'den gelen harcamayı henüz görmediyse o harcama
  bakiyeye geri eklenir. 1.0 içinde bu sorun zaten vardı; ev 1.1'e geçince biter.
- **Takip:** `supabase/tests/database/accounts.test.sql`, `AccountTests`.
