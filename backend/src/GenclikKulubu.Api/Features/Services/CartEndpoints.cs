using System.Text.Json;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/cart, /cart/hold, /cart/items/{id}, /cart/checkout, /cart/pay/{orderId} — 5 dk rezerv ve sahte 3D ödeme.</summary>
public static class CartEndpoints
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    public static void MapCartEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/cart").WithTags("Cart");

        g.MapGet("", async (AppDb db, CurrentUser me) => Ok.Data(await CartAsync(db, me.Require()))).RequireMember();

        g.MapPost("/hold", async (CartHoldRequest req, AppDb db, CurrentUser me, IConfiguration cfg) =>
        {
            var userId = me.Require();
            var user = await db.Users.FindAsync(userId) ?? throw ApiException.Unauthorized();
            var session = await db.ServiceSessions.FindAsync(req.SessionId) ?? throw ApiException.NotFound("Seans");
            if (req.ItemId is { } iid && iid != session.ItemId) throw ApiException.Validation("Seans bu hizmete ait değil", new FieldError("sessionId", "invalid"));
            var item = await db.ServiceItems.FindAsync(session.ItemId) ?? throw ApiException.NotFound("Hizmet");
            if (session.Start <= ServiceClock.LocalNow) throw ApiException.Conflict("Bu seansın saati geçti");

            // Katılımcı: üyenin kendisi ya da kayıtlı çocuğu.
            var participants = await SessionCatalog.ParticipantsAsync(db, user);
            var pid = string.IsNullOrEmpty(req.ParticipantId) ? userId : req.ParticipantId;
            var p = participants.FirstOrDefault(x => x.Id == pid) ?? throw ApiException.Forbidden("Katılımcı sana kayıtlı değil");

            // Uygunluk kuralları (403): cinsiyet seansı, kalem yaş aralığı, havuz alt yaş sınırı, yüzme bilme onayı.
            if (session.Gender is "male" or "female" && p.Gender != "unknown" && p.Gender != session.Gender)
                throw ApiException.Forbidden(session.Gender == "female" ? "Bu seans yalnız kadın katılımcılara açık" : "Bu seans yalnız erkek katılımcılara açık");
            if (item.MinAge is { } min && p.Age < min) throw ApiException.Forbidden($"Bu hizmet için en az {min} yaşında olmak gerekir");
            if (item.MaxAge is { } max && p.Age > max) throw ApiException.Forbidden($"Bu hizmet en fazla {max} yaş için");
            if (p.Age < SessionCatalog.PoolMinAge) throw ApiException.Forbidden($"Katılımcı en az {SessionCatalog.PoolMinAge} yaşında olmalı");
            if (item.RequiresSwimConfirmation && req.SwimConfirmed != true) throw ApiException.Forbidden("Yüzme bilme onayı gerekli");

            // Kontenjan (409): kendi mevcut rezervim hariç.
            var mine = await db.CartHolds.FirstOrDefaultAsync(h => h.UserId == userId && h.SessionId == session.Id && h.ParticipantId == p.Id);
            var (status, available) = await SessionCatalog.LiveStatusAsync(db, session);
            if (mine is not null && mine.ExpiresAt > ServiceClock.UtcNow) available += 1;
            if (status is "cancelled" or "maintenance" or "holiday") throw ApiException.Conflict("Bu seans şu anda satışa kapalı");
            if (available <= 0) throw ApiException.Conflict("Seans dolu");

            var now = ServiceClock.UtcNow;
            var ttl = TimeSpan.FromSeconds(cfg.GetValue<int?>("Cart:HoldSeconds") ?? item.HoldMinutes * 60);
            if (mine is null)
            {
                mine = new CartHold { UserId = userId, ItemId = item.Id, SessionId = session.Id, ParticipantId = p.Id, ParticipantName = p.Name, ForSelf = p.Relation == "self" };
                db.CartHolds.Add(mine);
            }
            mine.Price = session.Price;
            mine.ExpiresAt = now.Add(ttl);
            await db.SaveChangesAsync();
            return Ok.Data(new { cartItemId = mine.Id, expiresAt = mine.ExpiresAt, serverTime = now });
        }).RequireMember();

        g.MapDelete("/items/{id}", async (string id, AppDb db, CurrentUser me) =>
        {
            var h = await db.CartHolds.FirstOrDefaultAsync(x => x.Id == id && x.UserId == me.Require()) ?? throw ApiException.NotFound("Sepet öğesi");
            db.CartHolds.Remove(h);
            await db.SaveChangesAsync();
            return Ok.Empty();
        }).RequireMember();

        g.MapDelete("", async (AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            await db.CartHolds.Where(h => h.UserId == userId).ExecuteDeleteAsync();
            return Ok.Empty();
        }).RequireMember();

        g.MapPost("/checkout", async (CheckoutRequest req, AppDb db, CurrentUser me, HttpContext ctx) =>
        {
            var userId = me.Require();
            var key = ctx.Request.Headers["Idempotency-Key"].FirstOrDefault() ?? req.Idempotency;
            var idemId = key is null ? null : $"{userId}:{key}";
            if (idemId is not null && await db.ServiceIdempotencies.FindAsync(idemId) is { } prev && prev.CreatedAt > ServiceClock.UtcNow.AddHours(-24))
                return Results.Content(prev.Response, "application/json");

            var now = ServiceClock.UtcNow;
            var holds = await db.CartHolds.Where(h => h.UserId == userId && h.ExpiresAt > now).OrderBy(h => h.CreatedAt).ToListAsync();
            if (holds.Count == 0) throw ApiException.Conflict("Sepet boş ya da rezerv süresi doldu");

            var subtotal = holds.Sum(h => h.Price);
            var rate = string.IsNullOrEmpty(req.DiscountId) ? 0 : await MemberDiscountProvider.RateOf(db, userId, req.DiscountId);
            var discount = Math.Round(subtotal * Math.Clamp(rate, 0, 100) / 100m, 2);
            var balance = await CouponEndpoints.BalanceAsync(db, userId);
            var wanted = req.CouponAmount ?? (req.UseCoupon == true ? balance : 0m);
            var coupon = Math.Clamp(wanted, 0m, Math.Min(balance, subtotal - discount));
            var total = Math.Max(0m, subtotal - discount - coupon);

            var order = new ServiceOrder { UserId = userId, Subtotal = subtotal, DiscountAmount = discount, CouponAmount = coupon, Total = total };
            db.ServiceOrders.Add(order);
            foreach (var h in holds)
            {
                var session = await db.ServiceSessions.FindAsync(h.SessionId);
                var item = await db.ServiceItems.FindAsync(h.ItemId);
                if (session is null || item is null) continue;
                session.Booked += 1; // kontenjan artık rezerv değil, başvuru olarak tutulur
                db.ServiceApplications.Add(new ServiceApplication
                {
                    UserId = userId, OrderId = order.Id, SessionId = session.Id, StartAt = session.Start, Price = h.Price,
                    Title = $"{item.FacilityName} · {CartTitle(session, item)}", Subtitle = Subtitle(session, h),
                    Status = "pendingPayment", PaymentDueAt = now.AddMinutes(30), SourceType = "service", SourceId = item.Id,
                    Tile = item.Tile, Icon = item.Icon, CancelKind = item.PriceUnit == "session" ? "request" : "cancel",
                    Note = session.LateJoinRate is { } lr ? $"Geç katılım indirimi uygulandı: %{lr}" : rate > 0 ? $"İndirim uygulandı: %{rate}" : null,
                });
                db.CartHolds.Remove(h);
            }
            if (coupon > 0) await CouponEndpoints.ConsumeAsync(db, userId, coupon, $"Ödemede kullanıldı · {order.Id}");
            if (total == 0) MarkPaid(order, await PendingAppsAsync(db, order.Id));

            var baseUrl = $"{ctx.Request.Scheme}://{ctx.Request.Host}{ctx.Request.PathBase}";
            var result = new Envelope<object>(true, new
            {
                orderId = order.Id, paymentUrl = total == 0 ? null : $"{baseUrl}/api/v1/cart/pay/{order.Id}", status = order.Status,
                subtotal, discount, couponAmount = coupon, total,
            }, "", []);
            var json = JsonSerializer.Serialize(result, Json);
            if (idemId is not null) db.ServiceIdempotencies.Add(new ServiceIdempotency { Id = idemId, Response = json });
            await db.SaveChangesAsync();
            return Results.Content(json, "application/json");
        }).RequireMember();

        // Sahte 3D Secure sayfası — TODO(varsayım): gerçek sanal POS gelince bu iki uç bankanın dönüş adresiyle değişir.
        g.MapGet("/pay/{orderId}", async (string orderId, AppDb db) =>
        {
            var order = await db.ServiceOrders.FindAsync(orderId) ?? throw ApiException.NotFound("Sipariş");
            return Results.Content(PayPage.Html(order), "text/html; charset=utf-8");
        });

        g.MapPost("/pay/{orderId}/confirm", async (string orderId, AppDb db) =>
        {
            var order = await db.ServiceOrders.FindAsync(orderId) ?? throw ApiException.NotFound("Sipariş");
            if (order.Status == "failed") throw ApiException.Conflict("Siparişin süresi dolmuş");
            if (order.Status != "paid") { MarkPaid(order, await PendingAppsAsync(db, order.Id)); await db.SaveChangesAsync(); }
            return Ok.Data(new { orderId = order.Id, status = order.Status, total = order.Total }, message: "Ödeme tamamlandı");
        });
    }

    private static Task<List<ServiceApplication>> PendingAppsAsync(AppDb db, string orderId) =>
        db.ServiceApplications.Where(a => a.OrderId == orderId && a.Status == "pendingPayment").ToListAsync();

    private static void MarkPaid(ServiceOrder order, List<ServiceApplication> apps)
    {
        order.Status = "paid";
        order.PaidAt = ServiceClock.UtcNow;
        foreach (var a in apps)
        {
            a.Status = "approved"; a.Paid = true; a.PaymentDueAt = null;
            a.TicketCode = Crypto.Code(4);
            a.TicketQr = $"BBGK-APL-{a.Id[^4..].ToUpperInvariant()}-{a.TicketCode}";
        }
    }

    public static async Task<object> CartAsync(AppDb db, string userId)
    {
        var now = ServiceClock.UtcNow;
        var holds = await db.CartHolds.Where(h => h.UserId == userId && h.ExpiresAt > now).OrderBy(h => h.CreatedAt).ToListAsync();
        var items = new List<CartItemDto>();
        foreach (var h in holds)
        {
            var session = await db.ServiceSessions.FindAsync(h.SessionId);
            var item = await db.ServiceItems.FindAsync(h.ItemId);
            items.Add(new(h.Id, h.ItemId, h.SessionId, session is null || item is null ? "Seans" : CartTitle(session, item), item?.FacilityName ?? "",
                session?.Start, h.ParticipantName, h.ForSelf, h.Price, item?.Tile ?? 3, item?.Icon ?? "wave"));
        }
        var holdMinutes = holds.Count == 0 ? 5 : (await db.ServiceItems.FindAsync(holds[0].ItemId))?.HoldMinutes ?? 5;
        DateTime? expiresAt = holds.Count == 0 ? null : ServiceClock.Utc(holds.Min(h => h.ExpiresAt));
        return new { items, expiresAt, serverTime = now, holdMinutes };
    }

    /// <summary>"Bayan Günlük Giriş", "Yüzme Kursu" — seans cinsiyetine göre başlık.</summary>
    public static string CartTitle(ServiceSession s, ServiceItem item) => s.Gender switch
    {
        "female" => $"Bayan {item.Title}",
        "male" => $"Bay {item.Title}",
        _ => item.Title,
    };

    private static string Subtitle(ServiceSession s, CartHold h) =>
        $"{s.Start.ToString("ddd d MMM", ServiceClock.Culture)} · {s.Start:HH:mm}–{s.End:HH:mm} · {(h.ForSelf ? "Kendim" : h.ParticipantName)}";
}
