# Backend — Durum ve Yol Haritası (Ekim 2026)

Bu belge, `backend/` altındaki .NET API'nin bugünkü kapsamını ve bir sonraki adımda neler eklenebileceğini
etki × çaba sırasına göre anlatır. Mobil uygulamanın kullandığı 120+ uç tamamen çalışıyor; aşağıdakiler
**uygulamanın değil, kurumun** ihtiyaç duyacağı parçalar.

## Bugün ne var

- 8 modül, 66 kaynak dosyası, 53 entegrasyon testi (SQLite in-memory), tek `Initial` migration.
- Tüm iş kuralları sunucuda: yaş, stok, kota, kontenjan, idempotency, puan defteri (`BuanLedger`), 30 sn dönen QR.
- Demo veri mobil mock'larla birebir; `MOCK=false` ile uygulama aynı ekranları gerçek API'den gösteriyor (giriş,
  ana sayfa, BUAN, fırsat yakalama → cüzdana +100, kart QR, profil doğrulandı).

## Eklenebilecekler

### 1. Yönetim paneli ve onay akışları — yüksek etki, orta çaba
Şu an "pending" durumda biriken ama kimsenin onaylayamadığı kayıtlar var: takip/gönüllülük/BİKO görevleri,
fotoğraf raporları, indirim belgeleri, destek talepleri, fikir kutusu, kupon tanımları.
- `/admin/*` uç grubu + `role=admin` JWT (TokenService zaten rol taşıyor).
- Onayla/reddet → `BuanApi.Credit` çağrısı; ret nedeni bildirime düşer.
- İçerik yönetimi: fırsat, etkinlik, hikâye, banner, ana sayfa blok sırası (`AppSettings`), yasal metin sürümü.
- Basit bir React/Blazor panel ya da önce Swagger üzerinden kullanılabilir.

### 2. Gerçek entegrasyonlar — yüksek etki, kurum bağımlı
| Entegrasyon | Nerede takılıyor | Not |
|---|---|---|
| SMS (NetGSM / İleti Merkezi / Turkcell) | `AuthEndpoints` OTP, `UserEndpoints` iletişim değişikliği | `ISmsSender` arayüzü; dev'de log'a yazan uygulama |
| MERNİS / KPS (NVİ web servisi) | `auth/mernis/verify`, çocuk ekleme | Kurum sertifikası gerekir; şu an algoritma kontrolü |
| Sanal POS (BBB'nin anlaşmalı bankası) | `cart/checkout` → `PayPage` sahte 3D | Gerçek 3D-Secure callback; `pendingPayment` → `paid` |
| FCM / APNs | `app/devices/token` kaydediyor ama göndermiyor | `INotificationSender`; görev hatırlatma, kontenjan açıldı, ödül onaylandı |
| E-posta (SMTP / SendGrid) | KVKK silme talebi, başvuru makbuzu | `emailSent` alanı şu an sahte |
| Burulaş / BUKART | `opp-burulas` kodları, turnike `qr-checkin` | Kart numarasını hash'leyip eşleştirme; kod yerine kart-bazlı indirim |
| BİKO (Bursa İstihdam ve Kariyer Ofisi) | `tsk-biko` görevi onayı | Ziyaret/eğitim verisi webhook'u |
| Sağlık (HealthKit / Health Connect) | `buan/steps` istemci beyanı | Sunucu tarafında anomali eşiği var (30.000); imzalı beyan eklenebilir |

### 3. Zamanlanmış işler — orta etki, düşük çaba
`CartHoldExpiryService` örneğiyle aynı kalıpta `BackgroundService`'ler:
- Haftalık lig kapanışı (Pazar 23:59): yükselme/düşme, rozet, "sezon bitti" bildirimi.
- Günlük seri kontrolü ve "serin kırılmak üzere" hatırlatması (akşam 20:00).
- Süresi dolan fırsat kodları/ödül kodları → `expired`; etkinlik gün sonu → `attended`/`noShow`.
- Doğum günü BUAN'ı, 18 yaş geçişi (çocuk → üye daveti), kullanılmayan kupon uyarısı.
- Idempotency ve OTP tablolarının temizliği.

### 4. Kimlik ve güvenlik sertleştirme — yüksek etki, düşük çaba
- Refresh token rotasyonu + iptal listesi (şu an imzalı ama saklanmıyor; `logout` cihazı düşürmüyor).
- Rate limiting (`AddRateLimiter`): login 5/dk, OTP 3/10 dk, claim 10/dk, spin 1/gün zaten var.
- Cihaz bazlı oturum listesi ve "diğer cihazlardan çıkış".
- Biyometrik giriş için cihaz anahtarı kaydı (`auth/biometric` şu an stub).
- Audit log: puan hareketleri zaten defterde; yönetici işlemleri için ayrı tablo.
- Denetim: `User.TcknHash` tuzlu; e-posta/telefon için de arama hash'i eklenip düz alanlar şifrelenebilir (KVKK).

### 5. Veri ve raporlama — orta etki, orta çaba
- SQL Server geçişi: `Database:Provider=sqlserver` hazır; migration'ı SQL Server'da bir kez üretmek yeterli.
- Metrik uçları: günlük aktif üye, görev tamamlama oranı, fırsat kullanım hunisi, ilçe dağılımı (`/admin/metrics`).
- Veri ambarına gece aktarımı (BBB'nin mevcut BI'ı varsa görünümler).
- Uygulama analitiği sunucu tarafı event kabulü (`/analytics/events`) → şimdilik debug.

### 6. Ürün özellikleri (önceki rapordaki 24 öneriden sunucu tarafı en ucuz olanlar)
- **Arkadaş sistemi**: `IsFriend` sütunu var, davet/kabul uçları yok → `friends/request|accept`, lig "friends" kapsamı gerçek olur.
- **Etkinlik check-in QR**: `Event.CheckInBuan` seed'de; `events/{id}/checkin {token}` + `BuanApi.Credit` 20 satır.
- **Ödül kodunu kullandı işareti**: partner tarafı `claims/{code}/use` (API anahtarıyla) → `used`; puan "kullanınca" verilebilir.
- **Canlı kontenjan**: SignalR hub (`/hubs/sessions`); mobil 30 sn yenilemeyi bırakır.
- **Anket/fikir kutusu**: uçlar taslak; mobilde ekran yok. Panel + bildirimle 1 sprint.
- **Çoklu dil**: yanıt metinleri (`message`) şu an Türkçe sabit; `Accept-Language` ile kaynak dosyası.
- **Erişilebilirlik için sunucu**: Kolay Mod tercihi `users/me/preferences`'a eklenip cihazlar arası taşınabilir.

### 7. Dağıtım — düşük çaba, hemen
- `Dockerfile` + `docker-compose` (api + sqlserver), `appsettings.Production.json` (gizli anahtarlar ortamdan).
- GitHub Actions'a `dotnet test` adımı (`.github/workflows/ci.yml` mobil için var; backend job eklenir).
- Sağlık ucu `/health`, OpenTelemetry (log + trace) → kurum izleme sistemi.
- Staging adresi belli olunca `ApiConfig.baseUrl`'deki `ORNEK` yer tutucuları değişir.

## Önerilen sıra

1. Dağıtım + CI + SQL Server (1 hafta) — ekip API'yi staging'de görsün.
2. Yönetim paneli ve onay uçları (2–3 hafta) — bekleyen kayıtlar işlenebilsin.
3. SMS + sanal POS + FCM (kurum sözleşmelerine bağlı, 2 hafta geliştirme).
4. Zamanlanmış işler + güvenlik sertleştirme (1 hafta).
5. MERNİS, Burulaş, BİKO (protokol/sertifika süreçleri paralel yürür).

## Bilinen varsayımlar (kodda `TODO(varsayım)`)

Seviye eşikleri, çark dilim ağırlıkları, indirim oranları (personel/şehit-gazi/engelli), havuz yaş kuralları,
branş ücretleri, seans takvimi (12 Eki–1 Kas 2026 sabit), lig ilçe sıralaması (seed), demo kota geçmişi
(Kasım 2026'dan sonra testi güncelleyin), UTC+3 sabit saat dilimi. Tamamı tablolarda; kod değişmeden panelden
düzenlenebilir hale gelmesi için 1. maddedeki panel gerekir.
