# Teknik borç

Bilinçli olarak kabul edilmiş borçlar. Kayıtsız borç yoktur. Geri ödenen satır silinir; tarihçe
git'te kalır.

| ID | Borç | Etki | Geri ödeme koşulu | Sahibi |
|---|---|---|---|---|
| TD-001 | Swift entegrasyon testleri (`make verify-integration`) CI'da çalışmıyor; GitHub'ın macOS runner'larında Docker yok. CI yalnızca pgTAP (`verify-db`) ve unit/app testlerini çalıştırıyor | Orta: adapter ile şema arasındaki uyumsuzluk yalnızca yerelde yakalanır | Docker'lı self-hosted macOS runner ya da adapter'ın Linux'ta derlenmesi; en geç ilk TestFlight build'inden önce | Doğancan |
| TD-003 | CI, GitHub'ın `macos-26` imajında Xcode 27 olmadığı için en yeni Xcode 26.x ile derliyor; App Store derlemesi (iOS 27 SDK) yalnızca yerelde doğrulanıyor | Orta: iOS 27 SDK'ya özgü bir derleme hatası CI'da yakalanmaz (iOS 26 uyumluluğu ise yakalanır) | GitHub imajına Xcode 27 eklendiğinde CI kendiliğinden geçer ve `#if compiler(>=6.4)` sarmaları kaldırılır; en geç Nisan 2027 App Store şartından önce kontrol edilir | Doğancan |
| TD-006 | `ShoppingFeature` ve `SupabaseShoppingListRepository` uygulamada kullanılmıyor; ortak liste `DashboardFeature`'da. Entegrasyon testleri hâlâ eski adapter'ı deniyor | Düşük: ölü kod | Entegrasyon testleri `HouseholdDataRepository`'ye taşınınca ikisi de silinir | Doğancan |
| TD-007 | Mevcut bir kayıt düzenlenince bütün satır yazılıyor; iki üye aynı kaydı aynı anda düzenlerse sonuncusu kalır, başka üyenin sildiği kayıt geri gelebilir | Orta: yalnızca eşzamanlı düzenlemede görülür (stok adedi ve bütçe ayarları etkilenmez) | Düzenlemeler yalnızca değişen alanlarla `UPDATE` olarak gönderilir | Doğancan |
| TD-008 | Tasarımda olup gerçek evde gizlenen bölümler: "Eşimle" görünürlüğü, bütçe yöntemi seçimi, eşya belgeleri, ayrıntılı bildirim tercihleri | Orta: ilk sürümün kapsamı dar kalır; gizli oldukları için yanıltmazlar | Her biri sunucu alanı ve pgTAP testiyle birlikte açılır | Doğancan |
| TD-009 | Bölüşüm oranı tek değer; değişince geçmiş aylar da yeni oranla hesaplanır, kapanmış hesap yeniden açılabilir | Orta: ayar ekranında yazıyor, ama eski hesap değişir | Oranın geçerlilik tarihi sunucuda tutulduğunda | Doğancan |
| TD-010 | Listedeki bir ürünün stok bağlantısı yalnızca eklenirken gönderiliyor; stoğa sonradan eklenen aynı adlı ürün, bekleyen satıra bağlanmıyor | Düşük: alışveriş bitince stok elle artırılır | `editListItem` bağlantıyı da taşıdığında | Doğancan |
| TD-011 | Üç ya da daha fazla yetişkinli evde biri ayrılınca ortak giderler kalanlar arasında yeniden bölünüyor, ayrılanın ödemeleri düşüyor; kalanların borcu değişebilir | Orta: iki kişilik evi etkilemez | Pay, üye ayrılırken gider başına sabitlendiğinde | Doğancan |
| TD-012 | Aynı sepet iki telefonda bitirilirken biri o ürünün stoğunu elle de değiştirirse iki hareketten yalnızca ilk gelen sayılır; elle yapılan düzeltme kaybolabilir | Düşük: saniyeler içinde denk gelmesi gerekir, miktar elle düzeltilir | Sepetten gelen miktar ayrı hareket olarak yazıldığında | Doğancan |
| TD-013 | Geri alma beklerken stok elle değişir, ardından telefona yazma başarısız olur (disk dolu), gönderim başarılı olur ve uygulama kapanırsa hareket ikinci kez gönderilir; her karşılaştırma harekete yeni kimlik veriyor | Düşük: dört olayın üst üste gelmesi gerekir | Telefona yazılan kuyruk gönderimde yeniden kullanıldığında | Doğancan |
