# ORTAM 0.17 — Canlı Entegrasyon Durumu

Bu belge kaynak kodda tamamlanan işlerle, sahibinin harici hizmet hesabında
yapması gereken dağıtım adımlarını birbirinden ayırır.

## Kaynakta tamamlanan ve yerel olarak doğrulananlar

- Flutter statik analizi, otomatik test paketi ve release web derlemesi.
- Spotify OAuth Authorization Code + PKCE, güvenli token saklama/yenileme ve
  sanatçı, parça, tür senkronizasyonu.
- Steam OpenID doğrulaması, profil ve oynama süresi senkronizasyonu; gizli profil
  durumu ve manuel yedek akışı.
- Doğrulanmış Letterboxd profil bağlantısı ve TMDB tabanlı film, yönetmen, tür,
  tema verileri.
- Kaynak bazlı zevk benzerliği, yetersiz veride yüzde göstermeme, Plus kaynak ve
  minimum skor ayarları.
- İki taraflı eşleşme onayı, Supabase Realtime sohbet/bildirim/arkadaş/topluluk
  güncellemeleri ve süre dolumu temizliği.
- Sağlayıcıdan bağımsız arama gateway'i, sağlık/kota kontrolü, A/B/C başlangıç
  failover'ı ve uygulama içi gerçek mikrofon/kamera web istemcisi.

## Dağıtım sahibinin tamamlaması gereken dış yapılandırma

Kaynak kod tek başına üçüncü taraf hesapları, mağaza ürünlerini veya bulut
projelerini oluşturamaz. Canlı ortam açılmadan önce:

- `0001`–`0019` Supabase migration zinciri ve tüm Edge Function'lar projeye
  deploy edilmelidir.
- Spotify geliştirici uygulaması, Steam Web API anahtarı ve TMDB erişim token'ı
  secret olarak tanımlanmalıdır.
- En az bir çağrı sağlayıcısı ve tarafsız `CALL_MEDIA_CLIENT_URL` kurulmalıdır;
  B/C sağlayıcıları gerçek kesinti failover'ı için önerilir.
- Google Play/App Store ürünleri ile sunucu receipt doğrulama kimlik bilgileri
  mağaza konsollarında oluşturulmalıdır. UI canlı fiyatı mağazadan okur; istemci
  kendi kendine Plus yetkisi vermez.
- Firebase projesi, Android `google-services.json`, web config ve VAPID anahtarı
  ilgili dağıtım ortamına eklenmelidir.
- Android/iOS imzalama, alan adı, mağaza gizlilik beyanları ve KVKK metni gerçek
  işletme bilgileriyle tamamlanmalıdır.

Bu maddeler eksikken uygulama demo veya yapılandırma-eksik durumunu açıkça
gösterir; sahte bağlantı, satın alma, senkronizasyon yüzdesi ya da medya başarısı
üretmez.
