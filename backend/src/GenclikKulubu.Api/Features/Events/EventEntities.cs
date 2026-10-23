using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Events;

/// <summary>Etkinlik kategorisi (panelden yönetilir).</summary>
public sealed class EventCategory
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public int Order { get; set; }
}

/// <summary>Etkinlik; liste ve detay alanları tek tabloda. Tarihler mock ile aynı duvar saati (Kind=Unspecified).</summary>
public sealed class Event
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string CategoryId { get; set; } = "";
    public string CategoryLabel { get; set; } = "";
    public DateTime StartsAt { get; set; }
    public DateTime? EndsAt { get; set; }
    public DateTime? ApplyDeadline { get; set; }
    public string PlaceName { get; set; } = "";
    public string? PlaceNote { get; set; }
    public string? PlaceId { get; set; }
    public double? Lat { get; set; }
    public double? Lng { get; set; }
    public decimal Price { get; set; }
    public string? PriceNote { get; set; }
    public int? AgeMin { get; set; }
    public int? AgeMax { get; set; }
    public string? AgeNote { get; set; }
    public int Capacity { get; set; }
    public int AttendeeCount { get; set; }
    public List<EventAttendee> Attendees { get; set; } = [];
    public int? CheckInBuan { get; set; }
    /// <summary>Kategori kotası, ör. "6 ayda 1" (null → kota yok). Ay sayısı baştaki tam sayıdan okunur.</summary>
    public string? QuotaRule { get; set; }
    public string? QuotaTitle { get; set; }
    public string? QuotaMessage { get; set; }
    public string Program { get; set; } = "";
    public string Cover { get; set; } = "generic";
    public string? CoverUrl { get; set; }
    public string Icon { get; set; } = "calendar";
    public string Tone { get; set; } = "tile4";
    public bool WaitlistOpen { get; set; }
    public List<string> Tags { get; set; } = [];
    public bool Published { get; set; } = true;
    public int Order { get; set; }

    public int? QuotaMonths
    {
        get
        {
            if (string.IsNullOrWhiteSpace(QuotaRule)) return null;
            var digits = new string(QuotaRule.TakeWhile(char.IsDigit).ToArray());
            return int.TryParse(digits, out var m) && m > 0 ? m : null;
        }
    }

    public bool IsFull => Capacity > 0 && AttendeeCount >= Capacity;
}

public sealed class EventAttendee
{
    public string Initials { get; set; } = "";
    public string Tone { get; set; } = "tile2";
}

/// <summary>Üyenin etkinlik başvurusu: applied | waitlisted | cancelled.</summary>
public sealed class EventApplication
{
    public int Id { get; set; }
    public string EventId { get; set; } = "";
    public string UserId { get; set; } = "";
    public string Status { get; set; } = "applied";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Idempotency-Key ile tekrarlanan başvurular (24 saat).</summary>
public sealed class EventIdempotencyRecord
{
    public string Key { get; set; } = "";
    public string UserId { get; set; } = "";
    public string EventId { get; set; } = "";
    public string ResponseJson { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Yer / tesis (gençlik merkezi, spor tesisi, tiyatro…).</summary>
public sealed class Place
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string CategoryId { get; set; } = "";
    public string CategoryLabel { get; set; } = "";
    public string District { get; set; } = "";
    /// <summary>place | facility</summary>
    public string Kind { get; set; } = "place";
    public bool OpenNow { get; set; }
    public string StatusLabel { get; set; } = "";
    public string Description { get; set; } = "";
    public string? Address { get; set; }
    public double Lat { get; set; }
    public double Lng { get; set; }
    public List<PlaceGalleryImage> Gallery { get; set; } = [];
    public List<PlaceHours> Hours { get; set; } = [];
    public List<string> Amenities { get; set; } = [];
    public List<PlaceAction> Actions { get; set; } = [];
    public bool CheckInEnabled { get; set; } = true;
    public string Tone { get; set; } = "tile4";
    public string Icon { get; set; } = "pin";
    /// <summary>Demo: mock'taki örnek mesafe (gerçek mesafe /places/nearby'da hesaplanır).</summary>
    public int? DistanceMeters { get; set; }
    public int Order { get; set; }
}

public sealed class PlaceGalleryImage { public string? Url { get; set; } public string Tone { get; set; } = "teal"; public string? Alt { get; set; } }
public sealed class PlaceHours { public string Days { get; set; } = ""; public string? Hours { get; set; } public bool Closed { get; set; } }
public sealed class PlaceAction { public string Type { get; set; } = "checkin"; public string Title { get; set; } = ""; public string? TargetId { get; set; } public int? Buan { get; set; } }

/// <summary>Harita kategori çipi.</summary>
public sealed class MapCategory
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public string Color { get; set; } = "primary";
    public int Order { get; set; }
}

/// <summary>Harita pini (places | events | opportunities katmanı). map.pins.json'dan seed edilir.</summary>
public sealed class MapPin
{
    public string Id { get; set; } = "";
    public string Layer { get; set; } = "places";
    public string Name { get; set; } = "";
    public double Lat { get; set; }
    public double Lng { get; set; }
    public string CategoryId { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public string Status { get; set; } = "";
    public string StatusTone { get; set; } = "ok";
    public string? Color { get; set; }
    public string Tone { get; set; } = "tile4";
    public string Icon { get; set; } = "pin";
    public string? TargetId { get; set; }
    public int Order { get; set; }
}

public sealed class EventsConfig :
    IEntityTypeConfiguration<EventCategory>, IEntityTypeConfiguration<Event>, IEntityTypeConfiguration<EventApplication>,
    IEntityTypeConfiguration<EventIdempotencyRecord>, IEntityTypeConfiguration<Place>, IEntityTypeConfiguration<MapCategory>, IEntityTypeConfiguration<MapPin>
{
    public void Configure(EntityTypeBuilder<EventCategory> b) => b.HasKey(x => x.Id);

    public void Configure(EntityTypeBuilder<Event> b)
    {
        b.HasKey(x => x.Id);
        b.HasIndex(x => x.StartsAt);
        b.HasIndex(x => x.CategoryId);
        b.Property(x => x.Attendees).AsJson();
        b.Property(x => x.Tags).AsJson();
        b.Ignore(x => x.QuotaMonths);
        b.Ignore(x => x.IsFull);
    }

    public void Configure(EntityTypeBuilder<EventApplication> b) => b.HasIndex(x => new { x.UserId, x.EventId });

    public void Configure(EntityTypeBuilder<EventIdempotencyRecord> b) => b.HasKey(x => x.Key);

    public void Configure(EntityTypeBuilder<Place> b)
    {
        b.HasKey(x => x.Id);
        b.HasIndex(x => x.CategoryId);
        b.Property(x => x.Gallery).AsJson();
        b.Property(x => x.Hours).AsJson();
        b.Property(x => x.Amenities).AsJson();
        b.Property(x => x.Actions).AsJson();
    }

    public void Configure(EntityTypeBuilder<MapCategory> b) => b.HasKey(x => x.Id);

    public void Configure(EntityTypeBuilder<MapPin> b)
    {
        b.HasKey(x => x.Id);
        b.HasIndex(x => x.Layer);
    }
}
