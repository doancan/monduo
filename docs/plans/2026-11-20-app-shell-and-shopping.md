# Uygulama iskeleti ve alışveriş dilimi

> Durum: Tamamlandı (2026-12-23; istemci tarafı ADR-0010 ile `DashboardFeature` içinde yapıldı) · Gereksinimler: FR-040, FR-041 ·
> Tasarım: [app-experience.md](../product/features/app-experience.md)

## Amaç

Onaylı tasarımın ilk dikey dilimini ürüne taşımak: sekme iskeleti, sağ üstte tek vurgulu "+", reyona
göre gruplu ortak alışveriş listesi, sepete alma, silme ve "Geri al" bildirimi. Çevrimdışı kullanım
(FR-044) bu dilimin dışındadır.

Modül sınırları değişmez (ADR-0001). Core'a yeni alanlar ve port metotları, `SupabaseBackend`'e
karşılıkları, `ShoppingFeature`'a onaylı ekran, App'e `TabView` iskeleti eklenir.

## Kısıtlar

- Minimum iOS 26.0; iOS 27 API'leri iOS 26 karşılığıyla kullanılır (ADR-0007).
- Liquid Glass yalnızca bar, toolbar ve yüzen aksiyonlarda; satır ve kartlar düz yüzeydir.
- Renkler `DesignSystem` paletinden gelir (`Color.monduo…`).
- Metinler modülün String Catalog'unda, tr + en; isimlerden sonra Türkçe ek üretilmez.
- Yeni kolonlar için "başka ev erişemez" ve "anon erişemez" pgTAP testi yazılır (ADR-0004).

## Riskler

| Durum | Beklenen davranış | Test |
|---|---|---|
| İki üye aynı öğeyi aynı anda sepete alır ya da çıkarır | Son yazan kazanır, öğe kaybolmaz | pgTAP, entegrasyon |
| Silinmiş öğe işaretlenir | `notFound`; öğe listeden düşer | Entegrasyon, model |
| Ağ yokken sepete alınır | Değişiklik geri alınır, hata gösterilir | Model |
| Başka evin öğesi işaretlenir ya da silinir | Erişim yok | pgTAP, entegrasyon |
| "Geri al"a iki kez basılır | Tek geri alma | Model |

## İş kalemleri

### 1. DesignSystem temelleri ve Türkçe arama (tamamlandı)

- [x] `String.searchKey` ve `matchesSearch(_:)`: büyük/küçük harf, aksan ve i/ı farkına duyarsız
- [x] `IconBadge`, `UndoToast`, `contentSwitcherStyle()` ve palet renkleri

### 2. Şema: reyon, not, sepet ve silme (tamamlandı)

- [x] `shopping_items`: `category`, `note`, `in_cart_at`, `in_cart_by`
- [x] `in_cart_by` değerini sunucuda atayan trigger; güncelleme ve silme politikaları
- [x] pgTAP: yetki, ev izolasyonu ve sepete alan üyenin korunması

### 3. Core ve Supabase adapter

- [ ] `ShoppingAisle`: `produce, dairy, bakery, pantry, cleaning, personalCare, other`. Ham değerler
  kalıcı anahtardır, sıra mağaza yürüyüş sırasıdır; bilinmeyen değer `other` olur
- [ ] `ShoppingItem`: `aisle`, `note`, `inCartAt`, `addedBy`; `ShoppingItemDraft`: `aisle`, `note`
- [ ] `ShoppingListRepository`: `setInCart(_:_:household:)`, `remove(_:household:)`
- [ ] `RepositoryError.notFound` ve kullanıcı mesajı ("Bu öğe artık listede değil.")

### 4. Alışveriş ekranı

- [ ] Reyona göre bölümler ve "Sepette" bölümü; satıra dokununca sepete alma, kaydırınca silme
- [ ] Sepete alma anında görünür, istek başarısız olursa geri döner; çift dokunuş tek istek gönderir
- [ ] Ekleme sheet'i: ad, reyon çipleri, not; kayıttan sonra 5 saniye "Geri al"
- [ ] Yükleniyor, hata ve boş durumları; VoiceOver değerleri; en büyük yazıda dikey yerleşim

### 5. Uygulama iskeleti

- [ ] `MainTabs`: yalnızca içeriği hazır sekmeler (ilk aşamada Alışveriş); sağ üstte "+" ve Aile
- [ ] `FamilySheet`: ev adı, hesap e-postası ve çıkış

### 6. Kapanış

- [ ] `overview.md`, `requirements.md` (FR-040, FR-041) ve `docs/README.md` güncel
- [ ] iOS 26 ve 27'de, açık/koyu modda ve en büyük yazı boyutunda görsel kontrol
- [ ] İki hesapla uçtan uca deneme: ekleme, sepete alma, silme, geri alma
- [ ] `make verify`, `make verify-integration` ve `make verify-security` yeşil

## Sonraki dilimler

Aile ve davet (FR-004…FR-007), Bugün ekranı, finans defteri (ADR-0009), stok ve eşyalar, çevrimdışı
senkronizasyon (ADR-0005), bildirimler (FR-071).
