# 0010. Ev verisini tek anlık görüntü ve cihazdaki değişiklik kuyruğuyla eşitle

- **Durum:** Kabul ([ADR-0005](0005-offline-first-sync-with-outbox.md) kararının GRDB ve artımlı çekme kısmının yerine geçer)
- **Tarih:** 2026-12-23

## Bağlam

Onaylı ekranların hepsi aynı ev verisini kullanır: Bugün; liste, stok ve bütçeyi birlikte özetler.
Bir evin verisi küçüktür (NFR-SCALE: en çok 10 üye). ADR-0005'in SQLite, imleçle çekme ve tombstone
katmanı bu boyut için ağırdır ve ekranların her birine ayrı veri yolu gerektirir.

## Karar

- **Okuma:** `household_snapshot()` RPC'si evin bütün kayıtlarını tek istekte verir. Giderler son 400
  günle sınırlıdır; dışa aktarma tamamını ayrıca okur.
- **Ekranlar** yalnızca bellekteki `HouseholdStore`'u değiştirir. Ağı, hatayı ve kuyruğu bilmezler.
- **Yazma:** `HouseholdSession` her değişiklikten sonra ekranı sunucunun son bildiği hâlle karşılaştırır,
  farkı `HouseholdChange` listesine çevirir ve cihazdaki kuyruğa ekler. Kuyruk sırayla gönderilir.
- **Tekrar gönderim zararsızdır:** kimlikler cihazda üretilir, kayıtlar upsert edilir, stok miktarı
  hareket olarak yazılır.
- **Hata:** yalnızca sunucunun açık reddi (`rejected`, `forbidden`) bir değişikliği kuyruktan düşürür ve
  kullanıcıya gösterilir. Bağlantı, sunucu ve oturum hatalarında kuyruk bekler. Silinmiş bir kategoriye
  bağlı gider, kategorisiz kaydedilir.
- **Yenileme:** uygulama öne gelince, açıkken 30 saniyede bir ve aşağı çekince. İstek sürerken bir
  şey değiştiyse gelen cevap atılır.
- **Cihaz:** son anlık görüntü ve kuyruk tek dosyadadır (`HouseholdFileCache`): telefon kilitliyken
  şifreli, yedeklere girmez, çıkışta silinir.
- **Çakışma:** aynı kaydı iki kişi düzenlerse son yazan kazanır. Bütçe ayarlarında yalnızca değişen
  alan gönderilir (TD-007).
- **Aynı olay iki telefonda:** ödenen fatura, bitirilen sepet ve stoğa giren ürün, kimliğini olayın
  kendisinden alır (`UUID(sharedBy:)`); iki kişi aynı anda kaydederse tek kayıt olur. Aynı adla
  eklenen ürün ve kategoride ikinci telefonun kayıtları önce gelene bağlanır.
  Böyle bir kayıt, geri alma süresi bitince ya da uygulamadan çıkınca gönderilir; geri alma başka
  üyenin kaydını silemez.

## Alternatifler

- **ADR-0005 (GRDB, imleç, tombstone):** daha büyük veri için doğru; bugün karşılığı olmayan karmaşıklık.
- **Supabase Realtime:** anında güncelleme verir ama kuyruğun yerini tutmaz; ihtiyaç görülürse yenileme
  tetikleyicisi olarak eklenebilir.

## Sonuçlar

- **Olumlu:** çevrimdışı çalışma bütün ekranlarda aynıdır; uygulama sunucuyu beklemeden açılır; ekranlar
  ağ kodu içermez.
- **Olumsuz / maliyet:** her yenileme bütün evi indirir. 5.000 gider ile sorgu 17 ms sürüyor; ev
  belirgin büyürse artımlı okumaya geçilir.
- **Takip:** `HouseholdSessionTests`, `HouseholdChangeTests`, `HouseholdWireTests`,
  `ClientRequestTests` (isteklerin kaydı) ve `make verify-client-requests` (kaydın gerçek şemada denenmesi).
