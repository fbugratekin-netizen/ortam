# ORTAM 0.17 — Supabase Canlı Kurulum Sırası

Bu işlemler kullanıcının kendi ücretsiz Supabase projesinde yapılır. Service-role değerini Flutter uygulamasına veya public Git deposuna koyma.

## 1. Supabase CLI oturumu

İlk kez kullanıyorsan proje klasöründe CLI yapılandırmasını oluştur:

```bat
cd /d C:\ORTAM
supabase init
```

Ardından oturum aç:

```bat
supabase login
```

Projeyi bağla:

```bat
cd /d C:\ORTAM
supabase link --project-ref SENIN_PROJECT_REF
```

## 2. Migration'ları sırayla uygula

```bat
supabase db push
```

`0001`–`0019` zincirinin tamamı uygulanmalıdır. Eski bir DB üzerinde elle seçilmiş migration çalıştırma; önce yedek al.

## 3. Function secrets

`supabase/functions/.env.example` alanlarını gerçek değerlerle Supabase secret olarak tanımla. Örnek:

```bat
supabase secrets set SUPABASE_URL=https://PROJECT.supabase.co
supabase secrets set SUPABASE_ANON_KEY=PUBLIC_ANON_KEY
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=SECRET_SERVICE_ROLE_KEY
supabase secrets set SPOTIFY_CLIENT_ID=SPOTIFY_CLIENT_ID
supabase secrets set SPOTIFY_CLIENT_SECRET=SPOTIFY_CLIENT_SECRET
supabase secrets set STEAM_WEB_API_KEY=STEAM_WEB_API_KEY
supabase secrets set TMDB_READ_ACCESS_TOKEN=TMDB_READ_ACCESS_TOKEN
supabase secrets set EXTERNAL_AUTH_REDIRECT_ORIGINS=https://alan-adin.example,ortam://oauth
supabase secrets set CALL_MEDIA_CLIENT_URL=https://arama-istemcisi.example/room
supabase secrets set CALL_MEDIA_ALLOWED_ORIGINS=https://arama-istemcisi.example
```

Arama sağlayıcılarından en az biri için `CALL_PROVIDER_A_CREATE_URL`,
`CALL_PROVIDER_A_JOIN_URL`, `CALL_PROVIDER_A_END_URL`, isteğe bağlı
`CALL_PROVIDER_A_HEALTH_URL` ve sağlayıcının `KEY`/`TOKEN` secret'larını tanımla.
Yedek sağlayıcılar aynı şemayla `B` ve `C` öneklerini kullanır. Bu değerler
istemciye gönderilmez.

## 4. Edge Functions

```bat
supabase functions deploy delete-account
supabase functions deploy dispatch-notification
supabase functions deploy verify-plus-purchase
supabase functions deploy taste-sync
supabase functions deploy external-account-auth
supabase functions deploy external-account-sync
supabase functions deploy letterboxd-profile
supabase functions deploy movie-taste
supabase functions deploy call-gateway
supabase functions deploy call-action
```

## 5. Realtime

Migration zinciri gerekli tabloları `supabase_realtime` publication'a ekler. Dashboard'dan şu tabloların Realtime durumunu doğrula:

- single_search_queue
- single_match_approvals
- call_sessions
- conversations
- conversation_members
- messages
- message_receipts
- notifications
- friend_requests
- friendships
- campus_posts
- city_events

## 6. Web istemcisi public config

`ORTAM_LIVE_ENV_0_17.example.bat` dosyasını `ORTAM_LIVE_ENV_0_17.bat` olarak kopyala. Yalnız URL ve publishable/anon gibi public istemci değerlerini doldur. Service-role koyma.

```bat
RUN_LIVE_WEB_0_17.bat
```

## 7. İki hesaplı kabul

- İki ayrı tarayıcı profili veya cihaz
- İki gerçek Supabase hesabı
- Tekli aramaya iki taraftan katılım
- İlk onayın sohbet açmaması
- İkinci onayın conversation oluşturması
- Profil kartı yazma/okuma
- Spotify PKCE, Steam OpenID ve Letterboxd profil doğrulaması
- Spotify/Steam senkronizasyonu, TMDB film seçimi ve güvenilir skor
- Gelen arama daveti/reddetme durumu

## 8. Üretim öncesi

- RLS ve RPC yetkilerini Supabase SQL editor'da yeniden denetle
- KVKK/gizlilik metnini üçüncü taraf işleyicilerle güncelle
- Rate limit ve abuse testleri
- Google Play receipt doğrulama
- Sağlayıcı A/B geçişi, sağlık kontrolü ve gerçek medya izinleri
- PostGIS mesafe sorgusu
