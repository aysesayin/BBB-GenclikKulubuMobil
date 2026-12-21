/// # Mobil uçtan uca testler (integration_test/)
///
/// Web'deki Playwright E2E'sinin (bbb-bbbgenclikkulubu `panel/site/tests/e2e`) mobil karşılığı: uygulama Android
/// emülatöründe, **yerel** Gençlik Kulübü API'sine (demo seed) karşı gerçek ekranlarla koşar. Ayrıntılı belge ve
/// web spec → mobil senaryo eşlemesi: `docs/MOBIL_E2E.md` (yerelde; `*.md` git dışı). Bu dosya izlenen özettir.
///
/// ## Çalıştırma
///
/// ```powershell
/// pwsh tool/e2e/backend.ps1 hazirla     # backend worktree'si C:/w/gk-mobil-e2e (bursa/main); ana checkout'a dokunmaz
/// pwsh tool/e2e/backend.ps1 hepsi       # gk-mobil-e2e konteynerleri (pg 55533, redis 56380, s3 59100) + migration
///                                       # + API :5199 (demo seed, OTP kodu yanıtta, rate limit yüksek) + doğrulama
/// pwsh tool/e2e/mobil-e2e.ps1           # emülatör gk_api36 + tüm senaryolar + emülatörü kapatır
/// pwsh tool/e2e/backend.ps1 durdur      # API + konteynerler (veriyi sıfırlamak: durdur -Sil)
/// ```
///
/// Elle (emülatör açıkken):
///
/// ```text
/// flutter test integration_test -d emulator-5554 --no-enable-impeller
///   --dart-define=BACKEND=live
///   --dart-define=LIVE_API_BASE=http://10.0.2.2:5199/api/v1
///   --dart-define=LIVE_SITE=http://10.0.2.2:5180
/// ```
///
/// - `LIVE_API_BASE` uygulamanın mevcut canlı API geçersiz kılmasıdır (`ApiConfig.liveBaseUrl`); 10.0.2.2 emülatörden
///   host'tur. [startApp] başka adresle açılmaz (canlıya veri yazılmasın).
/// - Şifresiz HTTP yalnız debug derlemesinde ve yalnız 10.0.2.2'ye: `android/app/src/debug/res/xml/
///   network_security_config.xml`. Release/profile derlemesinde dosya yok, `usesCleartextTraffic="false"` geçerli.
/// - `--no-enable-impeller`: RDP oturumunda emülatör SwiftShader ile açılır ve Impeller'la Keşfet çizilirken emülatör
///   süreci çöküyor; Skia ile kararlı. `--dart-define=E2E_DOKUM=true` her adımda ekrandaki metinleri yazar.
///
/// ## Test seam'i (yalnız bu klasörde)
///
/// Vatandaş girişi Bursa Hesabı (OIDC) penceresindedir ve yerel API'yle çalışmaz. [startApp] (`app_e2e.dart`)
/// uygulamayı `lib/main.dart` ile aynı sırayla açar; [E2eSignIn] verilirse OTP (ya da çocuk bağlama) oturumunun
/// jetonlarını **gerçek girişin yazdığı biçimde** güvenli depoya ve oturuma yazar. `lib/` altında E2E kodu yoktur;
/// normal derlemenin giriş noktası `lib/main.dart`'tır, bu klasör ona girmez.
///
/// ## Yardımcılar (`support/api.dart` — web `yardimcilar.ts` karşılığı)
///
/// - [apiSession] (`apiOturumu`): OTP gönder/doğrula, 5 sn bekleme kuralında yeniden dener.
/// - [adminSession] (`yoneticiOturumu`): `auth/yonetim/giris`.
/// - [apiCall] / [apiExpect] (`apiCagir`): yetkili istek; hazırlık ve temizlik.
/// - [DemoPhones]: senaryo başına ayrı demo telefonu (OTP telefon başına bekletir).
///
/// ## Senaryolar
///
/// | Dosya | Web karşılığı |
/// |---|---|
/// | `guest_test.dart` | misafir, anasayfa-kurslar, etkinlik-takvimi, sss-kategorileri |
/// | `profile_test.dart` | uye-paneli, oturum-gecisi (çıkış sunucu oturumunu kapatır) |
/// | `favorites_test.dart` | firsat-detay-favori, favoriler (FIRSAT) |
/// | `child_profile_test.dart` | cocuk-profili (bağlama kodu, kapalı ekranlar, izin, PIN ile çıkış) |
///
/// Senaryolar kurdukları veriyi siler (SSS kategorisi/soruları, favoriler, fırsat DURDURULDU, çocuk cihazları ve
/// izinleri). Erişilebilirlik (web `erisilebilirlik.spec.ts`) cihazsız: `test/audit/a11y_guidelines_test.dart` (CI).
library;

import 'app_e2e.dart';
import 'support/api.dart';
