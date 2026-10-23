namespace GenclikKulubu.Api.Features.Events;

public sealed record EventCategoryDto(string Id, string Label);

public sealed record EventItemDto(
    string Id, string Title, string CategoryId, string CategoryLabel, DateTime StartsAt, DateTime? EndsAt, string PlaceName,
    int Capacity, int AttendeeCount, List<string> Tags, int? CheckInBuan, string Icon, string Tone, bool WaitlistOpen)
{
    public static EventItemDto From(Event e) => new(e.Id, e.Title, e.CategoryId, e.CategoryLabel, e.StartsAt, e.EndsAt, e.PlaceName,
        e.Capacity, e.AttendeeCount, e.Tags, e.CheckInBuan, e.Icon, e.Tone, e.WaitlistOpen);
}

public sealed record EventFeedDto(List<EventCategoryDto> Categories, List<EventItemDto> Items);

public sealed record EventQuotaDto(string Title, string Message, bool Eligible);

public sealed record EventDetailDto(
    string Id, string Title, string CategoryId, string CategoryLabel, DateTime StartsAt, DateTime? EndsAt, DateTime? ApplyDeadline,
    string PlaceName, string? PlaceNote, string? PlaceId, double? Lat, double? Lng, decimal Price, string? PriceNote,
    int? AgeMin, int? AgeMax, string? AgeNote, int Capacity, int AttendeeCount, List<EventAttendee> Attendees, int? CheckInBuan,
    EventQuotaDto? Quota, string Program, string? CoverUrl, string Cover, string Icon, string Tone, bool WaitlistOpen, string ApplicationStatus);

public sealed record EventApplyResultDto(string Status, string Message, int AttendeeCount);

public sealed record PlaceSummaryDto(
    string Id, string Name, double Lat, double Lng, string CategoryLabel, string StatusLabel, bool OpenNow, string Tone, string Icon, int? DistanceMeters)
{
    public static PlaceSummaryDto From(Place p, int? distance = null) =>
        new(p.Id, p.Name, p.Lat, p.Lng, p.CategoryLabel, p.StatusLabel, p.OpenNow, p.Tone, p.Icon, distance ?? p.DistanceMeters);
}

public sealed record PlaceDetailDto(
    string Id, string Name, string CategoryLabel, string District, string Kind, bool OpenNow, string StatusLabel, string Description,
    string? Address, double Lat, double Lng, List<PlaceGalleryImage> Gallery, List<PlaceHours> Hours, List<string> Amenities,
    List<PlaceAction> Actions, bool CheckInEnabled, bool Favorite);

public sealed record MapCategoryDto(string Id, string Label, string Color);

public sealed record MapPinDto(
    string Id, string Layer, string Name, double Lat, double Lng, string CategoryId, string Subtitle, string Status, string StatusTone,
    string? Color, string Tone, string Icon, string? TargetId)
{
    public static MapPinDto From(MapPin p) => new(p.Id, p.Layer, p.Name, p.Lat, p.Lng, p.CategoryId, p.Subtitle, p.Status, p.StatusTone, p.Color, p.Tone, p.Icon, p.TargetId);
}

public sealed record MapPinsDto(List<MapCategoryDto> Categories, List<MapPinDto> Pins);
