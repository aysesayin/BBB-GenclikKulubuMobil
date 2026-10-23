# Backend — Gençlik Kulübü API (.NET 10 Minimal API + EF Core)

`backend/src/GenclikKulubu.Api`. Geliştirmede SQLite (`genclik.db`, otomatik oluşur), üretimde SQL Server
(`Database:Provider=sqlserver` + `ConnectionStrings:Default`). Mobil uygulama `--dart-define=MOCK=false` ile
`ApiConfig.baseUrl` üzerinden buraya bağlanır; **istek/yanıt şekilleri `assets/mock/*.json` ile birebir aynı olmalı**
(mobil modeller oradan türetildi). Zarf: `{ success, data, message, errors:[{field,message}], meta:{page,pageSize,total} }`.

Çalıştırma (bu makinede dotnet 10 kurulu):

```bash
cd backend/src/GenclikKulubu.Api && dotnet run --urls http://localhost:5180
```

Swagger: http://localhost:5180/swagger · Demo giriş: TCKN `10000000146` / şifre `demo1234` · OTP `481926`.

## Modül düzeni (her domain kendi klasöründe, çekirdeğe dokunmadan)

```
Features/<Domain>/
  <Domain>Entities.cs     EF varlıkları + IEntityTypeConfiguration (liste alanları .AsJson())
  <Domain>Endpoints.cs    Map<Domain>Endpoints(RouteGroupBuilder api): MapGroup("/…"), handler'lar
  <Domain>Seeder.cs       IDomainSeeder: assets/mock/*.json → tablolar (MockReader.Items/Data/As<T>)
  <Domain>Dtos.cs         istek/yanıt record'ları (camelCase JSON otomatik)
Data/AppDb.<Domain>.cs    partial AppDb: DbSet'ler
```

Kayıt: `Program.cs`'e `builder.Services.AddSingleton<IDomainSeeder, XSeeder>();` satırı (yalnız bu satır eklenir;
Edit ile, Write ile değil) ve `api.MapXEndpoints()` zaten var (Features/<Domain>/<X>Endpoints.cs yer tutucusunu doldurun).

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

## Hazır çekirdek

`Common/Envelope.cs` (zarf, ApiException, Paging), `Common/JwtAuth.cs` (TokenService, CurrentUser, RequireMember),
`Common/Crypto.cs` (hash, maske, kod üretimi), `Data/MockSeeder.cs` (MockReader), `Features/Auth` (login, register,
OTP, refresh; `RegisterHooks.All` ile kayıtta tetiklenecek işler), `Features/App` (config, legal), `Features/Users/UserEntities.cs` (User, Child).
Kullanıcı demo: `usr-demo`.
