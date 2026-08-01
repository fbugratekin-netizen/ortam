# ORTAM operasyon ve geri dönüş planı

## Ortam ayrımı

- `dev`: yerel/demo ve geliştirici Supabase projesi; Android kimliği
  `com.ortam.app.dev`.
- `staging`: `develop` dalından otomatik dağıtım; ayrı Supabase/Firebase
  projeleri ve `com.ortam.app.staging`.
- `production`: yalnız GitHub `production` environment onayıyla manuel dağıtım;
  `com.ortam.app`.

Hiçbir service-role, mağaza veya sağlayıcı anahtarı Flutter `dart-define`
alanlarına konmaz. İstemci yalnız publishable değerleri alır; sunucu anahtarları
Supabase Edge Function secrets içinde kalır.

## GitHub environment secret'ları

`staging` ve `production` için ayrı ayrı:

- `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `SUPABASE_PROJECT_REF`
- `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`
- `PUBLIC_WEB_BASE_URL`
- `FIREBASE_SERVICE_ACCOUNT`, `FIREBASE_API_KEY`, `FIREBASE_APP_ID`
- `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`
- `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_WEB_VAPID_KEY`

Spotify, Steam, TMDB, çağrı sağlayıcıları, FCM servis hesabı ve mağaza doğrulama
anahtarları Supabase secrets olarak tanımlanır.

## Migration ve geri dönüş

Production hattı migration öncesinde `supabase db dump` çıktısını 30 günlük özel
CI artifact'ı olarak saklar. Migration'lar ileri uyumlu, eklemeli hazırlanır.
Sorun halinde:

1. Yeni istemci/feature flag kapatılır.
2. Yazma trafiği bakım moduna alınır.
3. İleri düzeltme migration'ı tercih edilir.
4. Veri bozulması varsa dağıtımdan hemen önceki dump yeni, erişimi kısıtlı bir
   Supabase projesine geri yüklenip tutarlılık kontrolü yapılır; doğrulanmadan
   çalışan production veritabanının üzerine yazılmaz.

## Sağlık ve bakım

`0020_operations_maintenance_and_health.sql`, `pg_cron` ile beş dakikada bir
süresi dolmuş Single/Duo kuyruklarını, çağrıları ve davetleri kapatır; eski token,
oturum ve bildirimleri saklama süresine göre temizler. Her çalışmayı
`maintenance_runs` tablosuna kaydeder. `get_system_health()` yalnız service-role
ile izleme sistemine özet sağlık verir.

## Acil kapatma

Firebase Remote Config'te `maintenance_mode=true` tüm uzaktan kontrollü ürün
akışlarını bakım ekranına alır. `calls_enabled`, `duo_enabled`,
`city_events_enabled` ve `taste_matching_enabled` bağımsız kill-switch'lerdir.
