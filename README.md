<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/brand/logo/yatay/monduo-yatay-koyu-zemin.svg">
    <img src="design/brand/logo/yatay/monduo-yatay-acik-zemin.svg" alt="Monduo" width="320">
  </picture>
</p>

<p align="center">
  Evin bütçesi, stokları, eşyaları ve ortak alışverişi tek bir iPhone uygulamasında.
</p>

<p align="center">
  <a href="https://github.com/doancan/monduo/actions/workflows/ci.yml"><img src="https://github.com/doancan/monduo/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI durumu"></a>
</p>

Monduo, bir evi birlikte yöneten ailelerin finansını, stoklarını, eşyalarını, alışveriş listesini ve
hatırlatıcılarını bir araya getirir. Ev verisi üyeler arasında ortaktır, kişisel harcamaları yalnızca
sahibi görür.

> **Durum:** Geliştirme aşamasında, App Store'da henüz yok. Web sitesi: [monduoapp.com](https://monduoapp.com).

## Özellikler

| Alan | Kapsam | Durum |
|---|---|---|
| Hesap ve ev | Apple ile parolasız giriş, ev kurma, hesabı uygulamadan silme | Çalışıyor |
| Aile | Davet kodu, roller, üye çıkarma ve ayrılma | Çalışıyor |
| Alışveriş | Ortak liste; miktar, reyon, sepet, stoğa ve bütçeye aktarma | Çalışıyor |
| Finans | Ortak bütçe, taksit, abonelik, kart ekstresi, birikim, hesaplaşma tutarı | Çalışıyor |
| Stok ve eşyalar | Azalan ürünler, eşyanın yeri, satın alma ve garanti | Çalışıyor |
| Hatırlatıcılar | Ödeme günleri ve biten garantiler (telefonda kurulur) | Çalışıyor |
| Çevrimdışı kullanım | Değişiklikler telefonda bekler, bağlanınca gönderilir | Çalışıyor |
| Apple ile giriş | Kod ve sunucu ayarı hazır | Deneniyor |
| Belgeler, görevler | Garanti belgeleri, ev görevleri | Planlandı |

Ayrıntılı durum ve yol haritası: [docs/README.md](docs/README.md).

## Teknoloji

- **iOS:** Swift 6 (strict concurrency), SwiftUI, iOS 26 ve üzeri. Türkçe ve İngilizce.
- **Backend:** Supabase (Postgres 17, Auth, PostgREST). Her evin verisi Row Level Security ile ayrılır.
- **Araçlar:** XcodeGen, Swift Testing, pgTAP, GitHub Actions.

Modüller, veri akışı ve şema: [docs/architecture/overview.md](docs/architecture/overview.md).

## Kurulum

**Gereksinimler:** Xcode 27.2, çalışan bir Docker ve şu araçlar:

```sh
brew install xcodegen supabase/tap/supabase
```

**İlk çalıştırma:**

```sh
make setup          # araçları kontrol eder, Swift paketlerini indirir
make db-start       # yerel Supabase'i başlatır
make local-config   # Config/Local.xcconfig dosyasını yazar
make run            # uygulamayı simülatörde açar
```

E-posta girişi yalnızca Debug derlemesinde görünür. Yerelde e-posta gönderilmez; giriş kodunu http://127.0.0.1:54724 adresindeki Mailpit'ten okuyun.

Sunucu adresi, publishable key, Apple takımı ve bundle id `Config/Local.xcconfig` dosyasından gelir.
Bu dosya git'e girmez, örneği `Config/Local.xcconfig.example`'dır.

## Doğrulama

| Komut | Ne yapar | CI |
|---|---|---|
| `make verify` | Format kontrolü, strict derleme, paket ve app testleri | Evet |
| `make verify-db` | Migration'ları sıfırdan uygular, pgTAP yetki testlerini çalıştırır | Evet |
| `make verify-security` | Git geçmişinde secret arar (gitleaks ya da Docker) | Evet |
| `make verify-client-requests` | `verify-db` ve uygulamanın gönderdiği, kayda alınmış istekleri yerel Supabase'e gönderip sonucu denetler | Evet |
| `make verify-integration` | `verify-db` ve yerel Supabase'e karşı uçtan uca testler | Hayır ([TD-001](docs/architecture/tech-debt.md)) |

Tüm hedefler için `make help`.

## Proje yapısı

```
App/                   iOS uygulaması: başlatma, kök akış, yapılandırma, ikon
AppTests/              uygulama testleri
Packages/AppModules/   Swift modülleri: Core, DesignSystem, SupabaseBackend, özellik modülleri
supabase/              migration'lar, veritabanı testleri, e-posta şablonu
Config/                derleme ayarları
site/                  web sitesi: monduoapp.com
design/brand/          logo, ikon ve renklerin ana dosyaları
docs/                  ürün, mimari, kararlar ve planlar
project.yml            Xcode projesinin kaynağı (.xcodeproj üretilir, commit'lenmez)
Makefile               kurulum, çalıştırma ve doğrulama komutları
```

## Dokümantasyon

- [Ürün vizyonu](docs/product/vision.md) ve [gereksinimler](docs/product/requirements.md)
- [Mimari](docs/architecture/overview.md) ve [kod konvansiyonları](docs/architecture/conventions.md)
- [Mimari kararlar](docs/decisions/)
- [Marka dosyaları](design/brand/README.md)

## Lisans

© 2026 Doğancan Kalıpçılar. Tüm hakları saklıdır. Kod yalnızca görüntülenebilir; yazılı izin olmadan
kullanılamaz, kopyalanamaz, değiştirilemez ya da dağıtılamaz. Ayrıntılar: [LICENSE](LICENSE).
