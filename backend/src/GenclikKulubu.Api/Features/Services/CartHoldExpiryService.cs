using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>
/// Her 30 sn: süresi dolan sepet rezervlerini siler, ödemesi gecikmiş (pendingPayment) başvuruları iptal edip kontenjanı geri verir.
/// Kontenjan hesapları zaten yalnız aktif rezervleri saydığı için bu servis temizlik görevi görür. Testler <see cref="RunOnce"/> çağırır.
/// </summary>
public sealed class CartHoldExpiryService(IServiceScopeFactory scopes, IConfiguration cfg, ILogger<CartHoldExpiryService> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        var period = TimeSpan.FromSeconds(cfg.GetValue<int?>("Cart:ExpirySweepSeconds") ?? 30);
        using var timer = new PeriodicTimer(period);
        try
        {
            while (await timer.WaitForNextTickAsync(ct))
            {
                try { await RunOnce(ct); }
                catch (Exception e) when (e is not OperationCanceledException) { log.LogError(e, "Rezerv temizliği başarısız"); }
            }
        }
        catch (OperationCanceledException) { }
    }

    public async Task<int> RunOnce(CancellationToken ct = default)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDb>();
        var now = ServiceClock.UtcNow;
        var released = await db.CartHolds.Where(h => h.ExpiresAt <= now).ExecuteDeleteAsync(ct);

        var late = await db.ServiceApplications.Where(a => a.Status == "pendingPayment" && a.PaymentDueAt != null && a.PaymentDueAt <= now).ToListAsync(ct);
        foreach (var a in late)
        {
            a.Status = "cancelled";
            a.CanCancel = false;
            a.Note = "Ödeme süresi doldu";
            if (a.SessionId is { } sid && await db.ServiceSessions.FindAsync([sid], ct) is { } s && s.Booked > 0) s.Booked -= 1;
            if (a.OrderId is { } oid && await db.ServiceOrders.FindAsync([oid], ct) is { Status: "pending3ds" } o) o.Status = "failed";
        }
        if (late.Count > 0) await db.SaveChangesAsync(ct);
        if (released > 0 || late.Count > 0) log.LogInformation("Rezerv temizliği: {Holds} rezerv, {Apps} gecikmiş ödeme", released, late.Count);
        return released + late.Count;
    }
}
