# ORTAM 0.17 Kanonik Kabul Test Planı

## A. Otomatik kabul

```bat
cd /d C:\ORTAM
VERIFY_0_17_CANONICAL.bat
```

Beklenen:

- Dependency çözümü başarılı
- `dart format` başarılı
- `flutter analyze` — no issues
- `flutter test` — all tests passed
- `flutter build web` başarılı

Herhangi bir adım başarısızsa sürüm kabul edilmiş sayılmaz.

## B. Demo web smoke test

```bat
RUN_WEB.bat
```

CMD açık kalmalı. `q`, `Ctrl+C` veya batch terminate onayı verilirse local server kapanır.

### Ana navigasyon

1. Ana Sayfa, Semt, Sohbet, Profil açılır.
2. Uni ana sayfadan açılır.
3. Geri navigasyonları doğru çalışır.

### Semt

1. Eski zaman filtresi görünmez.
2. Açık Topluluk şehir/friend satırının altında görünür.
3. Şehir etkinlikleri ayrı kalır.
4. Tüm Planlar ilk kategori olarak görünür.
5. Tüm Planlar filtreleri çalışır.

### Uni

1. Açık Topluluk görünmez.
2. Kampüs tabları, genel sohbet kartı, fakülte/topluluk kartları taşma yapmaz.

### Profil

1. Üst sağ kalem yoktur.
2. Profilini düzenle kartı ayarların başındadır.
3. Profilini düzenle ekranında Profil kartları vardır.
4. Spotify/Letterboxd/Steam kartı eklenebilir.
5. Yanlış provider domaini reddedilir.
6. Kart gizleme, silme ve sıralama çalışır.
7. Zevk profilinde müzik/film/oyun ekleme ve silme çalışır.
8. Kaydet ve yeniden aç sonrası demo verisi kalır.
9. Public profil kartına dokununca dış bağlantı açılır.

### ORTAM Plus ve zevk eşleşmesi

1. Profil > ORTAM Plus açıklamasında zevk eşleşmesi görünür.
2. Plus olmayan kullanıcı Tekli kartındaki mini etikete dokununca önce bilgi görür.
3. Bilgi ekranında ORTAM Plus al butonu bulunur.
4. Demo Plus aktifleştirilince kaynak switchleri görünür.
5. Özellik açık/kapalı etiketi Tekli kartında güncellenir.
6. En az bir kaynak olmadan özellik açılamaz.
7. Minimum skor ayarı kaydedilir.

### Tekli karşılıklı onay

1. Eşleşmeye başla.
2. Aday kartında onay ver.
3. İlk onaydan sonra sohbet açılmamalı.
4. “Karşı tarafın onayı bekleniyor” görünmeli.
5. Demo peer onayı gelince iki tik/durum görünmeli.
6. Kullanıcı ayrıca Sohbeti aç eylemine basınca oda açılmalı.
7. Başka birini ara/iptal bekleyen onayı temizlemeli.

### Sohbet

1. Aktif/Mesajlar premium tabları çalışır.
2. Arşiv ikonu arşive ve tekrar mesajlara döner.
3. Normal odada üst boş alanda saydam Genel sohbet kuralları görünür.
4. Sistem ORTAM odasında kurallar görünmez.
5. Kendi mesaj menüsünde Kendimden sil/Herkesten sil vardır.
6. Karşı taraf mesajında bildir vardır.
7. Mesaj balonu gereksiz yüksek değildir ve üç nokta overlay görünür.
8. Sesli/görüntülü ikonlar yalnız aktif 1'e 1 odada görünür.

### Arama durumu

1. Demo sesli/görüntülü ekranı açılır.
2. Kabul/red/bitir durumları crash üretmez.
3. UI sağlayıcı markası göstermez.
4. Ekran gerçek medyanın demo/geliştirme paketinde aktif olmadığını dürüstçe belirtir.

### Bildirim

1. Hızlı çift tıklama tek bildirim ekranı açar.
2. Yükleme hatası retry verir.
3. Kalıcı sistem bildirimi açılmaz/silinmez.

## C. Canlı Supabase iki cihaz testi

Canlı deploy yapılmadan bu bölüm tamamlandı sayılmaz.

1. İki gerçek hesap oluştur.
2. Tekli kuyruğuna iki taraftan gir.
3. İlk onayın diğer cihazda Realtime tikini gösterdiğini doğrula.
4. Tek onayla conversation oluşmadığını DB'den kontrol et.
5. İkinci onayla tek conversation oluştuğunu doğrula.
6. Profil kartı RPC'sinin başka kullanıcı adına yazamadığını dene.
7. taste-sync'in service role RPC ile atomik yazdığını dene.
8. Plus olmayan kullanıcının taste filtresi açamadığını dene.
9. Block edilmiş kullanıcıların eşleşme/arama yapamadığını dene.
10. Call provider adapteri yokken ücretli veya sahte medya açılmadığını doğrula.

## D. Regresyon

- Plan owner moderation
- Arkadaşlık istekleri
- Açık Topluluk paylaşımı
- Public/private plan
- Chat leave/rejoin/archive
- Notification clear-all kuralları
- Account deletion ve privacy ayarları
