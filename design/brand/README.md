# Monduo marka dosyaları

Uygulama bu klasörü derlemez; buradakiler ana kopyalardır.

| Klasör | İçerik |
|---|---|
| `logo/` | `yatay`, `dikey`, `sembol`, `yazi`; SVG ve PDF. Yazılar eğriye çevrili, font gerekmez |
| `icon/` | İkonun düz SVG kaynakları; `kucuk-boy` çizimleri 40 px ve altı için |
| `web/` | Favicon, PWA, `apple-touch-icon`, profil, kapak ve paylaşım görselleri |
| `renkler.json` | Uygulama paleti: açık, koyu ve yüksek kontrast değerleri |
| `temalar.json` | Ayarlar'da seçilen ek temaların renkleri; gelir, gider ve uyarı renkleri her temada aynıdır |

Uygulamadaki karşılıkları: `App/AppIcon.icon` (Icon Composer ile açılır) ve `DesignSystem`
içindeki `Colors.xcassets` ile `Logos.xcassets`.

**Logo çeşitleri:** `acik-zemin` beyaz ve açık renklerin, `koyu-zemin` petrol ve koyu renklerin,
`turuncu-zemin` `#FF4F16` üstünde; `tek-renk` fatura, kaşe, kazıma için.

## Renkler

| Ad | Hex | RGB |
|---|---|---|
| Petrol | `#12343B` | 18 52 59 |
| Turuncu | `#FF4F16` | 255 79 22 |
| Buz | `#E9EEF0` | 233 238 240 |
| Koyu petrol | `#0A1F24` | 10 31 36 |
| Beyaz | `#FFFFFF` | 255 255 255 |

## Kurallar

- Logonun çevresinde en az bir jeton çapı boş alan bırakılır.
- En küçük boy: yatay logo 96 px / 25 mm, dikey 64 px / 18 mm, sembol 16 px / 5 mm.
- PDF'ler RGB'dir. Baskıda CMYK/Pantone karşılığı matbaa provasıyla belirlenir.
