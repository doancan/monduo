# Gereksinimler: Monduo

> Son güncelleme: 2026-12-23 · Vizyon: [vision.md](vision.md)

MVP 7 alanı kapsar (hesap/ev, finans, stok, envanter, alışveriş, hatırlatıcı, ana sayfa).
FR sayısı 7'yi aştığı için MVP, README "Sonraki adımlar"daki dikey dilimlerle teslim edilir.
Kapsamlı özellikler için geliştirmeden önce `features/` altında ayrı bir doküman yazılır.

## Fonksiyonel gereksinimler

Öncelik: MVP / Sonraki / Belki · Durum: Taslak / Onaylandı / Geliştiriliyor / Tamamlandı / İptal

### Hesap, ev ve üyelik

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-001 | E-posta ile tek kullanımlık kodla giriş | **Given** geçerli e-posta **When** kod istenir ve doğru kod girilir **Then** oturum açılır; yanlış/süresi dolmuş kodda genel hata gösterilir, hesabın varlığı sızdırılmaz | MVP | Geliştiriliyor | — |
| FR-002 | Sign in with Apple ile giriş | **Given** Apple kimliği **When** kullanıcı onaylar **Then** oturum açılır; e-posta gizleme (relay) desteklenir | MVP | Tamamlandı | — |
| FR-003 | Ev oluşturma | **Given** evi olmayan oturumlu kullanıcı **When** 1–60 karakter ad girer **Then** ev oluşur ve kullanıcı Sahip olur; boş ad reddedilir | MVP | Tamamlandı | — |
| FR-004 | Üye davet etme | **Given** Sahip/Yönetici **When** davet oluşturur **Then** tek kullanımlık, 72 saat geçerli kod/link üretilir; Üye rolü davet oluşturamaz | MVP | Tamamlandı | — |
| FR-005 | Daveti kabul etme | **Given** geçerli davet **When** oturumlu kullanıcı kabul eder **Then** eve Üye olarak eklenir; kullanılmış/süresi dolmuş/bilinmeyen kod aynı genel hatayı verir | MVP | Tamamlandı | — |
| FR-006 | Rol yönetimi ve evden çıkarma/ayrılma | **Given** Sahip **When** üyenin rolünü değiştirir veya çıkarır **Then** yetkileri hemen düşer; ayrılan üyenin kişisel kayıtları kendisiyle gider, ortak kayıtlar evde kalır ve "eski üye" olarak gösterilir; son Sahip evi terk edemez | MVP | Tamamlandı | — |
| FR-007 | Uygulama içinden hesap silme | **Given** oturumlu kullanıcı **When** silmeyi onaylar **Then** hesap ve kişisel verisi ≤ 30 gün içinde kalıcı silinir, oturumlar iptal edilir; tek Sahip olduğu ev varsa önce devir veya ev silme istenir | MVP | Tamamlandı | — |
| FR-008 | Birden fazla ev yönetimi | Arayüz ve ev değiştirici | Sonraki | Taslak | — |
| FR-009 | Çocuk hesapları ve kısıtlı roller | — | Sonraki | Taslak | — |

### Finans ve bütçe

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-010 | Gelir/gider kaydı (tutar, tarih, kategori, not, kişisel/ortak) | **Given** üye **When** tutar > 0 ve kategori ile kaydeder **Then** kayıt listede görünür; kişisel kaydı yalnızca sahibi görür (başka üye API'den de okuyamaz) | MVP | Geliştiriliyor | — |
| FR-011 | Harcama kategorileri (varsayılan set + özel) | **Given** ev **When** oluşturulur **Then** varsayılan kategoriler gelir; üye yeni kategori ekleyebilir, kullanılan kategori silinmez arşivlenir | MVP | Geliştiriliyor | — |
| FR-012 | Aylık ortak bütçe ve kategori limiti | **Given** limit tanımlı **When** ortak harcamalar limitin %80'ine/%100'üne ulaşır **Then** ana sayfada uyarı ve bildirim | MVP | Geliştiriliyor | — |
| FR-013 | Düzenli ödemeler (fatura, abonelik) | **Given** tekrar kuralı (aylık/yıllık) **When** vade yaklaşır **Then** FR-050 ile hatırlatılır; ödendi işaretlenince gider kaydı oluşur, kayıt silinince ödeme yeniden açılır | MVP | Geliştiriliyor | — |
| FR-014 | Aylık ve yıllık rapor | **Given** dönem **When** açılır **Then** kategori bazlı toplamlar; kişisel kayıtlar yalnızca sahibinin raporunda | MVP | Geliştiriliyor | — |
| FR-015 | Ay sonu harcama tahmini ve bütçeyle kıyası | spec AC-15; tahmin olduğu yazar, tavsiye vermez | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-081 | Tasarruf önerileri | — | Sonraki | Taslak | — |
| FR-016 | Güvenle harcanabilir tutar (maaşa kadar, yaklaşan ödemeler düşülmüş, kırılımı açık) | spec AC-1, AC-2 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-017 | Gelir ve üye başına maaş günü; dönem maaş döngüsüne göre | spec AC-1 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-018 | Kim ödedi, bölüşüm (%50/50 ya da gelire orantılı) ve eşler arası hesaplaşma | spec AC-5; üyeler ödediklerini kaydeder, kalan borç sonraki aya devreder ([ADR-0014](../decisions/0014-settlement-and-balance-correction.md)) | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-019 | Üç seviyeli görünürlük: Ortak / Eşimle / Kişisel | spec AC-6 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-080 | Maaşa kadar nakit: hesaplardaki paranın sonraki gelire kadar gün gün beklenen seyri | spec AC-14; yalnızca kayıtlı ödemeler düşülür, günlük harcama tahmin edilmez; FR-016 ile aynı ödeme listesinden hesaplanır | MVP | Geliştiriliyor | [spec](features/household-finance.md) |

### Ev stok yönetimi

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-020 | Stok ürünü (ad, birim, saklama yeri, minimum seviye) | **Given** üye **When** ürün ekler **Then** miktar 0 ile başlar; aynı evde aynı ad+birim tekrarlanamaz | MVP | Tamamlandı | — |
| FR-021 | Stok artırma/azaltma | **Given** ürün **When** +/- işlemi yapılır **Then** işlem hareket (delta) olarak kaydedilir; iki cihazdan eşzamanlı azaltma ikisini de korur; miktar 0'ın altına inmez | MVP | Tamamlandı | — |
| FR-022 | Minimum seviyede alışveriş önerisi | **Given** miktar ≤ minimum **When** hareket kaydedilir **Then** ürün alışveriş listesine öneri olarak düşer (otomatik eklenmez) | MVP | Geliştiriliyor | — |
| FR-023 | Stok listesi ve arama | **Given** ≥ 1 ürün **When** ad/yer ile aranır **Then** sonuç sayfalı (50) döner; boş durum gösterilir | MVP | Geliştiriliyor | — |
| FR-024 | Tüketim tahmini (bitiş tarihi) | — | Sonraki | Taslak | — |
| FR-025 | NFC/QR/fiziksel buton ile stok azaltma | — | Sonraki | Taslak | — |

### Ev envanteri ve demirbaşlar

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-030 | Eşya kaydı (ad, fotoğraf, konum: oda/dolap/çekmece/kutu) | **Given** üye **When** eşya ekler **Then** kayıt ve konum görünür; fotoğraf özel depoda, ≤ 10 MB, EXIF konum verisi silinir | MVP | Geliştiriliyor | — |
| FR-031 | Satın alma bilgisi (tarih, fiyat, mağaza) ve garanti bitişi | **Given** garanti tarihi **When** 30 gün kalır **Then** FR-050 hatırlatıcısı | MVP | Geliştiriliyor | — |
| FR-032 | Fatura/garanti belgesi ekleme (PDF/görsel) | **Given** eşya **When** belge eklenir **Then** yalnızca ev üyeleri kısa ömürlü imzalı URL ile açabilir | MVP | Onaylandı | — |
| FR-033 | Eşya arama ("HDMI kablo nerede?") | **Given** kayıtlı eşya **When** adın bir kısmı aranır **Then** eşya ve konumu listelenir | MVP | Tamamlandı | — |
| FR-034 | Servis ve bakım kayıtları | — | Sonraki | Taslak | — |

### Ortak alışveriş listesi

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-040 | Ortak listeye ürün ekleme | **Given** ev üyesi **When** 1–120 karakter adla ürün ekler **Then** ürün listede görünür ve diğer üyelerin cihazında görünür; başka evin üyesi göremez; tek satırda birkaç ürün yazılabilir, bekleyen aynı ürün ikinci kez eklenmez | MVP | Tamamlandı | — |
| FR-041 | Ürünü alındı işaretleme ve çıkarma | **Given** listede ürün **When** işaretlenir **Then** "alınanlar"a geçer; geri alınabilir | MVP | Tamamlandı | — |
| FR-042 | Alınanı stoğa aktarma | **Given** stok ürünüyle bağlı alınan ürün **When** kullanıcı onaylar **Then** stok hareketi (+miktar) oluşur | MVP | Tamamlandı | — |
| FR-043 | Alışveriş tutarını gidere aktarma | **Given** tamamlanan alışveriş **When** tutar girilip onaylanır **Then** ortak gider kaydı oluşur (Market kategorisi) | MVP | Tamamlandı | — |
| FR-044 | Çevrimdışı liste kullanımı | **Given** ağ yok **When** ürün eklenir/işaretlenir **Then** yerelde görünür, ağ gelince gönderilir; kullanıcı bekleyen değişikliği görür | MVP | Tamamlandı | — |

### Hatırlatıcılar, takvim ve ana sayfa

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-050 | Hatırlatıcı (tek seferlik/tekrarlayan) ve yerel bildirim | **Given** bildirim izni **When** zamanı gelir **Then** bildirim gösterilir; izin yoksa uygulama içi rozet | MVP | Geliştiriliyor | — |
| FR-051 | Bakım/filtre değişimi hatırlatıcısı | **Given** eşya **When** periyot tanımlanır **Then** FR-050 ile hatırlatılır | MVP | Onaylandı | — |
| FR-052 | Ev görevi atama (basit: başlık, atanan, tarih) | **Given** üye **When** görev atar **Then** atanan kişide görünür | MVP | Onaylandı | — |
| FR-053 | Gelişmiş görev yönetimi (puan, rotasyon) | — | Sonraki | Taslak | — |
| FR-060 | Ana sayfa özeti | **Given** ev **When** açılır **Then** aylık bütçe durumu, yaklaşan ödemeler, azalan stoklar, yaklaşan hatırlatıcılar; her blokta loading/error/empty | MVP | Geliştiriliyor | — |
| FR-061 | Aylık aile özeti raporu | — | Sonraki | Taslak | — |

### Akıllı özellikler

| ID | Gereksinim | Kabul kriteri (Given/When/Then) | Öncelik | Durum | Spec |
|----|------------|-------------------------------|---------|-------|------|
| FR-070 | Fiş/fatura tarama: ürünler algılanır, onayla gider + stok hareketi | — | Sonraki | Taslak | — |
| FR-071 | Eşe/üyeye anlık bildirim (üye ekledi/aldı); her üye kendi bildirimlerini seçer | spec AC-10 | MVP | Onaylandı | [spec](features/household-finance.md) |
| FR-073 | Banka SMS'inden harcama doldurma (cihazda; OTP ve reklam reddedilir) | spec AC-8 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-074 | Taksitli harcama planı (kesim döngüsüne göre, kuruş artığı ilk taksitte) | spec AC-4 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-075 | Kart ekstreleri; ekstre ödemesi gider değil transfer | spec AC-3 | MVP | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-076 | Siri/Kısayollar, Kontrol Merkezi, kilit ekranı widget'ı, Paylaş uzantısı ile giriş | Ana ekran kısayolu, Siri ve Kısayollar giriş ekranını açar; Kontrol Merkezi, widget ve Paylaş uzantısı bekliyor | Sonraki | Geliştiriliyor | [spec](features/household-finance.md) |
| FR-077 | Bütçe yöntemleri (maaş döngüsü, aylık, zarf, sıfır tabanlı) ve dashboard düzenleme | — | Sonraki | Taslak | [spec](features/household-finance.md) |
| FR-078 | Çocuk cüzdanı (harçlık), okul ödeme planı, kredi takibi | — | Sonraki | Taslak | — |
| FR-079 | Birikim hedefleri (TL, gram altın, döviz birimiyle) ve aylık taahhüt | — | Sonraki | Taslak | — |
| FR-072 | Ücretli plan (StoreKit) | — | Belki | Taslak | — |

## Non-functional requirements

| ID | Alan | Geçerli? | Hedef | Doğrulama |
|----|------|----------|-------|-----------|
| NFR-PERF | Performans bütçesi | E | Cold start < 1,5 s (iPhone 15 sınıfı); yerel listeden ilk çizim < 200 ms; API p95 < 400 ms (AB) | Instruments ölçümü her release; Supabase log p95 |
| NFR-SEC | Güvenlik | E | OWASP MASVS-L1; tüm tablolarda RLS açık; token yalnızca Keychain; davet tokenı hash'li, tek kullanımlık, 72 sa; service-role anahtarı istemcide yok | pgTAP RLS testleri (`make verify-db`); `make verify-security` (gitleaks) |
| NFR-PRIV | Gizlilik (KVKK/GDPR) | E | PII envanteri overview'da; veri AB bölgesinde; hesap silme ≤ 30 gün; log/analitikte PII yok; fotoğraf EXIF konumu silinir; `PrivacyInfo.xcprivacy` güncel | Kod incelemesi + RLS testleri + hesap silme testi |
| NFR-A11Y | Erişilebilirlik | E | VoiceOver etiketleri, Dynamic Type (AX5'e kadar kırılmadan), kontrast WCAG 2.2 AA | Model testleri + simülatörde Accessibility Inspector, release öncesi |
| NFR-I18N | i18n / l10n | E | tr + en; tüm arayüz metinleri modül String Catalog'larında (`Localizable.xcstrings`); tarih/para `FormatStyle` ile, TRY | Unit test: her catalog anahtarının tr ve en çevirisi var (`LocalizationTests`) |
| NFR-OBS | Gözlemlenebilirlik | E | `os.Logger` yapısal log, PII `.private`; crash raporu (Xcode Organizer/TestFlight); sunucu hataları Supabase loglarında correlation id ile | Release öncesi log incelemesi |
| NFR-OFF | Offline / sync | E | Tüm okumalar offline; yazmalar outbox kuyruğunda, ağ gelince idempotent gönderim; metin alanında sunucu zamanıyla son yazan kazanır; stok delta ile birleşir | Sync motoru unit testleri + çakışma senaryosu entegrasyon testi |
| NFR-REC | Hata / kurtarma (RPO/RTO) | E | RPO ≤ 24 sa (Supabase günlük yedek), RTO ≤ 8 sa; her yazma istemci üretimli UUID ile idempotent | Yedekten geri yükleme provası (runbook) beta öncesi |
| NFR-VER | Sürümleme / geri uyumluluk | E | DB migration'ları geriye uyumlu (expand → migrate → contract); en eski desteklenen app sürümü sunucuda zorlanır; SemVer | Migration incelemesi; `make verify-db` temiz kurulumda tüm migration'ları uygular |
| NFR-COST | Maliyet | E | Beta ≤ 50 $/ay (Supabase Pro 25 $ + depolama) | Aylık fatura kontrolü |
| NFR-SCALE | Ölçek | E | İlk yıl ≤ 1.000 hane, hane başına ≤ 10 üye, ≤ 50k kayıt; ev başına depolama ≤ 1 GB | Liste sorguları sayfalı (≤ 50) ve indeksli |

## Varsayımlar

| ID | Varsayım | Gerekçe | Etki | Durum |
|----|----------|---------|------|-------|
| A-001 | Ürün adı "Monduo", alan adı monduoapp.com | Ürün sahibi kararı, 2026-12-23 | Orta | Onaylandı |
| A-002 | Yalnızca iPhone, iOS 26+; tr + en; TRY | Yeni proje; Observation, typed throws ve güncel SwiftUI API'leri | Orta | Onaylandı |
| A-003 | Backend: Supabase (Postgres + RLS + Auth + Storage), AB bölgesi | Teslim hızı, DB seviyesinde tenant izolasyonu, Android SDK | Yüksek | Onaylandı |
| A-004 | Ev = tenant; roller Sahip/Yönetici/Üye; MVP'de kullanıcı tek eve üye ama şema çoklu eve hazır | Her aile ayrı bir veri alanı | Yüksek | Onaylandı |
| A-005 | Kişisel kayıtları yalnızca sahibi görür (sunucu zorlar); ayrılan üyenin kişisel verisi kendisiyle gider | Ortak evde kişisel harcama mahremiyeti | Yüksek | Onaylandı |
| A-006 | KVKK + GDPR; banka entegrasyonu yok; belgeler özel bucket + imzalı kısa ömürlü URL | Finans + belge verisi | Yüksek | Onaylandı |
| A-007 | Offline okuma + yazma kuyruğu; metinde LWW (sunucu zamanı), stokta delta | Marketteki zayıf sinyal | Yüksek | Onaylandı |
| A-008 | Tek geliştirici, son tarih yok, beta ≤ 50 $/ay, MVP'de ödeme yok | Ürün sahibi kararı | Orta | Onaylandı |
| A-009 | Başarı: 15 hanelik TestFlight betası, 6. haftada metrikler (vision.md) | Ürün sahibi kararı | Orta | Onaylandı |
| A-010 | 1.0'da giriş yalnızca Apple ile; e-posta kodu her adrese ulaşınca açılır ([ADR-0011](../decisions/0011-apple-only-sign-in-for-1-0.md)) | Ücretsiz e-posta planı yalnızca doğrulanmış adreslere gönderiyor | Orta | Onaylandı |
| A-011 | Görünürlük üç seviyeli (Ortak / Eşimle / Kişisel); A-005'i genişletir; finans defteri ADR-0009 | Prototip incelemesi | Yüksek | Onaylandı |

## Açık sorular

| ID | Soru | Sahip | Hedef tarih | Cevap / Karar |
|----|------|-------|-------------|---------------|
| Q-001 | Nihai ürün adı? Diğer adaylar: HomePlus, FamilyPlus, LifePlus, HomeFlow, Nestory | Doğancan | TestFlight betası öncesi | Kapandı 2026-12-23: Monduo |
| Q-002 | Hangi özellikler ücretsiz, hangileri ücretli? (FR-072) | Doğancan | Beta sonrası | — |
| Q-003 | Fiş tarama yöntemi: cihaz üstü (Vision) mı, sunucu/3. parti OCR mı? (FR-070) | Doğancan | FR-070 dilimi | — |
| Q-004 | Stok takibinde manuel yükü azaltmanın ilk yolu ne olacak? (FR-024/025/070) | Doğancan | Beta 6. hafta verisiyle | — |
| Q-005 | Apple Developer Team ID ve bundle id (`com.<?>.monduo`; şimdilik `app.monduo.Monduo`) | Doğancan | FR-002 dilimi | Kapandı 2026-12-23: bundle id `com.monduoapp.monduo`; Team ID `Config/Local.xcconfig` içinde tutulur |
| Q-006 | Üretim Supabase projesi kimin hesabında, hangi organizasyonda açılacak? | Doğancan | İlk TestFlight build'i | Kapandı 2026-12-23: ürün sahibinin hesabında, Frankfurt (`eu-central-1`) |
| Q-007 | Uygulamanın bilgi mimarisi, ekran akışları ve görsel dili ne olacak? | Doğancan | İlk ürün ekranlarından önce | Kapandı 2026-11-20: tasarım onaylandı → [app-experience.md](features/app-experience.md) |
| Q-008 | FinanceKit / Apple Wallet işlem erişimi Türk banka kartları için mümkün mü? | Doğancan | FR-076 dilimi | — |

## Kapsam dışı

- Banka/kart entegrasyonu, otomatik içe aktarma.
- Çoklu para birimi, Android, iPad, Apple Watch.
- Ödeme ve abonelik akışları (MVP).
