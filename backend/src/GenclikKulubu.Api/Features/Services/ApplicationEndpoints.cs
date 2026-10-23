using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/applications (?status=active|past) ve /applications/{id}/cancel (iade → kupon bakiyesi).</summary>
public static class ApplicationEndpoints
{
    private static readonly string[] Active = ["approved", "accepted", "pendingPayment", "waitlist"];

    public static void MapApplicationEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/applications").WithTags("Applications");

        g.MapGet("", async (string? status, AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var q = db.ServiceApplications.Where(a => a.UserId == userId);
            q = status switch
            {
                "active" => q.Where(a => Active.Contains(a.Status)),
                "past" => q.Where(a => !Active.Contains(a.Status)),
                null or "" => q,
                _ => q.Where(a => a.Status == status),
            };
            var list = await q.OrderByDescending(a => a.CreatedAt).ToListAsync();
            return Ok.Data(list.Select(Dto).ToList());
        }).RequireMember();

        g.MapPost("/{id}/cancel", async (string id, AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var a = await db.ServiceApplications.FirstOrDefaultAsync(x => x.Id == id && x.UserId == userId) ?? throw ApiException.NotFound("Başvuru");
            if (!a.CanCancel || !Active.Contains(a.Status)) throw ApiException.Conflict("Bu başvuru iptal edilemez");
            if (a.StartAt is { } start && start <= ServiceClock.LocalNow) throw ApiException.Conflict("Seans başladıktan sonra iptal edilemez");

            a.Status = "cancelled";
            a.CanCancel = false;
            if (a.SessionId is { } sid && await db.ServiceSessions.FindAsync(sid) is { } s && s.Booked > 0) s.Booked -= 1;

            // Ödenmiş hizmet → tutar kupon bakiyesine iade. TODO(varsayım): sağlık raporu gerektiren telafi akışı panelden işaretlenir.
            if (a.Paid && a.Price > 0)
            {
                a.CouponAmount = a.Price;
                db.Coupons.Add(new Coupon { UserId = userId, Title = "İade kuponu", Kind = "amount", Value = a.Price, Source = $"{a.Title} iptali", ExpiresAt = ServiceClock.UtcNow.AddYears(1) });
                db.CouponMovements.Add(new CouponMovement { UserId = userId, Title = $"İade kuponu tanımlandı · {a.Title}", Kind = "amount", Value = a.Price });
            }
            await db.SaveChangesAsync();
            return Ok.Data(new { status = a.Status, couponAmount = a.CouponAmount });
        }).RequireMember();
    }

    public static object Dto(ServiceApplication a) => new
    {
        a.Id, a.Title, a.Subtitle, a.Status, a.Paid, paymentDueAt = ServiceClock.Utc(a.PaymentDueAt), a.EarnedBuan, a.CouponAmount, a.MedicalMakeUp,
        a.QuotaNote, a.Note, ticket = a.TicketQr is null ? null : new TicketDto(a.TicketQr, a.TicketCode ?? ""),
        a.CanCancel, a.CancelKind, a.SourceType, a.SourceId, a.Tile, a.Icon,
    };
}
