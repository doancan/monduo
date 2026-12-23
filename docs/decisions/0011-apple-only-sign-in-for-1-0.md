# 0011. 1.0'da yalnızca Apple ile giriş

- **Durum:** Kabul
- **Tarih:** 2026-12-23

## Bağlam

Giriş kodları Cloudflare'in ücretsiz planında yalnızca hesapta doğrulanmış adreslere ulaşıyor.
Mağazadan gelen kullanıcı ve App Review kod alamaz. Ücretli plan şimdilik alınmayacak.

## Karar

- Release derlemesi yalnızca Sign in with Apple sunar. Kararın tek yeri
  `AppConfiguration.offersEmailSignIn`; uzaktan açılan bir ayar yoktur.
- E-posta kodu Debug derlemesinde kalır: yerel Supabase'e giriş ve entegrasyon testleri onu kullanır.

## Alternatifler

- **Cloudflare ücretli plan:** kod değişmez, aylık ücreti var.
- **Resend ücretsiz plan:** günde 100 e-posta; yeni sağlayıcı, DNS ve gizlilik politikası değişikliği.

## Sonuçlar

- **Olumlu:** ücret ve e-posta teslim riski yok; inceleme tek giriş yolunu dener.
- **Olumsuz:** Apple ile giriş kullanmak istemeyen kişi 1.0'a giremez.
- **Geri dönüş:** kodlar her adrese ulaşınca `offersEmailSignIn` Release'te de açılır; destek ve
  gizlilik sayfaları, inceleme notu birlikte güncellenir.
