# Mağaza Metinleri — Taslak (Google Play / App Store)

Taslaktır; kurumun iletişim birimi ve KVKK sorumlusu onaylamalı. Yalnız canlı sistemde **bugün çalışan** özellikler
anlatılır (push, uçtan uca çalışınca eklenir). `⟨…⟩` alanları doldurulacak.

## Temel bilgiler
| Alan | Değer |
|---|---|
| Uygulama adı | Gençlik Kulübü |
| Geliştirici | Bursa Büyükşehir Belediyesi |
| Android paket adı | `com.bbb.genclikkulubu` |
| iOS paket kimliği | `com.bbb.genclikkulubu` |
| Kategori | Spor (alternatif: Eğitim) |
| İletişim e-postası (Play zorunlu) | ⟨kurumsal destek e-postası⟩ |
| Web sitesi | https://genclik.bursa.bel.tr |
| Destek adresi (App Store zorunlu) | https://genclik.bursa.bel.tr/iletisim |
| Gizlilik politikası | https://genclik.bursa.bel.tr/yasal/gizlilik-politikasi — GIZLILIK onay metni panelden yayınlanınca açılır (1 Ara 2026'da 404) |
| Hesap silme adresi (Play) | ⟨Bursa Hesabı'nın hesap silme sayfası; tam adres Bursa Hesabı ekibinden⟩ |
| Platform | Android ve iPhone (iPad desteği yok: iPad ekran görüntüsü gerekmez) |
| Sürüm | 1.0.0 (derleme numarası yüklenen pakettekiyle aynı; CI'da çalıştırma numarası) |

## Kısa açıklama (Play, en çok 80 karakter)
> Bursa'da havuz, spor okulu ve etkinliklere tek uygulamadan başvur.

## Alt başlık (App Store, en çok 30 karakter)
> Spor, etkinlik ve başvurular

## Uzun açıklama
> Gençlik Kulübü, Bursa Büyükşehir Belediyesi'nin gençlere yönelik spor ve etkinlik programlarına tek yerden
> ulaşmanı sağlar.
>
> • Bursa Hesabı ile güvenli giriş: Ayrı bir üyelik gerekmez; belediyenin ortak hesabıyla giriş yaparsın.
> • Havuzlar: Havuzları gör, uygun seansı seç ve yerini ayırt.
> • Spor okulları: Tenis, yüzme ve diğer branşlarda dönem ve yaş grubuna göre kursları incele, başvur.
> • Etkinlikler: Bu haftanın etkinliklerini takvimden takip et, tek dokunuşla başvur.
> • Güvenli ödeme: Kaydını tamamla, kartınla öde; 3D Secure doğrulaması uygulamanın içinde yapılır.
> • Başvurularım: Başvurularının ve ödemelerinin durumunu gör, gerekirse iptal et, girişte QR kodunu göster.
> • İndirimler ve kuponlar: Öğrenci ve benzeri indirimlere belgeni yükleyerek başvur, kuponlarını kullan.
> • Çocuklarım: Veliysen çocuğunu uygulamadan ekle, onun adına başvur.
> • Fırsatlar: Gençlere özel indirimlerden kodunu al ya da kasadaki QR'ı okut.
> • BU'AN: Görevleri tamamla (adım, video, anket, bilgi yarışması), puan topla, hediyelere harca.
> • Kartım: Dijital üye kartın her zaman yanında; merkeze gelişte QR'ı okut.
> • Harita ve oyunlar: Tesisleri haritada bul, Bursa'yı tanıyan oyunlarla eğlen.
> • Bildirimler ve destek: Başvuru ve ödeme bildirimlerini uygulamadan takip et, sorunun olursa destek talebi oluştur.
> • Favoriler: Sık gittiğin tesisleri favorilerine ekle.
>
> Açık ve koyu tema, büyük yazı desteği ve sadeleştirilmiş Kolay Mod ile herkes için erişilebilir.

## Yenilikler (ilk sürüm)
> Gençlik Kulübü yayında! Havuz, spor okulu ve etkinliklere başvurabilir, başvurularını ve ödemelerini takip
> edebilirsin.

## Anahtar kelimeler (App Store, en çok 100 karakter)
> bursa,gençlik,spor,havuz,yüzme,tenis,spor okulu,etkinlik,kurs,belediye

## Veri güvenliği formu (Play) / Gizlilik etiketleri (App Store) — taslak cevaplar
Uygulamanın canlı sistemdeki gerçek davranışına göre hazırlandı; KVKK sorumlusu teyit etmeli.

| Veri türü | Toplanıyor mu | Amaç | Not |
|---|---|---|---|
| Ad, soyad | Evet | Hesap, başvuru | Bursa Hesabı'ndan gelir |
| E-posta, telefon | Evet | Hesap, bildirim | Uygulamada maskeli gösterilir; değişiklik uygulamada doğrulama koduyla |
| Çocuk bilgileri (ad, yaş; eklemede T.C. kimlik no ve doğum tarihi) | Evet (veliler) | Çocuk adına başvuru | Bursa Hesabı'ndan gelir ya da veli uygulamada ekler |
| Satın alma geçmişi | Evet | Başvuru / ödeme takibi | — |
| Ödeme bilgisi (kart) | Evet | Ödeme | Uygulamadaki formdan girilir, `odeme/baslat` ile sunucuya iletilir; 3D Secure uygulama içinde. Saklanıp saklanmadığı ⟨teyit⟩ |
| Fotoğraf / belge | Evet (isteğe bağlı) | İndirim belgesi, kayıt belgeleri (PDF dahil), destek eki, BU'AN Çek Kazan fotoğrafı | Yalnız kullanıcı yüklerse |
| Sağlık bilgisi | Evet (isteğe bağlı) | Programa başvuru (sağlık beyanı onayı) | Beyan onayı başvuruyla sunucuya gider |
| Destek mesajları | Evet | Destek talebi, KVKK silme talebi | Kullanıcının yazdığı metin |
| Konum | Evet (isteğe bağlı) | Haritada konumun, en yakın tesis ve mesafe, fırsat mesafesi, merkeze geliş | İzin girişten sonra bir kez sorulur. Tesis mesafesi cihazda hesaplanır. Koordinat sunucuya gider: fırsat listesinde mesafe için (saklanmaz, teyit), merkeze gelişte QR ile, Çek Kazan fotoğrafında (isteğe bağlı) |
| Sağlık ve fitness (adım) | Evet (isteğe bağlı) | BU'AN adım görevi | Günlük adım toplamı Health Connect / Apple Sağlık'tan okunur, `buan/adim` ile sunucuya gider |
| Cihaz kimlikleri | Evet | Push bildirimi, BU'AN adım / uygulama girişi | Push token (`cihazlar/token`) ve kurulum kimliği (`cihazKimligi`) |
| Kullanıcı içeriği | Evet (isteğe bağlı) | Program ve tesis değerlendirmesi, Fikrin ile Kazan | Değerlendirme yorumu herkese açık listede görünür (isteğe bağlı anonim) |
| Takvim | Hayır (veri okunmaz) | "Takvime ekle" | Sistem penceresiyle etkinlik eklenir; iOS 15–16 izin sorar, takvim okunmaz |
| Uygulama bilgisi (kilitlenme günlükleri) | Evet | Hata giderme | Yakalanmamış hatanın metni, sayfanın yolu, sürüm ve işletim sisteminin adı kendi sunucumuza gider; hesaba bağlanmaz, e-posta / telefon / T.C. no silinir |
| Uygulama etkinliği / analitik | Hayır | — | Analitik servisi yok. Arama sonucuna dokununca sorgu metni `arama/tiklama` ile sunucuya gider (⟨arama geçmişi sayılır mı, teyit⟩) |
| Reklam kimliği | Hayır | — | Reklam yok |

- Veriler aktarım sırasında şifrelenir: **Evet** (HTTPS).
- Kullanıcı verilerinin silinmesini isteyebilir: **Evet** — uygulamada Ayarlar › Hesap › "Hesabımı silme talebi oluştur"
  (KVKK talebi destek kaydı olarak açılır; site de aynı yolu kullanır: Hesabım › Profil › "Hesabımı sil" → Destek). Merkezi
  Bursa Hesabı ayrıca hesap.bursa.bel.tr'den silinir. Play "hesap silme adresi" için sitenin bu sayfası verilebilir (teyit).
- Veriler üçüncü taraflarla paylaşılır mı: ⟨KVKK sorumlusu teyit⟩ — ödeme için banka/sanal POS sağlayıcısı.

## İçerik derecelendirmesi
- Şiddet, cinsellik, kumar yok; kullanıcılar arası mesajlaşma yok; uygulama içi satın alma yok (kayıt bedeli uygulamadaki kart formuyla, 3D Secure; dijital içerik satılmaz).
  Teyit: herkese açık değerlendirme yorumları (kullanıcı içeriği sorusu) ve BU'AN Günlük Şans çarkı (puan → hediye). Beklenen sonuç: **Herkes / 4+**. Hedef kitle gençler olduğundan Play "Hedef kitle" bölümünde
  ⟨yaş aralığı, ör. 13–30⟩ seçilmeli; 13 yaş altı seçilirse Aileler politikası ek şartları uygulanır.

## Ekran görüntüleri (öneri)
Play için hazır: `assets/branding/play_screenshots/` (6 adet, 1080×1920): Keşfet, Etkinlikler, Harita, Fırsatlar,
Fırsat detayı, Kartım. App Store görüntüleri henüz yok; canlı modda, boş ekran göstermeyecek veriyle alınmalı.

Boyutlar: Play telefon 1080×1920 (en az 2); App Store 6,7" (1290×2796) ve 6,5" (1284×2778) gerekli.

## Mağaza görselleri (hazır)
`assets/branding/` altında, kurum logosundan (`assets/branding/kaynak/`) üretilir (README → Marka görselleri):
- Play yüksek çözünürlüklü simge: `play_icon_512.png` (512×512, 32 bit PNG; yazılı logo)
- Play öne çıkan görsel: `play_feature_graphic.png` (1024×500, 24 bit PNG, saydamlıksız)
- App Store simgesi ayrıca yüklenmez; derlemedeki `AppIcon` (1024×1024) kullanılır.

## İnceleme notu (App Review / Play)
> Giriş Bursa Büyükşehir Belediyesi'nin ortak hesabıyla (hesap.bursa.bel.tr) yapılır. İnceleme için test hesabı:
> ⟨kullanıcı adı⟩ / ⟨parola⟩ (sunucu ekibinden test vatandaş hesabı istenmeli). Kayıt ödemeleri uygulamadaki kart
> formuyla yapılır, 3D Secure doğrulaması uygulama içinde; dijital içerik satılmaz, uygulama içi satın alma yoktur.
