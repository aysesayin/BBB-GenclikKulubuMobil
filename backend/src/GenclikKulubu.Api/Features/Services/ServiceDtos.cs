namespace GenclikKulubu.Api.Features.Services;

// İstek gövdeleri — mobil lib/data/services/{facility,cart,application,coupon}_service.dart ile aynı alanlar.

public sealed record WaitlistRequest(string SessionId);

/// <summary>POST /cart/hold. itemId isteğe bağlıdır (seanstan bulunur); participantId yoksa üyenin kendisi.</summary>
public sealed record CartHoldRequest(string SessionId, string? ItemId, string? ParticipantId, bool? SwimConfirmed);

/// <summary>POST /cart/checkout. useCoupon → kupon bakiyesinin tamamı; couponAmount → belirli tutar. Anahtar: Idempotency-Key başlığı ya da idempotency.</summary>
public sealed record CheckoutRequest(string? DiscountId, bool? UseCoupon, decimal? CouponAmount, string? Idempotency);

public sealed record CouponRedeemRequest(string Code);

// Yanıt parçaları

public sealed record ParticipantDto(string Id, string Name, int Age, string Gender, string Relation);

public sealed record SessionDayDto(DateOnly Date, string Status, bool Today);

public sealed record SessionSlotDto(string Id, DateTime Start, DateTime End, string Label, string Gender, decimal Price,
    decimal? ListPrice, int? LateJoinRate, int Capacity, int Booked, string Status);

public sealed record CartItemDto(string Id, string ItemId, string SessionId, string Title, string FacilityName, DateTime? Start,
    string ParticipantName, bool ForSelf, decimal Price, int Tile, string Icon);

public sealed record TicketDto(string QrToken, string Code);
