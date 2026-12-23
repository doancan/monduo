# Monduo dokümantasyonu

Projenin güncel durumu, uyulması gereken kısıtlar ve yol haritası. Ürün tanıtımı, kurulum, doğrulama
komutları ve klasör yapısı kök [README](../README.md) dosyasındadır.

## Mevcut durum

- **Aşama:** MVP öncesi; giriş, ev ve ortak liste uçtan uca çalışıyor.
- **Çalışan:**
  - E-posta koduyla giriş (FR-001).
  - Ev oluşturma (FR-003).
  - Ortak alışveriş listesine ekleme ve sayfalı listeleme (FR-040). Ekleme idempotent; başka
    evin üyesi listeyi göremez ve yazamaz.
  - Çıkış.
- **Örnek veriyle çalışan:** onaylı tasarımın bütün ekranları (Bugün, Alışveriş, Ev, Bütçe, Ara,
  Hızlı ekle, Aile) `DashboardFeature` modülündedir. Sunucu ayarı olmayan Debug derlemesinde açılır;
  girilenler kaydedilmez (TD-004). Giriş yapan kullanıcı hâlâ yalnızca ortak listeyi görür.
- **Devam eden:** [uygulama iskeleti ve Alışveriş dilimi](plans/2026-11-20-app-shell-and-shopping.md).
  Ortak bileşenler, Türkçe arama ve veritabanı şeması (reyon, not, sepet, silme) hazır. Sırada bu
  alanları istemciye bağlamak var.
- **Testler:**
  - 99 paket unit testi + 16 app testi.
  - 58 pgTAP RLS/tenant testi.
  - Yerel Supabase'e karşı 6 uçtan uca test.
- **Tasarım:** onaylandı ([app-experience.md](product/features/app-experience.md)) ve ekranları
  koda taşındı. Sırada her alanı gerçek veriye bağlamak var.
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
  - Sign in with Apple (FR-002): kodu ve sunucu ayarı hazır, gerçek bir Apple hesabıyla denenmesi bekliyor.
  - Hesap silme (FR-007): veritabanı ve sunucu fonksiyonu yazıldı, canlıya yüklenmedi; ekranı eksik.
  - Kişisel iCloud yedeği: sunucudaki verinin bir kopyası kullanıcının kendi iCloud'unda; asıl veri
    sunucuda kalır.
  - Offline yazma (FR-044).
  - App Store şartları: uygulama içinden hesap silme (FR-007) ve gizlilik politikasının
    uygulamadan açılması; metin ilk sürümün kapsamına göre son haline getirilir.
- **Bilinen sorunlar ve borçlar:** [tech-debt.md](architecture/tech-debt.md) (TD-001…TD-005).

## Geçerli kısıtlar

- Projede yalnızca iOS 26+ ve Swift 6 strict concurrency kullanılır; Xcode projesi `project.yml`'den üretilir, commit'lenmez — [ADR-0001](decisions/0001-native-ios-with-modular-spm-structure.md)
- Feature modülleri birbirini ve adapter'ları import edemez — [ADR-0001](decisions/0001-native-ios-with-modular-spm-structure.md)
- Bir değişiklik `make verify` yeşil olmadan bitmiş sayılmaz; şema değişikliği `make verify-db` ister — [ADR-0002](decisions/0002-single-verify-entry-point-and-ci.md)
- Şema yalnızca `supabase/migrations/` ile değişir; istemcide yalnızca publishable key bulunur — [ADR-0003](decisions/0003-supabase-backend-in-eu.md)
- Ev verisi taşıyan her tabloda RLS ve pgTAP izolasyon testi zorunludur — [ADR-0004](decisions/0004-household-tenancy-and-row-level-security.md)
- Finans: gider bir kez tanınır, ekstre ödemesi transferdir; tutarlar kuruş tam sayı — [ADR-0009](decisions/0009-household-finance-ledger-model.md)
- Stok miktarı mutlak değer değil, hareket (delta) olarak yazılır — [ADR-0005](decisions/0005-offline-first-sync-with-outbox.md)
- Parola yok; auth hataları hesap varlığını sızdırmaz; token yalnızca Keychain'de saklanır — [ADR-0006](decisions/0006-auth-email-otp-and-sign-in-with-apple.md)
- En güncel SDK ve iOS 27 HIG; minimum iOS 26.0, iOS 27 API'leri `#available` ile ve iOS 26 karşılığıyla; ekranlar iki sürümde de görülür — [ADR-0007](decisions/0007-ios-27-sdk-and-hig-with-ios-26-floor.md)

## Sonraki adımlar

1. Alışveriş dilimini bitirmek ([plan](plans/2026-11-20-app-shell-and-shopping.md)):
   adapter ve sekmelerdeki alışveriş ekranının gerçek listeye bağlanması (FR-041 dahil).
2. Aile ve davet (FR-004…FR-007): hash'li, tek kullanımlık, 72 saat geçerli kod.
3. Finans defteri (household-finance.md, ADR-0009), ardından stok ve eşyalar; Bugün bunlardan beslenir.
4. FR-002: Sign in with Apple (Q-005 Team ID gelince), TD-002, ilk TestFlight.
5. App Store'a ilk build'den önce: gizlilik politikası, demo hesap.

**Doğrulanmadı:** iOS 26 görünümü (ADR-0007). Ekranlar şimdiye kadar yalnızca iOS 27.2 simülatöründe
görüldü. iOS 26 simülatörü: `xcodebuild -downloadPlatform iOS -buildVersion 26.3`.

## Doküman haritası

| Doküman | İçerik |
|---|---|
| [product/vision.md](product/vision.md) | Ürünün amacı, hedef kullanıcılar, başarı metrikleri |
| [product/requirements.md](product/requirements.md) | Fonksiyonel ve teknik gereksinimler, varsayımlar, açık sorular |
| [product/features/](product/features/) | Özelliklerin onaylı tasarımı ve kabul kriterleri |
| [architecture/overview.md](architecture/overview.md) | Modüller, veri akışı, şema, kişisel veri envanteri |
| [architecture/conventions.md](architecture/conventions.md) | Kod, test, SQL ve arayüz kuralları |
| [architecture/tech-debt.md](architecture/tech-debt.md) | Bilinen teknik borçlar ve kapanma koşulları |
| [plans/](plans/) | Üzerinde çalışılan dilimlerin planları |
| [decisions/](decisions/) | Mimari kararlar ve gerekçeleri |

## Son kararlar

Tamamı [decisions/](decisions/) klasöründe; son beşi:

- [0009 — Ev finansı defter modeli](decisions/0009-household-finance-ledger-model.md)
- [0008 — Paket testleri `xcodebuild` ile](decisions/0008-run-package-tests-through-xcodebuild.md)
- [0007 — iOS 27 SDK ve HIG, iOS 26 tabanı](decisions/0007-ios-27-sdk-and-hig-with-ios-26-floor.md)
- [0006 — E-posta OTP + Sign in with Apple](decisions/0006-auth-email-otp-and-sign-in-with-apple.md)
- [0005 — Offline-first: GRDB + outbox, stokta delta](decisions/0005-offline-first-sync-with-outbox.md)

## Değişiklik süreci

- Davranış ya da mimari değişikliği, ilgili dokümanla aynı commit'te yapılır.
- Mimari kararlar yeni bir ADR ile kaydedilir; eski ADR'ler silinmez.
- `make verify` yeşil olmadan değişiklik birleştirilmez. Şema değiştiyse `make verify-db` de gerekir.
