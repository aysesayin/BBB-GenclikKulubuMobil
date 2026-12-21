<#
.SYNOPSIS
  Mobil E2E için Gençlik Kulübü backend'ini (demo seed) yerelde ayağa kaldırır.

.DESCRIPTION
  Web E2E'si (bbb-bbbgenclikkulubu/panel/site/tests/e2e) ile aynı API ayarları: geliştirme ortamı, demo seed,
  OTP kodu yanıtta (`Kimlik:KodYanittaDonsun`), yerel OTP yolu açık (`Kimlik__YalnizMerkeziGiris=false`),
  rate limit'ler yüksek (`Guvenlik__RateLimit__kimlik=500`, `Guvenlik__RateLimit__genel=5000`).

  Backend AYRI bir git worktree'de çalışır (varsayılan C:/w/gk-mobil-e2e, bursa/main): ana backend checkout'una
  dokunulmaz, orada branch değiştirilmez, dosya yazılmaz. Betik yalnız worktree'de komut çalıştırır.

  Altyapı mobil E2E'nin KENDİ konteynerlerinde, boş veritabanıyla (compose projesi `gk-mobil-e2e`):
    postgres 55533 · redis 56380 · s3 (SeaweedFS) 59100   — konteynerler `gk-mobil-e2e-{postgres,redis,s3}`.
  Neden ayrı: geliştiricinin `spor-*` konteynerleri (55433/6380/59000, ana checkout'un dev.local override'ı) eski bir
  veritabanı taşır; bursa/main'in migration'ları orada ön adım ister (2026-12-22: `BildirimDuzAliciKaldir` 42703
  "alici" ile durdu) ve E2E o veriyi değiştirirdi. Boş veritabanında demo seed ilk açılışta tek seferde kurulur
  (README › Demo veri), senaryolar her koşuda aynı veriyle başlar. Veriyi sıfırlamak: `durdur -Sil`.
  5432/5433/9000, `spor-*` ve başka projelerin (`etkinlik-*`, `hesap-*`) konteynerleri KULLANILMAZ.
  ClamAV başlatılmaz: mobil senaryolar dosya yüklemez.

  Emülatör host'a 10.0.2.2'den ulaşır: uygulama `--dart-define=LIVE_API_BASE=http://10.0.2.2:5199/api/v1` ile koşar
  (bkz. integration_test/readme.dart).

.EXAMPLE
  pwsh tool/e2e/backend.ps1 hazirla     # worktree'yi bursa/main'e kurar / günceller (fetch + yeni worktree)
  pwsh tool/e2e/backend.ps1 altyapi     # postgres/redis/s3 konteynerlerini başlatır
  pwsh tool/e2e/backend.ps1 migrate     # migration uygula (geliştirme ayarlarıyla, 55533)
  pwsh tool/e2e/backend.ps1 calistir    # API'yi :5199'da arka planda başlatır, demo seed'i bekler (günlük: worktree/.e2e/api.log)
  pwsh tool/e2e/backend.ps1 dogrula     # GET mobil/surum + 5550000003 için OTP turu
  pwsh tool/e2e/backend.ps1 hepsi       # altyapi + migrate + calistir + dogrula
  pwsh tool/e2e/backend.ps1 durdur      # bu betiğin başlattığı API'yi ve gk-mobil-e2e konteynerlerini durdurur
  pwsh tool/e2e/backend.ps1 durdur -Sil # ayrıca volume'leri siler (sonraki koşu boş veritabanı + yeni demo seed)
  pwsh tool/e2e/backend.ps1 komutlar    # yapılacakları yalnız yazar (hiçbir şey çalıştırmaz)
#>
param(
    [Parameter(Mandatory)][ValidateSet('hazirla', 'altyapi', 'migrate', 'calistir', 'dogrula', 'hepsi', 'durdur', 'komutlar')]
    [string]$Komut,
    [string]$Worktree = 'C:/w/gk-mobil-e2e',
    # Yalnız `hazirla` kullanır: worktree bu repodan açılır (repo dosyalarına yazılmaz; yalnız `git fetch` + `worktree add`).
    [string]$BackendRepo = (Join-Path $PSScriptRoot '../../../bbb-bbbgenclikkulubu'),
    [int]$Port = 5199,
    # `durdur`: konteynerlerle birlikte volume'leri de sil.
    [switch]$Sil
)
$ErrorActionPreference = 'Stop'
$durumKlasoru = Join-Path $Worktree '.e2e'
$apiPidDosyasi = Join-Path $durumKlasoru 'api.pid'
$composeProje = 'gk-mobil-e2e'
$portlar = @{ Postgres = 55533; Redis = 56380; S3 = 59100 }

# Web E2E'siyle aynı API ayarları; bağlantılar bu projenin yerel portlarına.
$apiOrtami = [ordered]@{
    ASPNETCORE_ENVIRONMENT            = 'Development'
    ASPNETCORE_URLS                   = "http://localhost:$Port"
    ConnectionStrings__Postgres       = "Host=localhost;Port=$($portlar.Postgres);Database=spor;Username=spor;Password=dev_parola"
    ConnectionStrings__Redis          = "localhost:$($portlar.Redis)"
    Dosya__Minio__Endpoint            = "localhost:$($portlar.S3)"
    Kimlik__YalnizMerkeziGiris        = 'false'
    MerkeziKimlik__PuanEtkin          = 'false'
    Guvenlik__RateLimit__kimlik       = '500'
    Guvenlik__RateLimit__genel        = '5000'
}

function Set-ApiOrtami {
    foreach ($ad in $apiOrtami.Keys) { Set-Item "Env:$ad" $apiOrtami[$ad] }
    # Worktree'de .env yok; başka bir dosyayı okumasın.
    Remove-Item Env:GK_ENV_DOSYASI -ErrorAction SilentlyContinue
}

function Assert-Worktree {
    if (-not (Test-Path (Join-Path $Worktree 'src/GenclikKulubu.Api'))) {
        throw "$Worktree backend worktree'si değil. Önce: pwsh tool/e2e/backend.ps1 hazirla"
    }
}

function Invoke-Hazirla {
    $repo = (Resolve-Path $BackendRepo).Path
    git -C $repo fetch bursa
    if (Test-Path $Worktree) {
        # Worktree'nin kendisi (ayrık HEAD) güncellenir; ana checkout'a dokunulmaz.
        git -C $Worktree checkout --detach bursa/main
    } else {
        git -C $repo worktree add --detach $Worktree bursa/main
    }
    git -C $Worktree log --oneline -1
}

function Invoke-Altyapi {
    New-Item -ItemType Directory -Force $durumKlasoru | Out-Null
    $compose = Join-Path $durumKlasoru 'docker-compose.mobil-e2e.yml'
    $s3Ayari = (Join-Path $Worktree 'docker/seaweedfs/s3.json').Replace('\', '/')
    @"
# tool/e2e/backend.ps1 üretir. Mobil E2E'nin kendi altyapısı: ayrı proje adı, ayrı konteyner ve volume'ler.
name: $composeProje
services:
  postgres:
    image: postgres:16
    container_name: $composeProje-postgres
    environment: { POSTGRES_DB: spor, POSTGRES_USER: spor, POSTGRES_PASSWORD: dev_parola }
    ports: ["$($portlar.Postgres):5432"]
    volumes: ["pgdata:/var/lib/postgresql/data"]
  redis:
    image: redis:7
    container_name: $composeProje-redis
    ports: ["$($portlar.Redis):6379"]
  s3:
    image: chrislusf/seaweedfs:4.48
    container_name: $composeProje-s3
    command: server -dir=/data -s3 -s3.config=/etc/seaweedfs/s3.json
    ports: ["$($portlar.S3):8333"]
    volumes: ["seaweeddata:/data", "${s3Ayari}:/etc/seaweedfs/s3.json:ro"]
volumes:
  pgdata:
  seaweeddata:
"@ | Set-Content -Encoding utf8 $compose
    docker compose -f $compose up -d
    if ($LASTEXITCODE -ne 0) { throw "docker compose up başarısız ($LASTEXITCODE)" }
    Write-Host 'Postgres hazır bekleniyor…'
    for ($i = 0; $i -lt 60; $i++) {
        docker exec "$composeProje-postgres" pg_isready -U spor -d spor 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Host "Postgres hazır ($($portlar.Postgres))."; return }
        Start-Sleep 2
    }
    throw 'Postgres 120 sn içinde hazır olmadı.'
}

function Invoke-Migrate {
    Assert-Worktree
    Set-ApiOrtami
    # `migration uygula` ConnectionStrings'i değil DB_* + DB_MIGRATOR_* adlarını okur (yerel geliştirme rolü `spor`).
    $env:DB_HOST = 'localhost'; $env:DB_PORT = "$($portlar.Postgres)"; $env:DB_DATABASE = 'spor'
    $env:DB_MIGRATOR_USERNAME = 'spor'; $env:DB_MIGRATOR_PASSWORD = 'dev_parola'
    try {
        dotnet run --project (Join-Path $Worktree 'src/GenclikKulubu.Api') --no-launch-profile -- migration uygula
        if ($LASTEXITCODE -ne 0) { throw "migration uygula başarısız ($LASTEXITCODE)" }
    } finally {
        'DB_HOST', 'DB_PORT', 'DB_DATABASE', 'DB_MIGRATOR_USERNAME', 'DB_MIGRATOR_PASSWORD' | ForEach-Object { Remove-Item "Env:$_" -ErrorAction SilentlyContinue }
    }
}

function Invoke-Calistir {
    Assert-Worktree
    New-Item -ItemType Directory -Force $durumKlasoru | Out-Null
    if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
        throw "Port $Port dolu: başka bir API çalışıyor. Durdurun ya da -Port verin (uygulamada LIVE_API_BASE'i de değiştirin)."
    }
    Set-ApiOrtami
    $log = Join-Path $durumKlasoru 'api.log'
    dotnet build (Join-Path $Worktree 'src/GenclikKulubu.Api') -v q -nologo
    if ($LASTEXITCODE -ne 0) { throw "dotnet build başarısız ($LASTEXITCODE)" }
    $p = Start-Process -FilePath dotnet -PassThru -WindowStyle Hidden `
        -ArgumentList 'run', '--no-build', '--project', (Join-Path $Worktree 'src/GenclikKulubu.Api'), '--no-launch-profile' `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $p.Id | Set-Content $apiPidDosyasi
    Write-Host "API başlatıldı (pid $($p.Id)); günlük: $log"
    for ($i = 0; $i -lt 180; $i++) {
        Start-Sleep 2
        if ($p.HasExited) { throw "API kapandı (çıkış $($p.ExitCode)); günlük: $log" }
        try { $null = Invoke-RestMethod "http://localhost:$Port/health" -TimeoutSec 3; break } catch { }
    }
    # /health demo seed bitmeden 200 döner (seed sunucu dinlemeye başladıktan sonra kendi HTTP istekleriyle kurulur).
    # Boş veritabanında seed sonunda "Demo verisi hazır" yazar; yazmazsa (dolu veritabanı) günlük 15 sn büyümeyince
    # bitmiş sayılır. En çok 10 dk.
    $boyut = -1; $sabit = 0
    for ($i = 0; $i -lt 300 -and $sabit -lt 8; $i++) {
        Start-Sleep 2
        if (Select-String -Path $log -Pattern 'Demo verisi hazır' -SimpleMatch -Quiet) { Start-Sleep 5; break }
        $simdi = (Get-Item $log).Length
        if ($simdi -eq $boyut) { $sabit++ } else { $sabit = 0; $boyut = $simdi }
    }
    Write-Host "API ayakta: http://localhost:$Port"
}

function Invoke-Dogrula {
    $kok = "http://localhost:$Port/api/v1"
    $surum = Invoke-RestMethod "$kok/mobil/surum"
    Write-Host "mobil/surum: $($surum | ConvertTo-Json -Compress -Depth 5)"
    $telefon = '5550000003'
    $kod = $null
    for ($i = 0; $i -lt 6 -and -not $kod; $i++) {
        try {
            $g = Invoke-RestMethod -Method Post "$kok/auth/otp-gonder" -ContentType 'application/json' `
                -Body (@{ telefonNo = $telefon; amac = 'GIRIS' } | ConvertTo-Json)
            $kod = $g.kod
            if (-not $kod) { throw 'OTP kodu yanıtta yok: API geliştirme ortamında değil (KodYanittaDonsun).' }
        } catch [Microsoft.PowerShell.Commands.HttpResponseException] {
            Start-Sleep 6   # otp.cok_sik_istek: aynı telefona 5 sn bekleme
        }
    }
    if (-not $kod) { throw "OTP alınamadı ($telefon)." }
    $d = Invoke-RestMethod -Method Post "$kok/auth/otp-dogrula" -ContentType 'application/json' `
        -Body (@{ telefonNo = $telefon; kod = $kod; amac = 'GIRIS'; cihazTipi = 'ANDROID'; cihazAdi = 'e2e-dogrula' } | ConvertTo-Json)
    if (-not $d.accessToken) { throw 'OTP doğrulama token döndürmedi.' }
    $profil = Invoke-RestMethod "$kok/profil" -Headers @{ Authorization = "Bearer $($d.accessToken)" }
    Write-Host "OTP turu tamam: $telefon → $($profil.ad) $($profil.soyad) (çocuk sayısı $($profil.cocukSayisi))"
    # Açılan doğrulama oturumu kapatılır (cihaz/oturum listesinde birikmesin).
    try {
        Invoke-RestMethod -Method Post "$kok/auth/cikis" -ContentType 'application/json' -Headers @{ Authorization = "Bearer $($d.accessToken)" } `
            -Body (@{ refreshToken = $d.refreshToken } | ConvertTo-Json) | Out-Null
    } catch { }
}

function Invoke-Durdur {
    if (Test-Path $apiPidDosyasi) {
        $apiPid = [int](Get-Content $apiPidDosyasi)
        # `dotnet run` alt süreç (GenclikKulubu.Api) açar: süreç ağacı birlikte kapatılır.
        taskkill /PID $apiPid /T /F 2>$null | Out-Null
        Remove-Item $apiPidDosyasi
        Write-Host "API durduruldu (pid $apiPid)."
    }
    $compose = Join-Path $durumKlasoru 'docker-compose.mobil-e2e.yml'
    if (Test-Path $compose) {
        if ($Sil) { docker compose -f $compose down -v } else { docker compose -f $compose stop }
    }
}

switch ($Komut) {
    'komutlar' {
        Write-Host "# Worktree: $Worktree (bursa/main) — ana backend checkout'una dokunulmaz"
        Write-Host "git -C <backend> fetch bursa; git -C <backend> worktree add --detach $Worktree bursa/main"
        Write-Host "docker compose -f $Worktree/.e2e/docker-compose.mobil-e2e.yml up -d   # postgres $($portlar.Postgres), redis $($portlar.Redis), s3 $($portlar.S3)"
        foreach ($ad in $apiOrtami.Keys) { Write-Host "`$env:$ad = '$($apiOrtami[$ad])'" }
        Write-Host "`$env:DB_HOST='localhost'; `$env:DB_PORT='$($portlar.Postgres)'; `$env:DB_DATABASE='spor'; `$env:DB_MIGRATOR_USERNAME='spor'; `$env:DB_MIGRATOR_PASSWORD='dev_parola'   # yalnız migrate"
        Write-Host "dotnet run --project $Worktree/src/GenclikKulubu.Api --no-launch-profile -- migration uygula"
        Write-Host "dotnet run --project $Worktree/src/GenclikKulubu.Api --no-launch-profile   # :$Port, demo seed ilk açılışta"
    }
    'hazirla' { Invoke-Hazirla }
    'altyapi' { Invoke-Altyapi }
    'migrate' { Invoke-Migrate }
    'calistir' { Invoke-Calistir }
    'dogrula' { Invoke-Dogrula }
    'hepsi' { Invoke-Altyapi; Invoke-Migrate; Invoke-Calistir; Invoke-Dogrula }
    'durdur' { Invoke-Durdur }
}
