# Backend — Gençlik Kulübü API (.NET 10 Minimal API + EF Core)

> Yerel prototip: 23 Eki 2026'dan beri güncellenmiyor; mock sözleşmeleri sonra değişti. Asıl sunucu
> genclik.bursa.bel.tr (ayrı depo), eşleme: `CANLI_API_ESLEME.md`.

`backend/src/GenclikKulubu.Api`. Geliştirmede SQLite (`genclik.db`, otomatik oluşur), üretimde SQL Server
(`Database:Provider=sqlserver` + `ConnectionStrings:Default`). Mobil uygulama `--dart-define=BACKEND=local
--dart-define=API_BASE=http://localhost:5180/api/v1` ile buraya bağlanır (Android emülatöründe
`http://10.0.2.2:5180/api/v1`). İstek/yanıt şekilleri `assets/mock/*.json`'dan türetildi; 23 Eki sonrası mock
değişiklikleri buraya işlenmedi. Zarf: `{ success, data, message, errors:[{field,message}], meta:{page,pageSize,total} }`.

Çalıştırma (bu makinede dotnet 10 kurulu):

```bash
cd backend/src/GenclikKulubu.Api && dotnet run --urls http://localhost:5180
```

Testler: `cd backend && dotnet test` (53 test). Swagger: http://localhost:5180/swagger · Demo giriş: TCKN `10000000146` / şifre `demo1234` · OTP `481926`.

## Modül düzeni (her domain kendi klasöründe, çekirdeğe dokunmadan)

```
Features/<Domain>/
  <Domain>Entities.cs     EF varlıkları + IEntityTypeConfiguration (liste alanları .AsJson())
  <Domain>Endpoints.cs    Map<Domain>Endpoints(RouteGroupBuilder api): MapGroup("/…"), handler'lar
  <Domain>Seeder.cs       IDomainSeeder: assets/mock/*.json → tablolar (MockReader.Items/Data/As<T>)
  <Domain>Dtos.cs         istek/yanıt record'ları (camelCase JSON otomatik)
Data/AppDb.<Domain>.cs    partial AppDb: DbSet'ler
```

Kayıt: `Program.cs`'te modülün seeder'ı (`AddSingleton<IDomainSeeder, XSeeder>()`) ve `api.MapXEndpoints()` satırı.

## Kurallar

- Yanıt: `Ok.Data(obj)`, `Ok.Data(list, paging.Meta(total))`, `Ok.Empty()`. Hata: `throw ApiException.NotFound()/Conflict("…")/Forbidden("…")/Validation("…", new FieldError("alan","invalid"))`. Middleware zarfa çevirir.
- Üye gerektiren uç: `.RequireMember()` ve handler'da `CurrentUser me` → `me.Require()` (userId). Misafir + üye: `.OptionalMember()` → `me.Id` null olabilir.
- Sayfalama: handler parametresi `[AsParameters] Paging paging`; `?page=&pageSize=`.
- Idempotency: `Idempotency-Key` başlığı gelen POST'larda (claim, redeem, apply, checkout) aynı anahtar → aynı sonuç (tablo: `IdempotencyRecord` kendi domaininizde, 24 saat).
- Tüm puan/kota/stok/yaş kararları SUNUCUDA. Yaş kuralı: `User.AgeOn(DateOnly.FromDateTime(DateTime.UtcNow))`.
- Tarihler UTC `DateTime`, JSON'da ISO 8601. Para `decimal`. Sıralama ve listeler kararlı (`OrderBy`).
- Kişi adı/fotoğrafı, ödül, puan, yasal metin kodda sabit olmaz: tabloda, seed'den.
- Mock'ta sorgu parametreleri yok sayılıyordu; burada gerçekten uygulanır (`?cat=`, `?status=`, `?scope=`…). Hangi parametrelerin geldiği için mobil `lib/data/services/<x>_service.dart` dosyasına bakın.
- Mock yanıtta bulunan her alanı döndürün (fazlası serbest, eksiği uygulamayı kırar). Mock dosyalarının isim kuralı: `opportunities.opp-burulas.json` = `GET /opportunities/opp-burulas`; `_` = herhangi id; `.post` = POST.
- Dosya ≤ 300 satır; handler mantığı büyürse `<Domain>Service.cs` (scoped) içine.
- Test: `backend/tests/GenclikKulubu.Api.Tests` (xunit + WebApplicationFactory, SQLite in-memory). Her domain en az: liste, detay, bir iş kuralı (409/403), bir üye ucu 401.

## Modüller (tamamlandı)

| Modül | Klasör | Uçlar | Not |
|---|---|---|---|
| Auth / App | Features/Auth, Features/App | login, otp, mernis (stub), register, refresh, şifre, first-day, config, legal, devices | OTP kodu `Demo:OtpCode` |
| Users | Features/Users | me, stats, contact (+`/contact/verify`), preferences, children, discounts (+belge), avatar, delete-request, interests, card, card/token (30 sn HMAC, günlük PIN) | `IUserStatsProvider` → BUAN |
| Opportunities | Features/Opportunities | liste/filtre/sayfalama, categories, detay (yaş uygunluğu), claim (kod havuzu, stok, idempotency), favorite, mine, rating | `OpportunityHooks` → BUAN |
| BUAN | Features/Buan | wallet, level, streak, tasks(+complete), transactions (cursor), rewards(+redeem), leaderboard, badges, daily-spin, qr-checkin, steps, videos, referral, quizzes, games, photo-reports | Tüm puan hareketleri `BuanLedger` üzerinden |
| Events / Places / Map | Features/Events | events (tarih penceresi), detay, apply (kota, yaş, kontenjan, bekleme listesi), places, nearby, map/pins (bbox), facilities | `Events:EnforceDeadlines` |
| Content | Features/Content | home (blok sırası AppSettings), stories(+seen), search, notifications(+read-all), support tickets/faq, surveys, ideas | `ContentHooks` → BUAN |
| Services | Features/Services | groups, pools, sports-branches, tennis, sessions (kontenjan − hold), waitlist, cart (5 dk hold), checkout (idempotent), sahte 3D sayfası, applications(+cancel → kupon), coupons | `CartHoldExpiryService` |

Modüller arası bağlantılar tek dosyada: `Features/Integration/ModuleWiring.cs` (BUAN cüzdanı ↔ fırsat ödülü, ana sayfa
cüzdanı, profil seviyesi, sepet indirimi). Yeni bir kanca gerekiyorsa oraya eklenir; modüller birbirini referans almaz.

Henüz olmayanlar: yönetim paneli / onay uçları (bekleyen görevler, fotoğraf raporları, indirim belgeleri), gerçek SMS /
e-posta / MERNİS / sanal POS / FCM entegrasyonları, haftalık lig kapanış işi, nesne depolama (dosyalar tabloda/diskte).

## Hazır çekirdek

`Common/Envelope.cs` (zarf, ApiException, Paging), `Common/JwtAuth.cs` (TokenService, CurrentUser, RequireMember),
`Common/Crypto.cs` (hash, maske, kod üretimi), `Data/MockSeeder.cs` (MockReader), `Features/Auth` (login, register,
OTP, refresh; `RegisterHooks.All` ile kayıtta tetiklenecek işler), `Features/App` (config, legal), `Features/Users/UserEntities.cs` (User, Child).
Kullanıcı demo: `usr-demo`.
