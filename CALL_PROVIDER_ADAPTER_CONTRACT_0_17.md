# ORTAM Call Provider Adapter Contract 0.17

ORTAM Edge Function doğrudan belirli bir medya markasına bağlanmaz. Her sağlayıcı için ORTAM'ın kontrol ettiği üç HTTPS adapter endpoint'i beklenir.

## Secrets

```text
CALL_PROVIDER_A_KEY
CALL_PROVIDER_A_CREATE_URL
CALL_PROVIDER_A_JOIN_URL
CALL_PROVIDER_A_END_URL
CALL_PROVIDER_A_TOKEN
```

Aynı alanlar B ve C için de tanımlanabilir. Token yalnız Edge Function secret olarak saklanır.

## CREATE endpoint

### İstek

```json
{
  "external_call_id": "uuid",
  "room_id": "conversation uuid",
  "call_type": "audio|video",
  "caller_id": "uuid",
  "receiver_id": "uuid"
}
```

Header:

```text
Authorization: Bearer <adapter secret>
Content-Type: application/json
```

### Başarılı cevap

```json
{
  "provider_session_id": "opaque provider room id",
  "join_token": "opaque caller token"
}
```

`join_token` yerine `join_url` kabul edilir. Provider adı istemciye dönmez.

## JOIN endpoint

### İstek

```json
{
  "external_call_id": "uuid",
  "provider_session_id": "opaque provider room id",
  "participant_id": "receiver uuid",
  "role": "receiver"
}
```

### Cevap

```json
{
  "join_token": "opaque receiver token"
}
```

veya `join_url`.

## END endpoint

```json
{
  "external_call_id": "uuid",
  "provider_session_id": "opaque provider room id"
}
```

2xx cevap yeterlidir. END başarısız olsa bile ORTAM çağrıyı kendi veritabanında sona erdirir.

## Failover kuralları

- 402 veya 429: ücretsiz kota kullanılamıyor olarak işaretlenir.
- Diğer provider hataları: failure count artar ve provider sağlıksız kabul edilebilir.
- Sonraki sağlıklı, enabled ve free_quota_available provider denenir.
- Hiçbiri uygun değilse arama ücretliye geçirilmez; genel hata döner.
- Yeni çağrı başka sağlayıcıda başlayabilir. Devam eden medya oturumunun kesintisiz taşınması bu kontratın parçası değildir.

## Flutter medya istemcisi

Gateway sağlayıcı token'ını veya adını Flutter'a açmaz. Yapılandırılmış HTTPS
`CALL_MEDIA_CLIENT_URL`, opaque katılım bilgisiyle uygulama içindeki izole medya
görünümünde açılır. Mikrofon, kamera ve hoparlör kontrolleri
`window.ORTAMCallBridge` üzerinden bu tarafsız istemciye iletilir.
