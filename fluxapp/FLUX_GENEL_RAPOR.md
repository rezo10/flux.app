# FLUX — Uygulama Tanıtım Raporu

**Hazırlayan:** Geliştirici Ekibi  
**Tarih:** Şubat 2026  
**Versiyon:** 0.1.0+1  
**Platform:** iOS & Android  
**İletişim:** fluxplatforms@gmail.com

---

## İÇİNDEKİLER

1. [Uygulama Nedir?](#1-uygulama-nedir)
2. [Neden FLUX?](#2-neden-flux)
3. [Temel Özellikler](#3-temel-özellikler)
4. [Teknik Altyapı](#4-teknik-altyapı)
5. [Veritabanı ve Veri Modeli](#5-veritabanı-ve-veri-modeli)
6. [Kullanıcı Deneyimi ve Tasarım](#6-kullanıcı-deneyimi-ve-tasarım)
7. [Güvenlik ve Moderasyon](#7-güvenlik-ve-moderasyon)
8. [Bildirim Sistemi](#8-bildirim-sistemi)
9. [Kullanıcı Akışı](#9-kullanıcı-akışı)
10. [Pazar Konumu](#10-pazar-konumu)
11. [Yol Haritası](#11-yol-haritası)
12. [Özet](#12-özet)

---

## 1. Uygulama Nedir?

**FLUX**, elektrikli araç (EV) sahipleri ve meraklıları için özel olarak tasarlanmış, niş bir mobil sosyal platformdur. Genel sosyal ağlardan farklı olarak yalnızca **elektrikli mobilite, sürdürülebilirlik ve EV kültürü** etrafında bir topluluk oluşturur.

Uygulama adı olan "FLUX", sürekli değişim ve hareket anlamı taşır; bu da elektrikli araç dünyasının dinamik yapısını ve geleceğe yönelik vizyonunu simgeler.

### Hedef Kitle

| Segment | Kimler? | Ne İster? |
|---------|---------|-----------|
| **EV Sahipleri** | Halihazırda elektrikli araç kullananlar | Deneyim paylaşmak, sorun çözmek, toplulukla bağ kurmak |
| **Potansiyel Alıcılar** | EV düşünüyorlar | Gerçek kullanıcı görüşleri, menzil ve şarj bilgisi |
| **Marka Meraklıları** | Tesla, Togg, BMW vb. takipçileri | Marka/model odaklı topluluklar ve içerikler |
| **Sürdürülebilirlik Savunucuları** | Yeşil teknoloji ilgilileri | EV kültürü, haberler, trendler |

---

## 2. Neden FLUX?

### Mevcut Boşluk

Bugün bir EV sahibi, deneyimlerini paylaşmak veya soru sormak için şunları kullanmak zorunda:

- Facebook'ta dağınık gruplar
- Twitter/X'te ilgisiz içeriklerle birlikte hashtagler
- Reddit'te İngilizce forumlar
- Genel otomobil siteleri

**FLUX bu boşluğu kapatıyor:** EV odaklı, Türkçe, mobil öncelikli, topluluğu tek çatı altında topluyor.

### Değer Önerisi

```
"Sadece EV. Sadece sen ve toplulukların."
```

- 🔌 Yalnızca EV ile ilgili içerikler — gürültü yok
- 🇹🇷 Türkçe arayüz ve yerel topluluklar (Togg, Tesla Türkiye, vb.)
- 👥 Marka/model bazlı topluluklar ve sohbet odaları
- 💬 Bire bir doğrudan mesajlaşma
- 📰 Güncel EV haberleri
- 🛡️ Güvenli, moderasyonlu ortam

---

## 3. Temel Özellikler

### 3.1 Ana Feed (Zaman Akışı)

Feed, FLUX'ın kalbidir. Kullanıcılar burada:

- **Metin + görsel gönderi** oluşturabilir
- Gönderilere **beğeni** ve **yorum** yapabilir
- Görsellere tıklayarak **tam ekran ve zoom** ile görüntüleyebilir
- **Gönderi silme ve raporlama** işlemleri yapabilir
- Paylaşım sonrası küçük bir **ses efekti** ile olumlu geri bildirim alır
- Gönderileri başkalarıyla **paylaşabilir** (share_plus)

Gönderi tipleri (post_type):
- `quick` — Kısa paylaşımlar (varsayılan)
- `story` — Uzun anlatı/hikâye formatı
- `ad` — Sponsorlu / tanıtım içerikleri

### 3.2 Topluluklar

Araç markası veya modeline göre organize edilmiş topluluklardır (ör. Tesla, Togg, BMW).

Her topluluk iki sohbet kanalına sahiptir:

| Kanal | Açıklama |
|-------|----------|
| `general` | Genel sohbet, birbiriyle tanışma, günlük paylaşımlar |
| `technical` | Teknik sorular, arıza, bakım, şarj konuları |

Her toplulukta ayrıca **Destek Biletleri** (support_posts) özelliği bulunur:
- Kullanıcı bir sorun veya soru oluşturur
- Diğer kullanıcılar yorum yaparak yardım eder
- Sorun çözülünce "çözüldü" işaretlenir

### 3.3 Doğrudan Mesajlaşma (DM)

- **Bire bir** gerçek zamanlı sohbet
- Oda yoksa **otomatik oluşturulur** (başka bir kullanıcı profilinden "Mesaj Gönder" butonuyla)
- Mesajlar oda bazında listelenir; yeni mesaj geldiğinde **okunmamış sayacı** gösterilir
- Gerçek zamanlı Supabase Realtime bağlantısı ile anlık iletişim

### 3.4 Haberler

- Uygulama içi **EV haberleri** akışı
- Başlık, içerik ve görsel ile haber detay sayfası
- Yönetici paneli ile haberler güncellenir (`is_active` ile görünürlük kontrolü)

### 3.5 Profil

Her kullanıcının bir profil sayfası vardır:

**Kendi Profili:**
- Profil fotoğrafı ve takma ad
- Araç bilgisi (marka + model + araç fotoğrafı)
- Kendi gönderileri listesi
- Profil düzenleme
- Ayarlar: bildirim tercihleri, gizlilik politikası, kullanım koşulları
- Engellenen kullanıcılar sayfası
- Geri bildirim formu (öneri / hata / diğer kategorilerle)
- Destek ve iletişim

**Başka Kullanıcı Profili:**
- Profilini görüntüleme
- "Mesaj Gönder" butonu
- Kullanıcıyı engelleme
- Kullanıcıyı şikâyet etme (rapor)

### 3.6 Garaj (Araç Kaydı)

Kullanıcılar profil kurulumunda veya sonrasında araç bilgisi ekleyebilir:

- Araç **markası** seçimi (brands tablosu)
- Araç **modeli** seçimi (car_models tablosu — görsellerle)
- **Araç fotoğrafı** ekleme (Supabase Storage)
- Birden fazla araç kaydedilebilir; biri aktif seçilir
- Profil kartlarında araç bilgisi görüntülenir

---

## 4. Teknik Altyapı

### 4.1 Teknoloji Yığını — Genel Bakış

| Katman | Teknoloji | Rol |
|--------|-----------|-----|
| **Mobil Uygulama** | Flutter (Dart) | iOS ve Android için tek kod tabanı |
| **Backend & Auth** | Supabase | Kimlik doğrulama, veritabanı, dosya depolama, gerçek zamanlı iletişim |
| **Push Bildirimler** | Firebase Cloud Messaging (FCM) | Uygulama kapalıyken push bildirimi |
| **Durum Yönetimi** | Flutter Riverpod | Uygulama içi state ve reaktif veri yönetimi |
| **Yönlendirme** | Go Router | Sayfa geçişleri, deep link, şifre sıfırlama URL'leri |
| **Ortam Değişkenleri** | flutter_dotenv | API anahtarları ve gizli bilgilerin güvenli saklanması |

---

### 4.2 Temel Teknolojiler — Neden Kullandık?

#### 🐦 Flutter (Dart) — Mobil Uygulama Çerçevesi

**Ne yapar?**  
Flutter, Google tarafından geliştirilen açık kaynaklı bir mobil uygulama geliştirme çerçevesidir. Tek bir kod tabanıyla hem iOS hem Android uygulaması üretir.

**Neden seçtik?**
- **Tek kod tabanı:** Aynı kod hem iOS hem Android'de çalışır. Bu, iki ayrı ekip veya iki ayrı kod tabanı yerine tek geliştiriciyle iki platforma da yayın yapabilmek demektir.
- **Performans:** Flutter, JavaScript köprüsü kullanmaz; doğrudan native grafik motoru (Skia/Impeller) üzerinde çizer. Bu sayede akıcı 60/120 fps animasyonlar sağlanır.
- **Zengin widget ekosistemi:** Feed kartları, shimmer animasyonları, bottom sheet'ler gibi premium UI bileşenleri Flutter'da hızlıca üretilebilir.
- **Hız:** Dart dili ve Flutter'ın "hot reload" özelliği, geliştirme sürecini önemli ölçüde hızlandırır.

---

#### 🗄️ Supabase — Backend (Veritabanı, Auth, Storage, Realtime)

**Ne yapar?**  
Supabase, açık kaynaklı bir "Backend as a Service" (BaaS) platformudur. PostgreSQL veritabanı, kullanıcı kimlik doğrulama, dosya depolama ve gerçek zamanlı veri dinleme özelliklerini tek çatı altında sunar.

**Neden seçtik?**
- **Hepsi bir arada:** Veritabanı (PostgreSQL), kimlik yönetimi (Auth), dosya yükleme (Storage) ve gerçek zamanlı mesajlaşma (Realtime) — hepsini tek platformdan aldık. Ayrı ayrı servisler kurma ve entegre etme ihtiyacı ortadan kalktı.
- **PostgreSQL gücü:** Supabase'in temelinde gerçek bir ilişkisel veritabanı (PostgreSQL) var. Bu sayede karmaşık sorgular, trigger fonksiyonları (örneğin helper points sistemi) ve Row Level Security (RLS) kullanabiliyoruz.
- **Row Level Security (RLS):** Her kullanıcı yalnızca kendi verilerine yazabilir; veritabanı düzeyinde güvenlik sağlandığından uygulama katmanında ekstra kural yazmak gerekmez.
- **Realtime:** Supabase'in Realtime özelliği sayesinde DM mesajları, topluluk sohbetleri ve uygulama içi bildirimler WebSocket bağlantısıyla anlık iletilir. Kullanıcı sayfayı yenilemeden yeni mesajları anında görür.
- **Storage:** Profil fotoğrafları, araç görselleri ve gönderi görselleri Supabase Storage üzerinde saklanır; CDN ile hızlı yükleme sağlanır.
- **Açık kaynak ve ölçeklenebilir:** Supabase, büyüdükçe self-host seçeneği de sunar; vendor lock-in riski düşüktür.

**FLUX'ta Supabase nerelerde kullanılıyor?**
| Supabase Servisi | FLUX'taki Kullanım |
|------------------|--------------------|
| **Auth** | E-posta/şifre ile kayıt, giriş, şifre sıfırlama |
| **PostgreSQL** | Tüm uygulama verileri (profil, gönderi, mesaj, topluluk vb.) |
| **Storage** | Profil fotoğrafı, araç görseli, gönderi görseli |
| **Realtime** | DM anlık mesajlaşma, topluluk sohbeti, uygulama içi bildirimler |

---

#### 🔥 Firebase Cloud Messaging (FCM) — Push Bildirimler

**Ne yapar?**  
Firebase Cloud Messaging, Google'ın ücretsiz push bildirim altyapısıdır. Uygulama arka planda veya tamamen kapalıyken bile kullanıcının telefonuna bildirim göndermesini sağlar.

**Neden seçtik?**
- **Endüstri standardı:** FCM, Android ve iOS push bildirimleri için en yaygın ve güvenilir çözümdür. Milyarlarca cihazda test edilmiştir.
- **Supabase ile tamamlayıcı:** Supabase Realtime, uygulama açıkken anlık veri iletir. Uygulama kapalıyken ise FCM devreye girer ve kullanıcıya push bildirimi gönderir. İkisi birbirini tamamlar.
- **Çok platform:** FCM, Android, iOS, web ve masaüstü platformlarını tek API ile yönetir.
- **Ücretsiz:** FCM tamamen ücretsizdir; ölçek ne kadar büyük olursa olsun ek maliyet yoktur.

**FLUX'ta FCM nerelerde kullanılıyor?**
- Yeni doğrudan mesaj (DM) bildirimi
- Topluluk sohbetinde yeni mesaj bildirimi
- Destek biletine yeni yorum bildirimi
- FCM token'ları `user_fcm_tokens` tablosunda platform (android/ios/web) bazında saklanır

---

#### ⚡ Flutter Riverpod — Durum (State) Yönetimi

**Ne yapar?**  
Riverpod, Flutter uygulamalarında uygulama durumunu (state) yönetmek için kullanılan reaktif bir kütüphanedir.

**Neden seçtik?**
- **Güvenli ve test edilebilir:** Riverpod, derleme zamanında hataları yakalar; çalışma zamanı hataları minimuma iner.
- **Gereksiz güncellemeleri önler:** Yalnızca değişen veriyi dinleyen widget'lar yeniden çizilir. Bu, özellikle Feed ve Mesajlar gibi yoğun veri içeren ekranlarda performansı artırır.
- **Bağımlılık yönetimi:** Servisler (NotificationService, SoundService vb.) Riverpod Provider olarak tanımlanır; her yerden kolayca erişilebilir.
- **Flutter'ın resmi önerisi:** Flutter ekibi tarafından önerilen modern state yönetim çözümüdür.

---

#### 🧭 Go Router — Sayfa Yönlendirme

**Ne yapar?**  
Go Router, Flutter uygulamalarında URL tabanlı sayfa yönlendirmesi sağlayan bir kütüphanedir.

**Neden seçtik?**
- **Deep link (derin bağlantı) desteği:** Şifre sıfırlama e-posta bağlantısı gibi dış URL'lerin uygulamayı doğru sayfada açmasını sağlar.
- **Flutter'ın resmi paketi:** Google tarafından desteklenen ve flutter.dev'de önerilen router'dır.
- **Bildirim navigasyonu:** Bildirime tıklandığında ilgili sayfaya (DM odası, topluluk sohbeti vb.) yönlendirme Go Router üzerinden yapılır.

---

#### 🔑 flutter_dotenv — Ortam Değişkenleri

**Ne yapar?**  
`.env` dosyasındaki gizli bilgileri (Supabase URL, anon key vb.) uygulamaya güvenli şekilde yükler.

**Neden seçtik?**
- **Güvenlik:** Supabase URL, Firebase yapılandırması gibi hassas bilgiler kaynak koduna doğrudan yazılmaz; `.env` dosyasında saklanır ve `.gitignore` ile versiyon kontrolünden dışlanır.
- **Kolay yönetim:** Geliştirme ve üretim ortamlarına ait farklı anahtarlar aynı yapıyla yönetilebilir.

---

### 4.3 UI & UX Kütüphaneleri — Neden Kullandık?

| Kütüphane | Versiyon | Ne İşe Yarar | Neden Seçildi |
|-----------|----------|--------------|---------------|
| **google_fonts** | ^8.0.0 | Uygulamada premium tipografi | Sistem fontunun ötesinde, markaya uygun modern font kullanımı için |
| **cached_network_image** | ^3.4.1 | Ağdan yüklenen görselleri önbellekte saklar | Profil fotoğrafları ve gönderi görselleri her açılışta yeniden indirilmez; hız ve bant genişliği tasarrufu |
| **shimmer** | ^3.0.0 | İçerik yüklenirken parıltılı iskelet animasyonu | Boş ekran yerine yükleniyor hissi; kullanıcının bekleme sürecini daha az hissettirmek |
| **image_picker** | ^1.2.1 | Cihaz galerisinden veya kameradan fotoğraf seçme | Profil fotoğrafı ve gönderi görseli yükleme için zorunlu |
| **image_cropper** | ^11.0.0 | Seçilen fotoğrafı kırpma ve yeniden boyutlandırma | Profil fotoğrafları için kare/yuvarlak kırpma; depolama alanını optimize etmek |
| **share_plus** | ^12.0.1 | İçeriği harici uygulamalarla paylaşma | Gönderi bağlantısını WhatsApp, Instagram vb. ile paylaşabilmek için |
| **audioplayers** | ^6.0.0 | Yerel ses dosyaları çalma | Gönderi paylaşımında küçük bir başarı sesi çalarak olumlu kullanıcı geri bildirimi sağlamak |
| **timeago** | ^3.7.1 | Tarih/saati "3 dakika önce" formatına çevirme | Türkçe desteğiyle kullanıcı dostu zaman göstergesi |
| **flutter_native_splash** | ^2.4.3 | Uygulama açılışında native splash ekranı | Beyaz yanıp sönen ekran yerine markaya uygun açılış; premium his |
| **flutter_local_notifications** | ^17.2.3 | Cihazda yerel bildirim gösterme | FCM ile alınan push bildirimleri ekranda göstermek ve bildirim kanallarını yönetmek için |
| **shared_preferences** | ^2.3.2 | Cihazda küçük veri saklama | Kullanıcı tercihlerini (bildirim ayarları vb.) yerel olarak saklamak |
| **transparent_image** | ^2.0.1 | Şeffaf placeholder görsel | Görsel yüklenirken kaba siyah kutu yerine solma animasyonu |
| **flutter_riverpod** | ^3.2.0 | State (durum) yönetimi | Uygulama genelinde reaktif ve güvenli veri akışı |
| **go_router** | ^14.2.0 | Sayfa yönlendirme | URL tabanlı navigasyon ve deep link desteği |
| **intl** | ^0.20.2 | Tarih ve sayı biçimlendirme | Çoklu dil desteği ve tarih formatlaması (ör. "19 Şubat 2026") |

---

### 4.4 Mimari Yapı

```
lib/
├── main.dart                    # Uygulama giriş noktası, Firebase & Supabase başlatma
├── app_router.dart              # Go Router yönlendirme tanımları
├── theme.dart                   # Tasarım sistemi (renkler, fontlar, bileşen temaları)
├── supabase_client.dart         # Supabase bağlantı singleton'ı
│
├── features/                    # Özellik bazlı modüler yapı
│   ├── auth/                    # Giriş, kayıt, e-posta doğrulama, şifre sıfırlama
│   ├── feed/                    # Ana feed, gönderi kartı, yorum, görsel önizleme
│   ├── messages/                # DM sohbet odaları listesi ve sohbet ekranı
│   ├── communities/             # Topluluk listesi, sohbet, destek biletleri
│   ├── news/                    # Haberler listesi ve detay sayfası
│   ├── profile/                 # Profil, garaj, profil düzenleme, ayarlar, feedback
│   ├── home/                    # Ana scaffold (alt navigasyon çubuğu)
│   └── charge/                  # (Geliştirme aşamasında — şarj noktaları)
│
├── services/                    # Platform servisleri (uygulama genelinde singleton'lar)
│   ├── notification_service.dart        # FCM push bildirim yönetimi
│   ├── in_app_notification_service.dart # Uygulama içi overlay bildirimler
│   ├── in_app_notification_listener.dart# Supabase Realtime dinleyicisi
│   ├── dm_unread_service.dart           # DM okunmamış sayaç
│   ├── community_unread_service.dart    # Topluluk okunmamış sayaç
│   ├── sound_service.dart               # Ses efektleri çalma
│   ├── haptic_service.dart              # Titreşim geri bildirimi
│   ├── presence_service.dart            # Kullanıcı çevrimiçi/çevrimdışı durumu
│   └── user_service.dart               # Kullanıcı yardımcı fonksiyonları
│
└── widgets/                     # Paylaşılan yeniden kullanılabilir UI bileşenleri
```

---

## 5. Veritabanı ve Veri Modeli

FLUX, **PostgreSQL** (Supabase üzerinde) kullanır. Tüm tablolarda **Row Level Security (RLS)** etkindir; kullanıcılar yalnızca kendi verilerine yazabilir, herkese açık içerikleri (feed, topluluklar, haberler) okuyabilir.

### Temel Tablolar

```
profiles              → Kullanıcı profilleri
user_vehicles         → Kullanıcı garajı (araç kayıtları)
brands                → EV markaları
car_models            → Araç modelleri (marka bağlantılı)
posts                 → Feed gönderileri
news                  → Haber içerikleri
communities           → Topluluklar (marka/model bazlı)
messages              → Topluluk sohbet mesajları
support_posts         → Topluluk destek biletleri
support_post_comments → Destek bileti yorumları
rooms                 → DM sohbet odaları
room_participants     → Oda katılımcıları
dm_messages           → Bire bir mesajlar
user_fcm_tokens       → Push bildirim token'ları
issues                → Global Problem Hub
```

### Özel İş Mantığı

- **Helper Points Sistemi:** Bir kullanıcı başkasının sorununu çözünce (`issues` tablosu) `helper_points` otomatik artar. Bu, bir PostgreSQL trigger fonksiyonu (`increment_helper_points`) aracılığıyla çalışır.
- **Sponsorlu Gönderi:** `posts.is_sponsored` alanı ile feed'de markalı içerik desteği.
- **Yolculuk Verisi:** `posts.trip_data` (JSONB) ile gelecekte rota/yolculuk paylaşımı için esneklik.

---

## 6. Kullanıcı Deneyimi ve Tasarım

### 6.1 Tasarım Dili

- **Tema:** Koyu (Dark) — lacivert / teal tonları ("Silent Luxury" paleti)
- **İlham:** Telegram'ın sade ve hızlı arayüzü, premium mobil uygulama estetiği
- **Fontlar:** Google Fonts üzerinden platforma özel modern tipografi
- **Renk Paleti:** `#0F141C` (arka plan) → `#1F2C34` (yüzey) → Teal (vurgu)

### 6.2 UX Detayları

- **Native Splash Screen:** Uygulama açılışında tek renkli arka plan üzerinde FLUX logosu
- **Shimmer Yükleme:** İçerik yüklenirken iskelet animasyonu (ham liste yerine)
- **Ses Efektleri:** Yeni gönderi paylaşımında küçük bir başarı sesi
- **Haptic Geri Bildirim:** Önemli buton tıklamalarında titreşim
- **Timeago Türkçe:** "3 dakika önce", "2 saat önce" formatıyla Türkçe zaman göstergesi
- **Tam Ekran Görsel:** Görsellere tıklayınca tam ekran + pinch-to-zoom
- **Bottom Sheets:** Seçenekler ve formlar için native bottom sheet kullanımı

### 6.3 Erişilebilirlik ve Performans

- Görsel önbelleği (`cached_network_image`) ile hızlı resim yükleme
- `transparent_image` ile fade-in geçişleri
- State yönetimi Riverpod ile gereksiz rebuild'ler minimize edilmiş

---

## 7. Güvenlik ve Moderasyon

FLUX, kullanıcı güvenliğini öncelik olarak benimser:

| Özellik | Açıklama |
|---------|----------|
| **Gönderi Raporlama** | Her gönderi şikâyet edilebilir; kategori ve açıklama zorunlu |
| **Kullanıcı Şikâyeti** | Profil sayfasından kullanıcı şikâyet edilebilir |
| **Kullanıcı Engelleme** | Engellenen kullanıcı feed'de ve mesajlarda görünmez |
| **Engellenen Listesi** | Kullanıcı kendi engellediği hesapları görebilir, çözebilir |
| **RLS (Veritabanı)** | Her satır için kimlik doğrulama kuralları; veri sızıntısı önlemi |
| **Geri Bildirim Formu** | Hata, öneri veya genel geri bildirim kategorileriyle destek |
| **iletişim Kanalı** | fluxplatforms@gmail.com ile doğrudan destek |
| **Gizlilik Politikası** | Uygulama içi erişilebilir yasal metin |
| **Kullanım Koşulları** | Uygulama içi erişilebilir yasal metin |

---

## 8. Bildirim Sistemi

FLUX çok katmanlı bir bildirim altyapısı kullanır:

### 8.1 Push Bildirimler (Arka Plan)

Firebase Cloud Messaging (FCM) ile entegre:
- Uygulama kapalıyken bile bildirim gelir
- Android ve iOS için ayrı konfigürasyon
- FCM token'ları `user_fcm_tokens` tablosunda platform bazında saklanır
- Kullanıcı platform: `android`, `ios`, `web`, `macos`, `windows`, `linux`

### 8.2 Uygulama İçi Bildirimler

Supabase Realtime üzerinden:
- **Yeni DM mesajı** — Farklı bir kullanıcıdan mesaj gelince
- **Topluluk mesajı** — Topluluk sohbetine yeni mesaj gelince
- **Destek bileti yanıtı** — Açık destek biletine yorum gelince

Bildirimler ekranın üstünden bir overlay olarak belirir ve bildirime tıklayınca ilgili sayfaya yönlendirir.

### 8.3 Okunmamış Sayaç

- DM sekmesinde okunmamış mesaj sayacı
- Topluluk sohbet kanallarında okunmamış göstergesi

---

## 9. Kullanıcı Akışı

### Yeni Kullanıcı

```
1. Uygulama Açılışı
   └── Native Splash (FLUX Logosu)
       └── Oturum yoksa → Giriş Ekranı

2. Giriş / Kayıt
   ├── E-posta + Şifre ile kayıt
   ├── E-posta doğrulama
   └── Şifre sıfırlama (e-posta bağlantısı)

3. Profil Kurulumu
   ├── Takma ad belirleme
   ├── Profil fotoğrafı (opsiyonel)
   └── Araç seçimi: Marka → Model → Araç Fotoğrafı (opsiyonel)

4. Ana Uygulama
   └── 5 Sekme: Feed | Topluluklar | Mesajlar | Haberler | Profil
```

### Geri Dönen Kullanıcı

```
Uygulama Açılışı
└── Supabase session aktif → doğrudan Ana Scaffold
    ├── Feed yüklenir (yeni gönderiler)
    ├── Okunmamış DM sayacı gösterilir
    └── Bildirim servisleri başlar
```

---

## 10. Pazar Konumu

### Rakip Analizi

| Platform | EV Odaklı mı? | Türkçe mi? | Topluluk Sohbeti | DM | Mobil Öncelik |
|----------|:-------------:|:----------:|:----------------:|:--:|:-------------:|
| Facebook Grupları | ❌ | ✅ | ⚠️ Sınırlı | ✅ | ⚠️ |
| Twitter/X | ❌ | ✅ | ❌ | ✅ | ✅ |
| Reddit (r/ElectricVehicles) | ✅ | ❌ | ✅ | ⚠️ | ⚠️ |
| **FLUX** | **✅** | **✅** | **✅** | **✅** | **✅** |

### Pazar Büyümesi

- Türkiye'de EV satışları yıllık %40-60 büyümekte
- Togg'un pazara girişi yerel EV topluluğunu büyütüyor
- Şarj altyapısı genişledikçe EV meraklıları artıyor
- EV özel sosyal platformu boşluğu Türkiye pazarında henüz doldurulmamış

---

## 11. Yol Haritası

### Kısa Vade (v1.x)
- [x] Push bildirimleri (FCM) — ✅ Tamamlandı
- [x] Uygulama içi bildirimler — ✅ Tamamlandı
- [ ] Kullanıcı/içerik arama
- [ ] Gönderi etiketleri / hashtagler
- [ ] Profil: takip / takipçi sistemi

### Orta Vade (v2.x)
- [ ] Şarj noktası haritası entegrasyonu
- [ ] EV'e özel gönderi alanları (menzil, şarj tipi, batarya durumu)
- [ ] Öne çıkan / editoryal içerik
- [ ] Topluluk yöneticisi rolleri

### Uzun Vade (v3.x+)
- [ ] İngilizce dil desteği (uluslararası genişleme)
- [ ] Gelir modeli: marka iş birlikleri, sponsorlu içerik
- [ ] Premium abonelik (reklamsız, özel rozetler)
- [ ] EV etkinlik takvimi

---

## 12. Özet

**FLUX**, elektrikli araç sahipleri ve meraklıları için tasarlanmış, **Türkiye pazarına özel**, modern ve kapsamlı bir sosyal platformdur.

### Tek Cümlede:
> *"FLUX; EV sahiplerinin deneyim paylaşacağı, soru sorabileceği ve marka/model topluluklarıyla bağ kurabileceği, tamamen elektrikli araçlara adanmış bir sosyal ağdır."*

### Teknik Özet:
- **Flutter** (iOS + Android, tek kod tabanı)
- **Supabase** (auth, gerçek zamanlı veritabanı, dosya depolama)
- **Firebase** (push bildirimler)
- **Riverpod** (durum yönetimi)

### Özellik Özeti:
| Özellik | Durum |
|---------|-------|
| Kullanıcı Kaydı & Girişi | ✅ |
| Gönderi Feed (metin + görsel) | ✅ |
| Beğeni & Yorum | ✅ |
| Topluluklar (marka/model bazlı) | ✅ |
| Topluluk Sohbeti (genel + teknik) | ✅ |
| Topluluk Destek Biletleri | ✅ |
| Doğrudan Mesajlaşma (DM) | ✅ |
| EV Haberleri | ✅ |
| Kullanıcı Profili & Garaj | ✅ |
| Push Bildirimleri | ✅ |
| Uygulama İçi Bildirimler | ✅ |
| Kullanıcı/Gönderi Raporlama | ✅ |
| Kullanıcı Engelleme | ✅ |
| Gizlilik Politikası & Kullanım Koşulları | ✅ |
| Şarj Noktası Haritası | 🔜 Geliştirmede |
| Arama & Etiketler | 🔜 Planlandı |

---

*Bu rapor, FLUX uygulamasının mevcut durumunu, teknik altyapısını ve pazar konumunu özetler. Güncel bilgi ve işbirliği için:*  
📧 **fluxplatforms@gmail.com**
