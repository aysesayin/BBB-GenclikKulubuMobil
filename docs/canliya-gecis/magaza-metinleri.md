# Mağaza Metinleri — Taslak (Google Play / App Store)

Taslaktır; kurumun iletişim birimi ve KVKK sorumlusu onaylamalı. Yalnız canlı sistemde **bugün çalışan** özellikler
anlatılır (Fırsatlar, BUAN, Kartım, harita canlıya gelince eklenir). `⟨…⟩` alanları doldurulacak.

## Temel bilgiler
| Alan | Değer |
|---|---|
| Uygulama adı | Gençlik Kulübü |
| Geliştirici | Bursa Büyükşehir Belediyesi |
| Android paket adı | `com.bbb_genclik_kulubu_app` |
| iOS paket kimliği | `com.bbbGenclikKulubuApp` |
| Kategori | Spor (alternatif: Eğitim) |
| İletişim e-postası (Play zorunlu) | ⟨kurumsal destek e-postası⟩ |
| Web sitesi | https://genclik.bursa.bel.tr |
| Destek adresi (App Store zorunlu) | https://genclik.bursa.bel.tr/iletisim |
| Gizlilik politikası | https://genclik.bursa.bel.tr/yasal/gizlilik-politikasi — GIZLILIK onay metni panelden yayınlanınca açılır (1 Ara 2026'da 404) |
| Hesap silme adresi (Play) | ⟨Bursa Hesabı'nın hesap silme sayfası; tam adres Bursa Hesabı ekibinden⟩ |
| Platform | Android ve iPhone (iPad desteği yok: iPad ekran görüntüsü gerekmez) |
| Sürüm | 1.0.0 (1) |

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
> • Sepet ve güvenli ödeme: Seçtiklerin kısa süre senin için ayrılır; ödemeyi belediyenin güvenli ödeme
>   sayfasında tamamlarsın.
> • Başvurularım: Başvurularının ve ödemelerinin durumunu gör, gerekirse iptal et, girişte QR kodunu göster.
> • İndirimler ve kuponlar: Öğrenci ve benzeri indirimlere belgeni yükleyerek başvur, kuponlarını kullan.
> • Çocuklarım: Veliysen çocuklarının profilleri Bursa Hesabı'ndan otomatik gelir.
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
| E-posta, telefon | Evet | Hesap, bildirim | Uygulamada maskeli gösterilir; değişiklik Bursa Hesabı'nda |
| Çocuk bilgileri (ad, yaş) | Evet (veliler) | Çocuk adına başvuru | Bursa Hesabı'ndan gelir |
| Satın alma geçmişi | Evet | Başvuru / ödeme takibi | Kart bilgisi uygulamada **işlenmez**, ödeme sayfası belediyenin sanal POS'unda |
| Fotoğraf / belge | Evet (isteğe bağlı) | İndirim başvurusu belgesi, destek talebi eki | Yalnız kullanıcı yüklerse |
| Sağlık bilgisi | Evet (isteğe bağlı) | Programa başvuru (sağlık beyanı onayı) | Beyan onayı başvuruyla sunucuya gider |
| Destek mesajları | Evet | Destek talebi, KVKK silme talebi | Kullanıcının yazdığı metin |
| Konum | Evet (isteğe bağlı) | Haritada konumun, en yakın tesis ve mesafe | İzin girişten sonra bir kez sorulur (yalnız konum kartı). Mesafe cihazda hesaplanır; `tesisler/yakinimda` ucu yayına girerse koordinat sunucuya gider (saklanmaz, teyit edilmeli) |
| Takvim | Hayır (veri okunmaz) | "Takvime ekle" | Sistem penceresiyle etkinlik eklenir; iOS 15–16 izin sorar, takvim okunmaz |
| Uygulama etkinliği / analitik | Hayır | — | Analitik/çökme raporu servisi yok |
| Reklam kimliği | Hayır | — | Reklam yok |

- Veriler aktarım sırasında şifrelenir: **Evet** (HTTPS).
- Kullanıcı verilerinin silinmesini isteyebilir: **Evet** — uygulamada Ayarlar › Hesap › "Hesabımı silme talebi oluştur"
  (KVKK talebi destek kaydı olarak açılır; site de aynı yolu kullanır: Hesabım › Profil › "Hesabımı sil" → Destek). Merkezi
  Bursa Hesabı ayrıca hesap.bursa.bel.tr'den silinir. Play "hesap silme adresi" için sitenin bu sayfası verilebilir (teyit).
- Veriler üçüncü taraflarla paylaşılır mı: ⟨KVKK sorumlusu teyit⟩ — ödeme için banka/sanal POS sağlayıcısı.

## İçerik derecelendirmesi
- Şiddet, cinsellik, kumar yok; kullanıcılar arası mesajlaşma yok; uygulama içi satın alma yok (ödemeler harici
  belediye sayfasında). Beklenen sonuç: **Herkes / 4+**. Hedef kitle gençler olduğundan Play "Hedef kitle" bölümünde
  ⟨yaş aralığı, ör. 13–30⟩ seçilmeli; 13 yaş altı seçilirse Aileler politikası ek şartları uygulanır.

## Ekran görüntüleri (öneri)
Canlı modda, sistem gerçek veriyle dolduktan sonra alınmalı (boş ekran ya da "Çok yakında" gösterilmemeli):
1. Keşfet (duyuru + etkinlikler) · 2. Havuzlar · 3. Spor okulları · 4. Etkinlik detayı · 5. Sepet ·
6. Başvurularım + QR · 7. Profil (Kolay Mod isteğe bağlı)

Boyutlar: Play telefon 1080×1920 (en az 2); App Store 6,7" (1290×2796) ve 6,5" (1284×2778) gerekli.

## Mağaza görselleri (hazır)
`assets/branding/` altında, `logo_mark.svg`'den üretilir (README → Marka görselleri):
- Play yüksek çözünürlüklü simge: `play_icon_512.png` (512×512, 32 bit PNG)
- Play öne çıkan görsel: `play_feature_graphic.png` (1024×500, 24 bit PNG, saydamlıksız)
- App Store simgesi ayrıca yüklenmez; derlemedeki `AppIcon` (1024×1024) kullanılır.

## İnceleme notu (App Review / Play)
> Giriş Bursa Büyükşehir Belediyesi'nin ortak hesabıyla (hesap.bursa.bel.tr) yapılır. İnceleme için test hesabı:
> ⟨kullanıcı adı⟩ / ⟨parola⟩ (sunucu ekibinden test vatandaş hesabı istenmeli). Ödemeler belediyenin sanal POS
> sayfasında yapılır; uygulama içi satın alma yoktur.
