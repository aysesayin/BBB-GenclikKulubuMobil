using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>Hizmet grubu kartı (Havuz / Spor Okulu / Tenis) — GET /services/groups.</summary>
public sealed class ServiceGroup
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public string Icon { get; set; } = "wave";
    public int Tile { get; set; } = 3;
    public string Route { get; set; } = "";
}

/// <summary>Havuz tesisi (Fethiye, Mihraplı, Gürsu, Kestel).</summary>
public sealed class Pool
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string Name { get; set; } = "";
    public string District { get; set; } = "";
    public string TypeLabel { get; set; } = "";
    public int Tile { get; set; } = 3;
}

/// <summary>Satılabilir hizmet kalemi: Günlük Giriş, Kurs, Yetişkin Üye, branş grubu, tenis ürünü…</summary>
public sealed class ServiceItem
{
    public string Id { get; set; } = "";
    public string FacilityId { get; set; } = "";
    public string FacilityName { get; set; } = "";
    public int Order { get; set; }
    public string Title { get; set; } = "";
    /// <summary>Seans ekranı başlığı ("Yüzme Kursu · Güz 2026").</summary>
    public string SessionTitle { get; set; } = "";
    public List<string> Tags { get; set; } = [];
    public decimal Price { get; set; }
    public string PriceUnit { get; set; } = "session";
    public int Tile { get; set; } = 3;
    public string Icon { get; set; } = "wave";
    public bool RequiresSwimConfirmation { get; set; }
    public int? MinAge { get; set; }
    public int? MaxAge { get; set; }
    public int HoldMinutes { get; set; } = 5;
}

/// <summary>Seans / grup. Kontenjan: Capacity − Booked − aktif sepet rezervleri.</summary>
public sealed class ServiceSession
{
    public string Id { get; set; } = "";
    public string ItemId { get; set; } = "";
    /// <summary>Yerel (Türkiye) saat, saat dilimi eki yok — mock ile aynı biçim.</summary>
    public DateTime Start { get; set; }
    public DateTime End { get; set; }
    public string Label { get; set; } = "";
    /// <summary>male | female | mixed</summary>
    public string Gender { get; set; } = "mixed";
    public decimal Price { get; set; }
    public decimal? ListPrice { get; set; }
    public int? LateJoinRate { get; set; }
    public int Capacity { get; set; }
    /// <summary>Kesinleşmiş (ödenmiş / ödeme bekleyen) katılımcı sayısı.</summary>
    public int Booked { get; set; }
    /// <summary>open | cancelled | maintenance (full ve holiday hesaplanır).</summary>
    public string Status { get; set; } = "open";
}

/// <summary>Gün bazlı durum: holiday | maintenance | closed. Kayıt yoksa gün açıktır.</summary>
public sealed class SessionDay
{
    public int Id { get; set; }
    public DateOnly Date { get; set; }
    public string Status { get; set; } = "open";
    public string? Note { get; set; }
}

public sealed class SportTerm { public string Id { get; set; } = ""; public int Order { get; set; } public string Label { get; set; } = ""; }

public sealed class AgeGroup
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string Label { get; set; } = "";
    public int? MinAge { get; set; }
    public int? MaxAge { get; set; }
}

public sealed class BranchOffer
{
    public string TermId { get; set; } = "";
    public string AgeGroupId { get; set; } = "";
    public string ItemId { get; set; } = "";
    public int Left { get; set; }
}

public sealed class SportBranch
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string Name { get; set; } = "";
    public string Icon { get; set; } = "ball";
    public int Tile { get; set; } = 3;
    public List<BranchOffer> Offers { get; set; } = [];
}

public sealed class TennisProduct
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string ItemId { get; set; } = "";
    public string Name { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public int Tile { get; set; } = 5;
    public List<string> AgeGroupIds { get; set; } = [];
}

/// <summary>Katılımcı cinsiyeti (üye / çocuk). TODO(varsayım): User/Child tablosunda cinsiyet yok; Users modülü MemberProfileProvider ile bağlayabilir.</summary>
public sealed class ParticipantGender { public string Id { get; set; } = ""; public string Gender { get; set; } = "unknown"; }

/// <summary>Sepetteki 5 dakikalık kontenjan rezervi.</summary>
public sealed class CartHold
{
    public string Id { get; set; } = $"crt-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string ItemId { get; set; } = "";
    public string SessionId { get; set; } = "";
    public string ParticipantId { get; set; } = "";
    public string ParticipantName { get; set; } = "";
    public bool ForSelf { get; set; } = true;
    public decimal Price { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime ExpiresAt { get; set; }
}

public sealed class WaitlistEntry
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string SessionId { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Ödeme siparişi (sanal POS yerine /cart/pay/{id} sahte 3D sayfası).</summary>
public sealed class ServiceOrder
{
    public string Id { get; set; } = $"ord-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public decimal Subtotal { get; set; }
    public decimal DiscountAmount { get; set; }
    public decimal CouponAmount { get; set; }
    public decimal Total { get; set; }
    /// <summary>pending3ds | paid | failed</summary>
    public string Status { get; set; } = "pending3ds";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? PaidAt { get; set; }
}

/// <summary>Başvurum (hizmet veya etkinlik kaynaklı). Alanlar applications.json ile birebir.</summary>
public sealed class ServiceApplication
{
    public string Id { get; set; } = $"apl-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string? OrderId { get; set; }
    public string? SessionId { get; set; }
    public DateTime? StartAt { get; set; }
    public decimal Price { get; set; }
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    /// <summary>approved | accepted | pendingPayment | waitlist | attended | cancelled | rejected</summary>
    public string Status { get; set; } = "pendingPayment";
    public bool Paid { get; set; }
    public DateTime? PaymentDueAt { get; set; }
    public int? EarnedBuan { get; set; }
    public decimal? CouponAmount { get; set; }
    public bool MedicalMakeUp { get; set; }
    public string? QuotaNote { get; set; }
    public string? Note { get; set; }
    public string? TicketQr { get; set; }
    public string? TicketCode { get; set; }
    public bool CanCancel { get; set; } = true;
    /// <summary>cancel | withdraw | request</summary>
    public string CancelKind { get; set; } = "cancel";
    public string SourceType { get; set; } = "service";
    public string SourceId { get; set; } = "";
    public int Tile { get; set; } = 3;
    public string Icon { get; set; } = "wave";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class Coupon
{
    public string Id { get; set; } = $"cpn-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string Title { get; set; } = "";
    /// <summary>amount | percent</summary>
    public string Kind { get; set; } = "amount";
    public decimal Value { get; set; }
    public string Source { get; set; } = "";
    public string? Code { get; set; }
    public DateTime? ExpiresAt { get; set; }
    public bool Used { get; set; }
    public DateTime? UsedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Kodla eklenebilen kampanya kuponu tanımı (panelden yönetilir).</summary>
public sealed class CouponTemplate
{
    public string Code { get; set; } = "";
    public string Title { get; set; } = "";
    public string Kind { get; set; } = "percent";
    public decimal Value { get; set; }
    public DateTime? ExpiresAt { get; set; }
}

public sealed class CouponMovement
{
    public string Id { get; set; } = $"mov-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string Title { get; set; } = "";
    public DateTime Date { get; set; } = DateTime.UtcNow;
    public string Kind { get; set; } = "amount";
    public decimal Value { get; set; }
}

/// <summary>Idempotency-Key kayıtları (24 saat): aynı anahtar → aynı yanıt.</summary>
public sealed class ServiceIdempotency
{
    public string Id { get; set; } = ""; // "{userId}:{key}"
    public string Response { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class ServiceConfig :
    IEntityTypeConfiguration<ServiceItem>, IEntityTypeConfiguration<ServiceSession>, IEntityTypeConfiguration<SessionDay>,
    IEntityTypeConfiguration<SportBranch>, IEntityTypeConfiguration<TennisProduct>, IEntityTypeConfiguration<CartHold>,
    IEntityTypeConfiguration<WaitlistEntry>, IEntityTypeConfiguration<ServiceApplication>, IEntityTypeConfiguration<Coupon>,
    IEntityTypeConfiguration<CouponMovement>, IEntityTypeConfiguration<CouponTemplate>
{
    public void Configure(EntityTypeBuilder<ServiceItem> b) { b.HasIndex(x => x.FacilityId); b.Property(x => x.Tags).AsJson(); }
    public void Configure(EntityTypeBuilder<ServiceSession> b) { b.HasIndex(x => new { x.ItemId, x.Start }); }
    public void Configure(EntityTypeBuilder<SessionDay> b) { b.HasIndex(x => x.Date).IsUnique(); }
    public void Configure(EntityTypeBuilder<SportBranch> b) { b.Property(x => x.Offers).AsJson(); }
    public void Configure(EntityTypeBuilder<TennisProduct> b) { b.Property(x => x.AgeGroupIds).AsJson(); }
    public void Configure(EntityTypeBuilder<CartHold> b) { b.HasIndex(x => x.UserId); b.HasIndex(x => x.SessionId); b.HasIndex(x => x.ExpiresAt); }
    public void Configure(EntityTypeBuilder<WaitlistEntry> b) { b.HasIndex(x => x.SessionId); }
    public void Configure(EntityTypeBuilder<ServiceApplication> b) { b.HasIndex(x => x.UserId); b.HasIndex(x => x.OrderId); }
    public void Configure(EntityTypeBuilder<Coupon> b) { b.HasIndex(x => x.UserId); }
    public void Configure(EntityTypeBuilder<CouponMovement> b) { b.HasIndex(x => x.UserId); }
    public void Configure(EntityTypeBuilder<CouponTemplate> b) { b.HasKey(x => x.Code); }
}
