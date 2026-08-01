# ORTAM tamamlanma denetimi

Bu belge, 1 Ağustos 2026 tarihinde kullanıcı tarafından sağlanan iki eksik listesi ile kaynak kod denetimini tek kabul kapısında birleştirir. Eski `0.17 kanonik` etiketi tamamlanmış ürün kanıtı değildir.

## Değişmez kabul kuralı

Bir özellik ancak aşağıdakilerin tamamı varsa tamamlanmış sayılır:

1. Demo olmayan kullanıcı arayüzü ve bütün yükleniyor/boş/hata/offline durumları.
2. Kalıcı veri modeli, migration, RLS ve sunucu tarafı yetki doğrulaması.
3. Gerçek servis adaptörü; sırların istemcide bulunmaması.
4. Eşzamanlılık, tekrar deneme, idempotency ve kötüye kullanım sınırları.
5. Birim/widget/entegrasyon testi ve ilgili gerçek cihaz veya iki kullanıcı kabul testi.
6. `flutter analyze`, `flutter test` ve release derlemesinin temiz geçmesi.
7. Dış hesap/anahtar/deploy gerekiyorsa gerçek ortam doğrulaması. Anahtar yokluğu başarı olarak raporlanamaz.

Yalnızca ekranda buton bulunması, SQL dosyasında isim geçmesi, yerel demo zamanlayıcısı veya metin arayan test tamamlanma kanıtı değildir. Demo ve üretim davranışı açıkça ayrılır; üretimde sahte profil, sohbet, sayaç, yüzde, fiyat, bildirim veya doğrulama durumu gösterilmez.

## Zorunlu denetim alanları

- Ortamlar, Supabase/Firebase deploy, secrets, scheduled jobs, backup/rollback, gözlemlenebilirlik ve CI/CD.
- Android/iOS kimlikleri, flavor, signing, ikon/splash, mağaza varlıkları, beta ve yayın hazırlığı.
- Localization, erişilebilirlik, responsive tasarım, golden/E2E/yük/güvenlik/zayıf ağ/düşük cihaz testleri.
- Offline kuyruk, güvenli yeniden senkronizasyon ve çok cihaz çakışma çözümü.
- Auth: Google/Apple, e-posta doğrulama, şifre sıfırlama deep linki, doğum tarihi ve sunucu tarafı 18+ kontrolü, zorunlu onboarding, sözleşme sürümleri, cihaz oturumları, askı/itiraz.
- Kimlik/selfie, üniversite e-postası/belgesi/domain doğrulaması, süre sonu/yenileme ve gerçek rozetler.
- Profil, kullanıcı adı, çoklu/kırpılmış/modere fotoğraf, tamamlama, gizlilik, veri dışa aktarma ve KVKK silme/anonimleştirme.
- Gerçek konum/PostGIS, karşılıklı tercihler, hobiler/ilgiler, aday geçmişi/cooldown, kuyruk yarışları, rate limit ve push yönlendirme.
- Spotify OAuth PKCE, Steam OpenID/library, Letterboxd profil/TMDB yedeği, güvenli senkronizasyon, kart durumları/sırası/görünürlük/eşleşme rızası, güvenilir benzerlik ve Plus ayarları.
- Duo sunucu kuyruğu, dört kullanıcı onayı/sohbeti, lobi yaşam döngüsü, davet süresi/push ve Duo moderasyonu.
- Gerçek Türkiye üniversite/fakülte/topluluk kataloğu, üyelik/rol/moderasyon, kampüs gönderi/yorum/plan/ilan/duyuru/etkinlik akışları.
- Çoklu şehir/ilçe/semt kataloğu, canlı hareketlilik, semt sohbet/ilan/durum, haritalı planlar, özel davet, arşiv/iptal/geri bildirim.
- Canlı etkinlikler, kayıt/hatırlatıcı/kapasite/arama/takvim/şikâyet; işletme hesabı ve açıkça işaretli sponsor akışı.
- Açık topluluk arama/etiket/trend/pagination, düzenleme, engel filtresi, rapor/moderasyon, spam/taciz/kişisel bilgi kontrolleri.
- Sohbet pagination, unread, presence/typing, offline gönderim/retry, kanıtlı rapor, grup yetkileri; gerçek push deep link, kanallar ve bildirim tercihleri.
- Arkadaş kullanıcı adı araması, ortak arkadaşlar, görünürlük/presence, spam sınırı, davet iptal/yenileme ve anlık block yayılımı.
- Destek takip sistemi, rapor geçmişi/sonucu/itiraz, audit log, rol sınırları, spam/bot/şüpheli aktivite ve yaptırım altyapısı.
- Google Play/App Store gerçek abonelik, dinamik fiyat, makbuz, restore/manage, grace/refund/fraud/analytics ve tüm Plus yetkilerinin sunucu tarafında uygulanması.
- Karşılıklı sohbet açma onayı/expiry/withdrawal/Realtime ve sağlayıcı bağımsız gerçek ses-görüntü medya adaptörü; gelen arama, busy/missed, sağlık/kota/failover.

## Başlangıç kanıtı

- `flutter pub get`: başarılı.
- `flutter analyze`: 0 sorun.
- `flutter test`: 51 test başarılı.
- Kaynak denetimi halen demo timer, örnek fiyat, sabit Antalya verisi, demo destek numarası, devre dışı gerçek medya ve otomatik zevk senkronizasyonu gibi üretim boşluklarını doğruluyor.

Bu belge iş ilerledikçe her alanın test kanıtına bağlantı veren ayrıntılı matrise dönüştürülecektir.
