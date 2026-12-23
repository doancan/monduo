# Monduo dokümantasyonu

Projenin güncel durumu, uyulması gereken kısıtlar ve yol haritası. Ürün tanıtımı, kurulum, doğrulama
komutları ve klasör yapısı kök [README](../README.md) dosyasındadır.

## Mevcut durum

- **Aşama:** ilk sürümün özellikleri sunucuya bağlı çalışıyor; TestFlight öncesi.
- **Çalışan (canlı sunucuyla):**
  - E-posta koduyla giriş, çıkış ve uygulama içinden hesap silme (FR-001, FR-007).
  - Ev kurma, davet koduyla katılma, roller, üye çıkarma ve ayrılma (FR-003…FR-006).
  - Ortak alışveriş listesi, stok ve eşyalar (FR-020…FR-023, FR-030, FR-031, FR-033, FR-040…FR-043).
  - Bütçe: harcama, kategori ve limit, taksit, abonelik, ekstre, gelir, birikim, hesaplaşma tutarı.
  - Çevrimdışı kullanım (FR-044, [ADR-0010](decisions/0010-household-snapshot-and-change-queue.md)).
  - Ödeme ve garanti hatırlatmaları (cihazda, FR-050) ve verileri JSON olarak dışa aktarma.
- **Diller:** Türkçe ve İngilizce, bütün ekranlarda.
- **Örnek veri:** sunucu ayarı olmayan Debug derlemesi aynı ekranları örnek evle açar.
- **Testler:** 164 paket testi, 20 app testi, 125 pgTAP testi; yerel Supabase'e karşı 6 uçtan uca test.
- **Tasarım:** onaylandı ([app-experience.md](product/features/app-experience.md)).
- **Marka:** nihai ikon `App/AppIcon.icon` (açık, koyu, tonlu, şeffaf); palet ve logolar
  `DesignSystem`'de, ana dosyalar ve kurallar [design/brand](../design/brand/README.md) altında.
- **Canlı sunucu:** Supabase `ulsorkfqprhkpvhsjnyh` (Frankfurt). Ayarları `supabase/config.toml` içindeki
  `[remotes.production]` bölümündedir. Yükleme: `supabase db push --remote=<ref>` ve
  `supabase config push --remote=<ref>`; mail anahtarı `SUPABASE_AUTH_SMTP_PASS` ortam değişkeninden
  okunur. Giriş kodları `noreply@monduoapp.com` adresinden Cloudflare Email Service ile gider; ücretsiz
  planda yalnızca hesapta doğrulanmış adreslere ulaşır.
- **Web sitesi:** [monduoapp.com](https://monduoapp.com), kaynağı `site/` klasöründe (tr + en: tanıtım,
  gizlilik politikası, destek). `site/` içinde `npm install`, ardından `npm run deploy` ile yayınlanır.
- **Eksik:**
  - Sign in with Apple (FR-002): kodu ve sunucu ayarı hazır, gerçek bir Apple hesabıyla denenmedi.
  - Kişisel iCloud yedeği: sunucudaki verinin bir kopyası kullanıcının kendi iCloud'unda.
  - Gizli tutulan bölümler (TD-008).
  - Giriş kodları Cloudflare'in ücretsiz planında yalnızca doğrulanmış adreslere ulaşıyor; mağazadan
    gelen kullanıcılar için bu sınırın kalkması gerekir.
- **Bilinen sorunlar ve borçlar:** [tech-debt.md](architecture/tech-debt.md) (TD-001, TD-003, TD-006…TD-008).

## Geçerli kısıtlar

- Projede yalnızca iOS 26+ ve Swift 6 strict concurrency kullanılır; Xcode projesi `project.yml`'den üretilir, commit'lenmez — [ADR-0001](decisions/0001-native-ios-with-modular-spm-structure.md)
- Feature modülleri birbirini ve adapter'ları import edemez — [ADR-0001](decisions/0001-native-ios-with-modular-spm-structure.md)
- Bir değişiklik `make verify` yeşil olmadan bitmiş sayılmaz; şema değişikliği `make verify-db` ister — [ADR-0002](decisions/0002-single-verify-entry-point-and-ci.md)
- Şema yalnızca `supabase/migrations/` ile değişir; istemcide yalnızca publishable key bulunur — [ADR-0003](decisions/0003-supabase-backend-in-eu.md)
- Ev verisi taşıyan her tabloda RLS ve pgTAP izolasyon testi zorunludur — [ADR-0004](decisions/0004-household-tenancy-and-row-level-security.md)
- Finans: gider bir kez tanınır, ekstre ödemesi transferdir; tutarlar kuruş tam sayı — [ADR-0009](decisions/0009-household-finance-ledger-model.md)
- Stok miktarı mutlak değer değil, hareket (delta) olarak yazılır — [ADR-0005](decisions/0005-offline-first-sync-with-outbox.md)
- Ekranlar ağa çıkmaz, yalnızca `HouseholdStore`'u değiştirir; her yazma tekrar gönderilebilir olmalıdır — [ADR-0010](decisions/0010-household-snapshot-and-change-queue.md)
- Parola yok; auth hataları hesap varlığını sızdırmaz; token yalnızca Keychain'de saklanır — [ADR-0006](decisions/0006-auth-email-otp-and-sign-in-with-apple.md)
- En güncel SDK ve iOS 27 HIG; minimum iOS 26.0, iOS 27 API'leri `#available` ile ve iOS 26 karşılığıyla; ekranlar iki sürümde de görülür — [ADR-0007](decisions/0007-ios-27-sdk-and-hig-with-ios-26-floor.md)

## Sonraki adımlar

1. Gerçek bir iPhone'da Apple ile giriş ve hesap silme denemesi (FR-002).
2. Giriş kodlarının her adrese ulaşması için e-posta yolu kararı. Seçenekler: Resend'in ücretsiz planı
   (günde 100 e-posta; gizlilik politikasında sağlayıcı da değişir) ya da 1.0'ı yalnızca Apple ile
   giriş açık yayınlamak.
3. App Store Connect kaydı ve ilk TestFlight build'i; metinler, görüntüler ve cevaplar hazır:
   [release/app-store.md](release/app-store.md).
4. iCloud yedeği ve TD-007.

**iOS 26:** beş sekme 26.4 simülatöründe açık ve koyu görünümde görüldü, ana akış canlı sunucuyla
dolaşıldı (ADR-0007).
Simülatör: `xcodebuild -downloadPlatform iOS -buildVersion 26.4`.

## Doküman haritası

| Doküman | İçerik |
|---|---|
| [product/vision.md](product/vision.md) | Ürünün amacı, hedef kullanıcılar, başarı metrikleri |
| [product/requirements.md](product/requirements.md) | Fonksiyonel ve teknik gereksinimler, varsayımlar, açık sorular |
| [product/features/](product/features/) | Özelliklerin onaylı tasarımı ve kabul kriterleri |
| [architecture/overview.md](architecture/overview.md) | Modüller, veri akışı, şema, kişisel veri envanteri |
| [architecture/conventions.md](architecture/conventions.md) | Kod, test, SQL ve arayüz kuralları |
| [architecture/tech-debt.md](architecture/tech-debt.md) | Bilinen teknik borçlar ve kapanma koşulları |
| [release/app-store.md](release/app-store.md) | App Store metinleri, gizlilik etiketleri, yaş derecesi, inceleme notu |
| [plans/](plans/) | Üzerinde çalışılan dilimlerin planları |
| [decisions/](decisions/) | Mimari kararlar ve gerekçeleri |

## Son kararlar

Tamamı [decisions/](decisions/) klasöründe; son beşi:

- [0010 — Anlık görüntü ve değişiklik kuyruğu](decisions/0010-household-snapshot-and-change-queue.md)
- [0009 — Ev finansı defter modeli](decisions/0009-household-finance-ledger-model.md)
- [0008 — Paket testleri `xcodebuild` ile](decisions/0008-run-package-tests-through-xcodebuild.md)
- [0007 — iOS 27 SDK ve HIG, iOS 26 tabanı](decisions/0007-ios-27-sdk-and-hig-with-ios-26-floor.md)
- [0006 — E-posta OTP + Sign in with Apple](decisions/0006-auth-email-otp-and-sign-in-with-apple.md)

## Değişiklik süreci

- Davranış ya da mimari değişikliği, ilgili dokümanla aynı commit'te yapılır.
- Mimari kararlar yeni bir ADR ile kaydedilir; eski ADR'ler silinmez.
- `make verify` yeşil olmadan değişiklik birleştirilmez. Şema değiştiyse `make verify-db` de gerekir.
