# ORTAM 0.17 Kanonik Ürün Kapsamı

Bu belge ORTAM için önceki kararları birleştiren tek ana ürün kaynağıdır. Daha eski README, yol haritası veya Firebase ağırlıklı mimari belgesiyle çelişirse bu belge ve güncel Supabase migration zinciri esas alınır.

## 1. Ürün konumu

ORTAM, Türkiye için yerel, hızlı ve arkadaşlık odaklı sosyal keşif uygulamasıdır. Temel hedef; insanların niyetini, yakın çevresini, güvenlik tercihlerini ve isteğe bağlı ortak zevklerini kullanarak düşük sürtünmeyle sohbet, plan ve topluluk bağlantısı kurmaktır.

### Ana modlar

1. **Tekli:** 1'e 1 hızlı eşleşme.
2. **Duo:** Kullanıcının bir arkadaşını eklediği ve başka bir duo ile eşleştiği dört kişilik akış.
3. **Uni:** Doğrulanmış üniversite öğrencilerine özel kampüs, fakülte, topluluk ve sohbet alanı.
4. **Semt:** Semt sohbetleri, açık planlar, arkadaş ilanları, etkinlikler ve Açık Topluluk girişi.

### Ana navigasyon

- Ana Sayfa
- Semt
- Sohbet
- Profil

Uni, Ana Sayfa üzerinden açılır; kalıcı alt sekme değildir.

## 2. Görsel sistem

- Neredeyse siyah ve koyu lacivert zemin
- Beyaz ana metin
- Yeşil marka vurgusu
- Tekli yeşil, Duo mavi, Uni mor, Semt turuncu
- Kırmızı yalnız tehlike/yıkıcı eylemler
- Genel Material demo görüntüsü yerine premium, tutarlı bileşenler
- Uygulama genelinde ortak segment kontrolü ve seçim kartları

## 3. Altyapı

### İstemci

- Flutter
- Riverpod
- GoRouter
- Android öncelikli, iOS daha sonra
- Web günlük geliştirme ve dış test için

### Backend

- Supabase Free: PostgreSQL, Auth, Realtime, Storage, Edge Functions
- Firebase yalnız FCM, Crashlytics ve gerekirse Hosting/Remote Config
- MVP döneminde aylık altyapı hedefi 0 TL
- Kullanıcı/proje sahibi onayı olmadan ücretli servis veya plan açılmaz

### Veri ilkeleri

- Demo veri ile canlı veri açıkça ayrılır.
- Sahte chat, sahte okundu bilgisi, sahte Plus veya sahte uyum yüzdesi üretilemez.
- Canlı özellik tamamlandı sayılmak için veri modeli, kalıcılık, yetki, hata ve eşzamanlılık davranışı bulunmalıdır.

## 4. Tekli eşleşme

### Temel filtreler

- Tanışma amacı
- Karşılıklı yaş aralığı
- Semt
- Doğrulanmış profil tercihi
- Engelleme ve güvenlik kuralları
- Mesafe tercihi
- Hobiler

Mesafe tercihi veri modelinde vardır. Gerçek koordinat/izin ve coğrafi sorgu hattı kurulana kadar canlı SQL gerçek kilometre hesabı yapmaz; bu 0.17'nin açık sınırlamasıdır.

### Karşılıklı sohbet açma onayı

Bir aday bulunduğunda tek taraflı tıklama sohbeti açmaz.

1. İlk kullanıcı onay verir.
2. İlk kullanıcı “Karşı tarafın onayı bekleniyor” durumunu görür.
3. Diğer kullanıcı, karşı tarafın onay verdiğini Realtime üzerinden görür.
4. İkinci kullanıcı da onaylar.
5. Ancak iki onay tamamlanınca conversation oluşturulur/aktifleşir.
6. Onay geri çekme, yeni kişi arama, iptal veya süre aşımında bekleyen durum temizlenir.

Demo modunda aynı durum kontrollü zamanlayıcıyla simüle edilir; canlı modda Supabase RPC + Realtime kullanılır.

## 5. Profil ve profil kartları

### Profil üst alanı

- Avatar
- İsim/yaş
- Doğrulama
- Üniversite/semt
- Biyografi
- Hobiler
- Eklenmiş profil kartları

### Profilini düzenle

- İsim
- Biyografi
- Avatar
- Hobileri düzenleme bağlantısı
- Profil kartları yönetimi
- Zevk profili yönetimi
- Tek kaydetme eylemi

### Ücretsiz profil kartları

Tüm kullanıcılar Plus gerekmeksizin şunları ekleyebilir:

- Spotify
- Letterboxd
- Steam
- Instagram
- X
- Kişisel web sitesi

Kartlar:

- Eklenebilir/kaldırılabilir
- Sıralanabilir
- Profilde görünür/gizli yapılabilir
- Başka kullanıcı tarafından tıklanınca gerçek dış profile açılır
- Sağlayıcıya göre sunucu ve istemci tarafında URL host doğrulaması alır

Profil kartı bağlantısı tek başına eşleşme verisi değildir. Zevk eşleşmesi için açık rıza ile alınmış standartlaştırılmış veri gerekir.

## 6. Zevk profili ve ORTAM Plus

### Herkese ücretsiz zevk profili

Her kullanıcı ücretsiz olarak favori:

- sanatçı/grup,
- film,
- oyun

ekleyebilir. 0.17'de her kaynak için en fazla 20 manuel seçim desteklenir. Değerler normalize edilip ağırlıklı standart kimliklere dönüştürülür.

### Plus özelliği: Benzer Zevklere Göre Eşleşme

Kart ekleme ve kart açma ücretsizdir. Plus yalnız ortak zevk verisini eşleşme motorunda kullanmayı açar.

Plus olmayan kullanıcı:

1. Tekli kartındaki küçük “Zevk eşleşmesi • PLUS” etiketine dokunur.
2. Önce özelliğin nasıl çalıştığını anlatan bilgi ekranını görür.
3. Sonra ORTAM Plus ekranına/satın alma eylemine geçebilir.

Plus sahibi kullanıcı:

- Özelliği açıp kapatabilir.
- Müzik, film ve oyun kaynaklarını ayrı yönetebilir.
- Minimum ortak zevk skorunu belirleyebilir.
- Küçük etiketten mevcut durumu ve ayarlara geçişi görebilir.

Karşı tarafın Plus olması gerekmez. Kart veya zevk verisi eklemeyen ücretsiz kullanıcı cezalandırılmaz. Plus, ana güvenlik ve uygunluk filtrelerini aşamaz; yalnız uygun aday havuzunu ortak zevk skoruna göre filtreler/sıralar.

### Benzerlik motoru

- Sağlayıcı bazında ağırlıklı Jaccard benzerliği
- Müzik varsayılan ağırlığı: %45
- Film varsayılan ağırlığı: %35
- Oyun varsayılan ağırlığı: %20
- Ortak öğe sayısından veri güven skoru
- Yeterli ortak veri yoksa sahte yüzde üretilmez
- Skorlar SQL'de deterministik ve test edilebilir olarak hesaplanır

### Dış entegrasyon durumu

0.17'de Spotify OAuth + PKCE ile otomatik müzik senkronizasyonu, Steam OpenID ile oyun/oynama süresi senkronizasyonu, doğrulanmış Letterboxd profil bağlantısı ve TMDB film seçimi uygulanmıştır. Manuel seçim yalnız servis bağlanamadığında, Steam profili gizliyken veya film verisini tamamlamak için yedektir. Canlı kullanım geliştirici hesapları, kullanıcı izni ve Edge Function secret'larının deploy edilmesini gerektirir.

## 7. Sohbet

### Sohbet listesi

- Aktif/Mesajlar premium segment kontrolü
- Mesajlar ekranındaki küçük arşiv ikonu toggle davranır
- Arşivdeyken aynı ikon Mesajlar'a döndürür
- Arama yalnız mevcut görünüm kapsamında çalışır
- Sahte önceden yüklenmiş chat gösterilmez

### Sohbet odası

- Üstte karşı taraf/oda bilgisi
- 1'e 1 aktif chatlerde sesli ve görüntülü arama ikonları
- Üst boş alanda yarı saydam “Genel sohbet kuralları” kartı
- Sistem ORTAM sohbetinde kurallar kartı gösterilmez
- Mesaj alanı alt kısımda kalır

### Mesaj balonları

- İçerik kadar kompakt
- Üç nokta sağ üst overlay; balon yüksekliğini gereksiz büyütmez
- Kendi mesajında yalnız “Kendimden sil” ve “Herkesten sil”
- Alınan mesajda bildirme
- “Herkesten sil” ürün kararına göre kalıntı bırakmadan kaldırır
- Gönderildi/teslim edildi/okundu yalnız gerçek alıcı olaylarından gelir

### Ayrılan kullanıcı

- Geçmişi salt okunur görebilir
- Mesaj gönderemez
- Presence yayınlamaz
- Yeniden katılabilir veya sohbeti gizleyebilir/silebilir

## 8. Sesli ve görüntülü arama

### Kullanıcı deneyimi

Kullanıcı yalnız ORTAM aramasını görür. Altyapı sağlayıcı adı normal UI'da görünmez.

Durumlar:

- Aranıyor
- Çalıyor
- Kabul edildi/bağlanıyor
- Reddedildi
- Cevapsız
- Meşgul
- İptal edildi
- Bağlantı yeniden kuruluyor
- Sona erdi
- Başarısız

Gelen aramada kabul/red gerekir. Sohbet açık olması veya ikili eşleşme bulunması otomatik arama kabulü anlamına gelmez.

### Sağlayıcı bağımsız katman

- Provider A/B/C adapter kontratı
- Sunucu tarafı sağlık, etkinlik, ücretsiz kota ve öncelik kaydı
- Birincil başarısız veya ücretsiz kotası tükenmişse sonraki uygun sağlayıcı denenir
- Kullanıcıya sağlayıcı kimliği döndürülmez
- Ücretli fallback otomatik etkinleştirilmez
- Devam eden görüşmeyi sağlayıcılar arasında tamamen kesintisiz taşımak garanti edilmez; yeniden bağlanma gerekebilir

### 0.17 gerçeklik durumu

- Çağrı daveti, durum tablosu, Realtime gelen arama, kabul/red, rate limit, block kontrolü, ikili oda kontrolü ve provider gateway vardır.
- Tarafsız HTTPS medya istemcisi uygulama içinde açılır; gerçek mikrofon/kamera izinleri ve kontrolleri köprü üzerinden iletilir.
- En az bir sağlayıcı endpoint'i ve `CALL_MEDIA_CLIENT_URL` deploy edilmediyse ekran yapılandırma hatası gösterir; sahte başarı üretmez.

## 9. Semt ve Açık Topluluk

Semt ekran sırası:

1. Şehir ve arkadaş erişimi
2. Açık Topluluk
3. Şehir etkinlikleri
4. Semtler
   - Tüm Planlar
   - Konyaaltı
   - Kaleiçi
   - Kepez
   - Lara
5. Plan oluşturma

- Eski “Şimdi / Bu akşam / 23:00 sonrası” ana filtresi kaldırılmıştır.
- Tüm Planlar, şehirdeki public planları gösterir.
- Tümü/Katıldıklarım/Planlarım ve semt filtresi bulunur.
- Sponsor etkinlikler planlardan ayrı kalır.
- Public plan Açık Toplulukta paylaşılabilir; katılma sahibi onayına bağlıdır.

## 10. Uni

- Açık Topluluk Uni içinde değildir.
- Üniversite doğrulaması
- Üniversite ve kampüs seçimi
- Kampüs akışı
- Fakülteler
- Öğrenci toplulukları
- Kampüs genel sohbeti
- Sadece yetkili/doğrulanmış öğrenci erişimi hedefi

## 11. Duo

- Kullanıcı arkadaşını davet eder
- İki kişilik duo başka bir duo ile eşleşir
- Eşleşince dört kişilik özel sohbet açılır
- Ayrılma/dağılma durumları üyelik durumuna bağlı yönetilir
- Amaç seçimleri ortak premium seçim bileşenini kullanır

## 12. Planlar, arkadaşlık ve moderasyon

- Arkadaşlık anında ekleme değildir; istek + kabul/red gerekir
- Plan sahibi katılımcı çıkarabilir
- Plan özelinde ban uygulayabilir
- Planı silebilir
- Plan sahibi kendi planından ayrılamaz
- Grup başlığı katılımcı listesini açar
- Avatarlar kullanıcı profilini açar
- Raporlama ve engelleme desteklenir

## 13. Bildirimler

- Üst ikon tam bildirim merkezini açar
- Hızlı çift tıklamada birden fazla rota açılmasını önleyen guard
- Yükleme hatasında retry ekranı
- Swipe ile silme
- Tümünü temizle, kalıcı sistem ve etkinlik hatırlatmalarını korur
- Kalıcı ORTAM sistem bildirimi tıklanabilir değildir

## 14. Gelir ve Plus adaleti

- Plus yetkisi canlıda yalnız mağaza satın alma + sunucu makbuz doğrulamasıyla verilir
- Demo/test Plus yalnız demo modunda yerel test içindir
- İstemci canlıda kendi kendine Plus veremez
- Ücretsiz kullanıcı görünmez hale getirilemez veya temel eşleşmeden dışlanamaz
- Plus avantajları açıkça anlatılır
- Fiyatlar 0.17 UI'da tasarım örneğidir; mağaza ürünü değildir

## 15. Gizlilik ve güvenlik

- Engelleme, raporlama, arama sınırı ve veri silme
- Dış bağlantı doğrulama
- Gizli anahtarların Edge Function secret olarak tutulması
- Service-role istemciye verilmez
- Üçüncü taraf arama/veri sağlayıcıları KVKK/gizlilik metninde açıklanır
- Ses/görüntü görüşmesi kaydedilmez
- Arama geçmişinde yalnız durum, zaman, tür ve süre gibi metadata tutulur

## 16. Yönetim paneli

Ayrı Flutter Web admin paneli planlanmıştır fakat 0.17 teslim kapsamı dışında ve duraklatılmıştır. Hedef kapsam: RBAC, moderasyon, kullanıcılar, doğrulamalar, plan/etkinlik yönetimi, bildirim, analitik, audit log ve KVKK operasyonları. Browser içinde service-role kullanılmayacaktır.
