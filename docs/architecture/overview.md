# Mimari Genel Bakış

"Ne var ve nasıl bağlı" sorusunu cevaplar; "neden" için [decisions/](../decisions/) klasörüne bakın.

## Sistem bağlamı (C4 – Context)

```mermaid
flowchart LR
  member([Ev üyesi]) --> app[Monduo iOS]
  app -->|HTTPS| supabase[(Supabase · AB / Frankfurt)]
  supabase -->|giriş kodu e-postası| mail[E-posta sağlayıcısı]
  mail --> member
```

## Container'lar (C4 – Container)

```mermaid
flowchart LR
  ios[iOS app · Swift 6 / SwiftUI] -->|GoTrue REST · OTP, oturum| auth[Supabase Auth]
  ios -->|PostgREST · JSON| rest[PostgREST]
  rest --> db[(Postgres 17 · RLS)]
  auth --> db
```

| Container | Teknoloji | Sorumluluk | Kod yeri |
|---|---|---|---|
| iOS app | Swift 6, SwiftUI, Observation | Arayüz, domain kuralları, oturum | `App/`, `Packages/AppModules/` |
| Supabase Auth | GoTrue | E-posta OTP, oturum ve refresh token | `supabase/config.toml` (`[auth]`) |
| PostgREST | Supabase API | Tablolara ve RPC'lere REST erişimi; RLS kullanıcının JWT'siyle çalışır | — |
| Postgres | Postgres 17 | Veri, RLS politikaları, `security definer` fonksiyonlar | `supabase/migrations/` |

Yerel geliştirmede aynı yığın Docker'da çalışır (`make db-start`). Portlar 547xx aralığındadır
(API 54721, DB 54722, Mailpit 54724).

## Modüller ve sınırlar

Kod `Packages/AppModules` paketindedir. Sınırlar `Package.swift` bağımlılıklarıyla derleyici
tarafından zorlanır ([ADR-0001](../decisions/0001-native-ios-with-modular-spm-structure.md)).

| Modül | Sorumluluk | Bağımlı olabilir | Bağımlı olamaz |
|---|---|---|---|
| `Core` | Domain tipleri (`Household`, `ShoppingItem`), değer doğrulama (`HouseholdName`, `EmailAddress`…), port protokolleri (`AuthService`, `HouseholdRepository`, `ShoppingListRepository`), hata tipleri, Türkçe i/ı duyarsız arama (`searchKey`, `matchesSearch`) | — (yalnızca Foundation) | SwiftUI, Supabase, diğer tüm modüller |
| `DesignSystem` | Ortak UI: hata mesajları (`userMessage`), `textInput(_:)`, ortak metinler (`Bundle.designSystem`), ortak bileşenler (`IconBadge`, `UndoToast`, `contentSwitcherStyle()`), marka paleti (`Color.monduo…`), ekran zemini (`monduoScreen()`), logo (`MonduoLogo`) | `Core` | Feature'lar, adapter'lar |
| `SupabaseBackend` | Core portlarının Supabase uygulaması (`SupabaseServices`), hata/satır eşleme | `Core`, `supabase-swift` | SwiftUI, feature'lar |
| `AuthFeature` | Giriş: `SignInModel` + `SignInView` | `Core`, `DesignSystem` | Adapter'lar, diğer feature'lar |
| `HouseholdFeature` | Ev oluşturma ve davet koduyla katılma | `Core`, `DesignSystem` | Adapter'lar, diğer feature'lar |
| `ShoppingFeature` | Eski ortak liste ekranı; kullanılmıyor (TD-006) | `Core`, `DesignSystem` | Adapter'lar, diğer feature'lar |
| `DashboardFeature` | Sekmeler (`MainTabs`) ve ekranları, `HouseholdStore`, eşitleme (`HouseholdSession`), hatırlatmalar, dışa aktarma; Debug için örnek veri | `Core`, `DesignSystem` | Adapter'lar, diğer feature'lar |
| `TestSupport` | Test yardımcıları (`LocalizationAudit`); yalnızca test hedeflerine bağlanır | — | Uygulama hedefi |
| App (`App/`) | Composition root (`AppLaunch`, `AppServices`), kök akış (`RootModel`, `RootView`), yapılandırma (`AppConfiguration`) | Tüm modüller | — |

**Bağımlılık yönü:** `App → Feature → DesignSystem → Core` ve `App → SupabaseBackend → Core`.
Core hiçbir şeye bağımlı değildir; feature'lar backend'i yalnızca Core portları üzerinden görür ve
gerçek implementasyonu `AppServices` enjekte eder.

## Veri akışı

### Açılış ve kök akış

`RootModel` ekranı seçer: oturum yoksa giriş; oturum var ama ev yoksa ev oluşturma; ev varsa
sekmeler. Son bilinen ev cihazdan hemen açılır, sunucunun cevabı sonra gelir. Oturum değişiklikleri (`AuthService.sessionUpdates()`) uygulama ömrü boyunca
dinlenir. Sunucu oturumu iptal ederse kullanıcı girişe döner. Sunucu ayarı olmayan Debug derlemesi
bunun yerine `MainTabs` ekranlarını örnek veriyle açar.

### Giriş (e-posta OTP)

Yalnızca Debug derlemesinde sunulur; mağaza derlemesi Apple ile giriş kullanır ([ADR-0011](../decisions/0011-apple-only-sign-in-for-1-0.md)).

```mermaid
sequenceDiagram
  participant U as Kullanıcı
  participant M as SignInModel
  participant A as SupabaseAuthService
  participant G as Supabase Auth
  U->>M: e-posta
  M->>A: requestCode(email)
  A->>G: POST /otp (hesap yoksa oluşturur)
  G-->>U: 6 haneli kod (e-posta, 10 dk)
  U->>M: kod
  M->>A: signIn(email, code)
  A->>G: POST /verify
  G-->>A: oturum → Keychain
  M-->>U: RootModel.didSignIn
```

### Ev verisini eşitleme

```mermaid
flowchart LR
  view[Ekranlar] -->|değiştirir| store[HouseholdStore]
  store -->|izlenir| session[HouseholdSession]
  session -->|fark| queue[(Cihazdaki kuyruk)]
  queue -->|sırayla, idempotent| api[HouseholdDataRepository]
  api --> db[(Postgres · RLS)]
  db -->|household_snapshot| session
  session -->|yükler| store
```

Ekranlar yalnızca `HouseholdStore`'u değiştirir. Farkı bulma, kuyruk, tekrar deneme, ret ve çakışma
kuralları [ADR-0010](../decisions/0010-household-snapshot-and-change-queue.md)'dadır.

## Kalıcı veri

- **Postgres** (şema: `supabase/migrations/`, testler: `supabase/tests/database/`):

  | Tablo | Ne tutar | Erişim |
  |---|---|---|
  | `households` | Ev (tenant) adı | Üyeler okur; oluşturma yalnızca `create_household()` RPC'siyle |
  | `household_members` | Kullanıcı–ev üyeliği ve rol (`owner`/`admin`/`member`) | Aynı evin üyeleri okur |
  | `household_invites` | Davet kodunun özeti (hash), 72 saat, tek kullanım | Doğrudan erişim yok; `create_invite()` ve `accept_invite()` |
  | `shopping_items` | Liste öğesi: ad, miktar, reyon, sepet durumu, bağlı stok ürünü | Üyeler okur ve yazar |
  | `stock_items`, `stock_movements` | Stok ürünü ve miktar hareketleri | Üyeler; miktar yalnızca hareketle değişir |
  | `belongings` | Eşya, yeri, satın alma ve garanti bilgisi | Üyeler |
  | `budget_settings`, `budget_categories`, `subscriptions`, `card_statements`, `savings_goals`, `incomes` | Bütçe ayarları ve düzenli kayıtlar | Üyeler |
  | `expenses`, `installment_plans` | Gider ve taksit planı; `owner_id` sunucuda atanır | Ortak kayıtlar üyelere, `personal` kayıtlar yalnızca sahibine |

  RPC'ler: `household_snapshot()`, `create_household()`, `create_invite()`, `accept_invite()`,
  `leave_household()`, `remove_member()`, `set_member_role()`. Hesap silme `delete-account` Edge
  Function'ıyla yapılır.

  İndeksler: `household_members(user_id)` (RLS yardımcısı ve "hangi evdeyim" sorgusu),
  `shopping_items(household_id, created_at desc, id desc)` (sayfalı liste). İndeksler her biri ayrı
  migration'da `CREATE INDEX CONCURRENTLY` ile oluşturulur.
- **Cihaz:** Oturum Keychain'de (supabase-swift `KeychainLocalStorage`). Son ev görüntüsü ve bekleyen
  değişiklikler `household.json`'da: kilitliyken şifreli, yedek dışı, çıkışta silinir. Ödeme
  hatırlatmaları iOS'un yerel bildirimleridir.

## Kişisel veri envanteri

| Veri | Nerede | Amaç | Silme |
|---|---|---|---|
| E-posta adresi | `auth.users` | Giriş | Hesap silmeyle (FR-007) |
| Kullanıcı kimliği (UUID) | `auth.users`, üyelik, `created_by` ve `in_cart_by` | Yetkilendirme, sepete alan üyeyi kaydetme | Hesap silmede üyelik silinir, `created_by` ve `in_cart_by` null olur |
| Üyenin adı (isteğe bağlı) | `household_members.display_name` | Kaydı kimin eklediğini gösterme | Üyelikle |
| Apple kimliği | `auth.identities` | Apple ile giriş | Hesap silmeyle; Apple tarafındaki izin de iptal edilir |
| Ev adı, liste, stok ve eşyalar | `households`, `shopping_items`, `stock_*`, `belongings` | Uygulama işlevi | Ev silinince cascade |
| Finans kayıtları | `expenses`, `installment_plans`, `subscriptions`, `card_statements`, `savings_goals`, `incomes`, `budget_*` | Bütçe ve hesaplaşma | Kişisel olanlar hesap silme veya ayrılmayla; ortaklar ev silinince |

`App/PrivacyInfo.xcprivacy` bu tabloyla birlikte güncellenir. Loglarda PII yoktur: sunucu mesajları
`privacy: .private` ile loglanır.

## Dış bağımlılıklar

| Bağımlılık | Amaç | Karar |
|---|---|---|
| Supabase (Auth, PostgREST, Postgres) | Backend | [ADR-0003](../decisions/0003-supabase-backend-in-eu.md) |
| `supabase-swift` 2.55.7 (sürüm sabit) | Supabase istemcisi; yalnızca `SupabaseBackend` modülünde | [ADR-0003](../decisions/0003-supabase-backend-in-eu.md) |
| XcodeGen | `project.yml`'den Xcode projesi | [ADR-0001](../decisions/0001-native-ios-with-modular-spm-structure.md) |
| Supabase CLI + Docker | Yerel yığın, migration ve pgTAP testleri | [ADR-0002](../decisions/0002-single-verify-entry-point-and-ci.md) |
