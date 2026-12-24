# App Store kaydı

App Store Connect'e girilecek metinler ve cevaplar. Uygulamanın yaptığı değişince bu dosya da
güncellenir; burada yalnızca 1.0'da gerçekten çalışan özellikler yazılıdır.

## Kayıt bilgileri

| Alan | Değer |
|---|---|
| Bundle ID | `com.monduoapp.monduo` |
| SKU | `monduo-ios` |
| Birincil dil | Türkçe; ikinci dil İngilizce (Birleşik Krallık) |
| Kategori | Finans; ikincil: Yaşam Tarzı (App Store'da "ev yönetimi" kategorisi yok, en yakını bu) |
| Fiyat | Ücretsiz, uygulama içi satın alma yok |
| Ülkeler | Türkiye ile başlanır; DSA tacir durumu AB dışında da beyan edilir |
| Gizlilik politikası | tr `https://monduoapp.com/gizlilik`, en `https://monduoapp.com/en/privacy` |
| Destek | tr `https://monduoapp.com/destek`, en `https://monduoapp.com/en/support` |
| Telif | 2026 Doğancan Kalıpçılar |
| Ekran görüntüleri | [design/app-store](../../design/app-store) (6,9", 1260 × 2736, tr + en) |

## Türkçe

**Ad (30):** Monduo: Finans ve Ev Yönetimi

**Alt başlık (30):** Alışveriş, stok ve harcama

**Anahtar kelimeler (100):** `market,liste,bütçe,aile,gider,gelir,taksit,abonelik,fatura,ortak,eşya,garanti,birikim,maaş,takip`

**Tanıtım metni (170):** Alışveriş listesi, evdeki stok ve ortak bütçe tek yerde. Evinizi kurun, ailenizi bir kodla davet edin; eklediğiniz her şey herkeste görünsün.

**Açıklama:**

```text
Monduo, evin işlerini aileyle birlikte yürütmek için: ne alınacak, evde ne kaldı, bu ay ne harcandı.

ORTAK ALIŞVERİŞ LİSTESİ
• “2 litre süt” yazın; miktar ve reyon kendiliğinden ayrılır.
• Evdeki herkes aynı listeyi görür.
• İnternet yokken de çalışır, bağlanınca eşitlenir.

EVDEKİ STOK VE EŞYALAR
• Bitmesini istemediğiniz ürünleri ekleyin; azalınca Bugün ekranında görün, tek dokunuşla listeye alın.
• Eşyaların yerini ve garanti bitişini kaydedin, aradığınızda bulun.

AİLE BÜTÇESİ
• Harcamayı birkaç saniyede girin, kategorilere limit koyun.
• Taksitler, abonelikler, faturalar ve kart ekstreleri tek yerde.
• Banka ve nakit hesaplarınızın bakiyesini elle takip edin, aralarında transfer yazın.
• Sonraki maaşa kadar günde ne harcanabileceğini, hesaplardaki paranın hangi gün en aza ineceğini görün.
• Ortak harcamalarda kimin kime ne kadar ödeyeceğini görün, ödeşince kaydedin.
• Birikim hedefleri belirleyin.

SİZE AİT
• Kişisel harcamalarınızı evdeki diğer üyeler görmez.
• Tutarları tek dokunuşla gizleyin, uygulamayı Face ID ile kilitleyin.
• Kendi iCloud'unuza yedekleyin, gerektiğinde geri yükleyin.
• Beş tema, açık ve koyu görünüm.
• Verilerinizi dışa aktarın, hesabınızı uygulamanın içinden silin.
• Reklam ve takip yok. Banka hesabınıza bağlanmaz.

Monduo Türkçe ve İngilizcedir. Tutarlar Türk lirasıdır.
```

**Yenilikler:** İlk sürüm.

## English

**Name (30):** Monduo: Finance & Home

**Subtitle (30):** Shopping, supplies, spending

**Keywords (100):** `grocery,list,budget,family,expense,tracker,bills,subscriptions,shared,household,pantry,savings`

**Promotional text (170):** Your shopping list, home supplies and shared budget in one place. Set up your home, invite your family with a code, and everyone sees the same thing.

**Description:**

```text
Monduo helps a family run the home together: what to buy, what is left, and what was spent this month.

SHARED SHOPPING LIST
• Type “2 litres milk”; the quantity and the aisle are sorted out for you.
• Everyone at home sees the same list.
• Works offline and syncs when you are back online.

SUPPLIES AND BELONGINGS
• Add what you don't want to run out of; see it on Today when it runs low and add it to the list with one tap.
• Save where things are and when their warranty ends, and find them by searching.

FAMILY BUDGET
• Add spending in seconds and set limits for categories.
• Instalments, subscriptions, bills and card statements in one place.
• Keep the balances of your bank and cash accounts by hand, and record transfers between them.
• See what you can spend per day until the next payday, and on which day the money in your accounts is lowest.
• See who owes whom for shared spending, and record it when you settle up.
• Set savings goals.

YOURS
• Other members don't see your personal spending.
• Hide amounts with one tap and lock the app with Face ID.
• Back up to your own iCloud and restore when you need to.
• Five themes, in light and dark.
• Export your data, and delete your account inside the app.
• No ads and no tracking. Your bank account is never connected.

Monduo is in Turkish and English. Amounts are in Turkish lira.
```

**What's new:** First release.

## Gizlilik etiketleri

Takip (tracking): **Hayır**. Aşağıdakilerin hepsi "kullanıcıyla ilişkili", tek amaç "Uygulama işlevi".
`App/PrivacyInfo.xcprivacy` ile aynıdır.

| App Store Connect başlığı | Veri |
|---|---|
| İletişim bilgileri › E-posta adresi | Hesap (Apple ile girişte gelir) |
| İletişim bilgileri › Ad | Evde görünen ad |
| Tanımlayıcılar › Kullanıcı kimliği | Hesap |
| Finansal bilgiler › Diğer finansal bilgiler | Harcama, gelir, bütçe kayıtları |
| Kullanıcı içeriği › Diğer kullanıcı içeriği | Liste, stok, eşyalar |

Toplanmayanlar: konum, kişiler, fotoğraf, kullanım verisi, tanılama, reklam verisi, ödeme bilgisi.

## Yaş derecelendirmesi

Bütün içerik sorularına **Yok**; sınırsız web erişimi, mesajlaşma, reklam, kumar, sağlık içeriği
**Hayır**. Konum paylaşımı (Shared Location) ve flört/ilişki (Dating and Relationships): **Hayır**. Sosyal medya özelliği
(Social Media): **Hayır**; akış, takipçi, sohbet ya da herkese açık paylaşım yoktur. Liste ve harcamalar yalnızca davetle girilen evin üyelerine görünür, herkese açık içerik
yoktur. Beklenen sonuç: **4+**.

## Diğer beyanlar

- **Şifreleme:** yalnızca sistemin HTTPS'i; `ITSAppUsesNonExemptEncryption` `false`, ek belge yok.
- **Üçüncü taraf içerik:** yok. **Düzenlenen tıbbi cihaz:** hayır.
- **iCloud yedeği:** kullanıcının kendi iCloud Drive'ına yazılır, geliştirici erişemez; gizlilik etiketinde ayrı bir veri türü gerektirmez.
- **Finansal hizmet:** ödeme, kredi, yatırım ya da banka bağlantısı yok; yalnızca elle tutulan kayıt.

## İnceleme notu (App Review)

```text
Monduo is a shared household organiser: shopping list, supplies and a manually kept budget.

Signing in: tap "Continue with Apple", the only way to sign in. No demo account is needed; a new account can create a home in
a few seconds and sees every feature. The name shown to other members is optional.

Family sharing: Today > family button > Invite a member creates a code. A second account can join
with "Join with an invite code" on the first screen.

Account deletion: Today > gear button (Settings) > Delete Account.

Backups: Settings > iCloud backup writes a file to the user's own iCloud Drive. Optional; needs iCloud Drive on the device.

The app does not connect to banks, process payments or give financial advice. Notifications are
optional, local, and only announce payment days that the user entered.

External services: Supabase (accounts and data, hosted in the EU), Apple (sign-in, optional backup in the user's own iCloud). No analytics, ads or AI.
The app works the same in every region; amounts are in Turkish lira.
```

## Göndermeden önce

- [x] Apple ile giriş ve hesap silme gerçek bir iPhone'da, canlı sunucuyla denendi (FR-002, 2026-12-23). İnceleme notu buna dayanır.
- [x] E-posta girişi mağaza derlemesinde gizli ([ADR-0011](../decisions/0011-apple-only-sign-in-for-1-0.md)).
- [x] Güncel destek ve gizlilik sayfaları yayında.
- [x] iOS 26 simülatöründe ekranlar görüldü (ADR-0007).
- [ ] iCloud yedeği, geri yükleme ve Face ID kilidi gerçek bir iPhone'da denendi.
- [ ] Gerçek iPhone'da çekilmiş kısa ekran kaydı inceleme notuna eklendi (giriş, ev kurma, hesap silme).
- [ ] TestFlight derlemesi canlı sunucuyla açıldı.
- [ ] DSA tacir durumu beyan edildi (AB'de yayınlanmasa da yeni uygulama göndermek için gerekir).
