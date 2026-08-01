# ORTAM 0.17 — Kanonik Birleşik Sürüm

Bu klasör, daha önce ayrı yamalar halinde geliştirilen ORTAM kod tabanının tek bir kanonik sürümde birleştirilmiş halidir. Sürüm numarası `0.17.0+17`'dir.

## Bu pakette fiziksel olarak bulunan ana kapsam

- Tekli, Duo, Uni ve Semt ürün akışları
- Supabase-first canlı backend katmanı ve migration zinciri
- Karşılıklı Tekli sohbet açma onayı
- Semt altında Açık Topluluk ve Tüm Planlar
- Sohbet arşivi geçişi, mesaj menüsü, gerçek durum makbuzları için veri kontratı
- Sohbet üst alanında saydam genel sohbet kuralları
- Profil düzenleme kartı ve ücretsiz profil bağlantı kartları
- Spotify, Letterboxd, Steam, Instagram, X ve web sitesi kartları
- Ücretsiz manuel müzik, film ve oyun zevki girişi
- ORTAM Plus için Benzer Zevklere Göre Eşleşme ayarları
- Tekli kartının sağ üstünde küçük Zevk Eşleşmesi durum etiketi
- Ağırlıklı ve deterministik zevk benzerliği SQL motoru
- Sesli/görüntülü arama daveti, kabul/red, durum senkronizasyonu ve sağlayıcı failover gateway'i
- Profil, bildirim, arkadaşlık, plan moderasyonu, açık topluluk ve Plus temel altyapıları

## Önemli gerçeklik sınırı

Bu paket, uygulama kodunu ve canlı servis kontratlarını içerir; ancak bu çalışma ortamında Flutter/Dart SDK bulunmadığı için burada `flutter analyze`, `flutter test` ve `flutter build web` çalıştırılamadı. Paket üzerinde yerel import, Dart sözdizim denge, JSON/YAML, kritik ürün kontratı, SQL delimiter/güvenlik ve yeni Edge Function TypeScript kontrolleri yapıldı.

Gerçek kabul için Windows bilgisayarında:

```bat
cd /d C:\ORTAM
VERIFY_0_17_CANONICAL.bat
```

Başarılı olursa demo web sürümü:

```bat
RUN_WEB.bat
```

Canlı Supabase ile çalıştırmak için `ORTAM_LIVE_ENV_0_17.example.bat` dosyasını kopyalayıp `ORTAM_LIVE_ENV_0_17.bat` olarak kaydet, yalnız public istemci değerlerini doldur ve:

```bat
RUN_LIVE_WEB_0_17.bat
```

## Belgeler

- `docs/ORTAM_CANONICAL_PRODUCT_SCOPE_0_17.md`: tek ürün kaynağı
- `docs/ORTAM_CANONICAL_STATUS_0_17.json`: makinece okunabilir durum
- `ORTAM_0_17_TEST_PLAN.md`: kabul senaryoları
- `LIVE_INTEGRATION_LIMITATIONS_0_17.md`: açık gerçek sınırlamalar
- `DEPLOY_SUPABASE_0_17.md`: canlı backend kurulum sırası
- `CALL_PROVIDER_ADAPTER_CONTRACT_0_17.md`: arama sağlayıcısı adaptör kontratı
- `STATIC_VALIDATION_0_17.txt`: bu ortamda yapılan kontroller
- `FILE_MANIFEST_0_17.txt`: paket dosya listesi
- `SHA256SUMS_0_17.txt`: dosya bütünlük özetleri

## Güvenlik

- Service-role, arama sağlayıcısı tokenları ve mağaza doğrulama anahtarları Flutter içine konmaz.
- Gerçek sırlar `.env.example` içinde yoktur.
- Profil kartı ve zevk yazımları sunucu tarafı doğrulama/RPC üzerinden yapılır.
- Arama sağlayıcısı adı normal kullanıcı arayüzünde gösterilmez; gerekli veri işleyicileri gizlilik/KVKK metinlerinde açıklanmalıdır.
