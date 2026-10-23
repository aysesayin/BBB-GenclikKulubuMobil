using System.Globalization;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/services/*, /cart/*, /applications/*, /coupons/* — havuz, spor okulu, tenis; sepet, ödeme, başvuru, kupon.</summary>
public static class ServiceEndpoints
{
    public static void MapServiceEndpoints(this RouteGroupBuilder api)
    {
        api.MapFacilityEndpoints();
        api.MapSessionEndpoints();
        api.MapCartEndpoints();
        api.MapApplicationEndpoints();
        api.MapCouponEndpoints();
    }
}

/// <summary>Üyenin onaylı indirim oranı. Users modülü (users/me/discounts) burayı bağlar; varsayılan: indirim yok.</summary>
public static class MemberDiscountProvider
{
    /// <summary>(db, userId, discountId) → yüzde (50 → %50). 0 = uygulanmaz.</summary>
    public static Func<AppDb, string, string, Task<int>> RateOf { get; set; } = (_, _, _) => Task.FromResult(0);
}

/// <summary>Katılımcı (üye ya da çocuk) cinsiyeti. Varsayılan: ParticipantGender tablosu (seed). Users modülü bağlayabilir.</summary>
public static class MemberProfileProvider
{
    public static Func<AppDb, string, Task<string?>> GenderOf { get; set; } =
        async (db, id) => (await db.ParticipantGenders.FindAsync(id))?.Gender;
}

/// <summary>Zaman yardımcıları: seans saatleri Türkiye yerel saatidir, rezerv/ödeme süreleri UTC.</summary>
public static class ServiceClock
{
    private static readonly TimeZoneInfo Tr = Resolve();
    public static readonly CultureInfo Culture = CultureInfo.GetCultureInfo("tr-TR");

    public static DateTime UtcNow => DateTime.UtcNow;
    public static DateTime LocalNow => TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, Tr);
    public static DateOnly Today => DateOnly.FromDateTime(LocalNow);

    /// <summary>Veritabanından dönen UTC değerleri JSON'da "Z" ekiyle göstermek için.</summary>
    public static DateTime Utc(DateTime d) => DateTime.SpecifyKind(d, DateTimeKind.Utc);
    public static DateTime? Utc(DateTime? d) => d is null ? null : Utc(d.Value);

    private static TimeZoneInfo Resolve()
    {
        foreach (var id in new[] { "Europe/Istanbul", "Turkey Standard Time" })
            try { return TimeZoneInfo.FindSystemTimeZoneById(id); } catch (TimeZoneNotFoundException) { }
        return TimeZoneInfo.CreateCustomTimeZone("TR+3", TimeSpan.FromHours(3), "Türkiye", "Türkiye");
    }
}
