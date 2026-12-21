<#
.SYNOPSIS
  Mobil E2E (integration_test/) — emülatörü açar, senaryoları yerel GK API'sine karşı koşturur, emülatörü kapatır.

.DESCRIPTION
  Web E2E'sinin (bbb-bbbgenclikkulubu/panel/site/tests/e2e, Playwright) mobil karşılığı. Önce backend:
    pwsh tool/e2e/backend.ps1 hepsi        # altyapı (gk-mobil-e2e konteynerleri) + migration + API :5199 + doğrulama
  Sonra:
    pwsh tool/e2e/mobil-e2e.ps1            # emülatör (yoksa açar) + tüm senaryolar + emülatörü kapatır
    pwsh tool/e2e/mobil-e2e.ps1 -Hedef integration_test/guest_test.dart -Dokum -EmulatoruBirak
  Bitince:
    pwsh tool/e2e/backend.ps1 durdur

  Elle aynı komut (emülatör açıkken):
    flutter test integration_test -d emulator-5554 --no-enable-impeller `
      --dart-define=BACKEND=live `
      --dart-define=LIVE_API_BASE=http://10.0.2.2:5199/api/v1 `
      --dart-define=LIVE_SITE=http://10.0.2.2:5180

  - LIVE_API_BASE: uygulamanın canlı istemcisinin taban adresi (lib/core/network/api_endpoints.dart). Emülatör host'a
    10.0.2.2'den ulaşır; şifresiz HTTP yalnız debug derlemesinde ve yalnız 10.0.2.2'ye açık
    (android/app/src/debug/res/xml/network_security_config.xml). integration_test/app_e2e.dart başka bir adresle açılmaz.
  - LIVE_SITE: sitenin kökü; `mobil/surum.json` oradan okunur. Yerelde site yok: istek bağlantı hatası alır, açılış
    varsayılanla sürer (canlı genclik.bursa.bel.tr'ye gidilmesin diye verilir).
  - --no-enable-impeller: Uzak Masaüstü (RDP) oturumunda host GPU yok; emülatör SwiftShader/ANGLE ile açılır ve
    Impeller'ın çizdiği Keşfet ekranında emülatör süreci 0xC0000005 ile kapanıyor (2026-12-22 ölçüldü). Skia ile sorun
    yok. Konsol oturumunda (-gpu host) bayrak gerekmez ama zararı da yok.
  - E2E_DOKUM=true (-Dokum): her adımda ekrandaki metinler konsola yazılır (seçici yazarken).
#>
param(
    [string]$Hedef = 'integration_test',
    [string]$Cihaz = 'emulator-5554',
    [string]$Avd = 'gk_api36',
    [string]$ApiKoku = 'http://10.0.2.2:5199/api/v1',
    [switch]$Dokum,
    # Emülatör bu betik tarafından açıldıysa sonda kapatılmaz.
    [switch]$EmulatoruBirak
)
$ErrorActionPreference = 'Stop'
$adb = 'C:\Android\sdk\platform-tools\adb.exe'
$emulator = 'C:\Android\sdk\emulator\emulator.exe'
$flutter = 'C:\flutter\bin\flutter.bat'
$kok = Resolve-Path (Join-Path $PSScriptRoot '../..')

$actik = $false
if (-not ((& $adb devices) -match "^$Cihaz\s+device")) {
    # RDP'de host GPU yok (-gpu host açılışta takılıyor); SwiftShader + Vulkan kapalı kararlı.
    $gpu = if ($env:SESSIONNAME -like 'RDP*') { @('-gpu', 'swiftshader_indirect', '-feature', '-Vulkan') } else { @('-gpu', 'host') }
    Start-Process -FilePath $emulator -ArgumentList (@('-avd', $Avd, '-no-snapshot-save', '-no-boot-anim') + $gpu) -WindowStyle Minimized | Out-Null
    $actik = $true
    Write-Host "Emülatör açılıyor ($Avd, $($gpu -join ' '))…"
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep 5
        if ((& $adb -s $Cihaz shell getprop sys.boot_completed 2>$null) -eq '1') { break }
    }
    if ((& $adb -s $Cihaz shell getprop sys.boot_completed 2>$null) -ne '1') { throw 'Emülatör 5 dk içinde açılmadı.' }
}

$tanimlar = @('--dart-define=BACKEND=live', "--dart-define=LIVE_API_BASE=$ApiKoku", '--dart-define=LIVE_SITE=http://10.0.2.2:5180')
if ($Dokum) { $tanimlar += '--dart-define=E2E_DOKUM=true' }
Push-Location $kok
try {
    & $flutter test $Hedef -d $Cihaz --no-enable-impeller @tanimlar
    $sonuc = $LASTEXITCODE
} finally {
    Pop-Location
    if ($actik -and -not $EmulatoruBirak) { & $adb -s $Cihaz emu kill | Out-Null; Write-Host 'Emülatör kapatıldı.' }
}
exit $sonuc
