using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>/photo-reports/types, /photo-reports/mine, POST /photo-reports (multipart: photo, type, category, note, lat, lng) → moderasyon.</summary>
public static class PhotoReportEndpoints
{
    private static readonly HashSet<string> AllowedExt = [".jpg", ".jpeg", ".png", ".heic", ".webp"];
    private const long MaxBytes = 10 * 1024 * 1024;

    public static void MapPhotoReportEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/photo-reports").WithTags("PhotoReports");

        g.MapGet("/types", async (AppDb db) =>
            Ok.Data(await db.PhotoReportTypes.OrderBy(t => t.Order).Select(t => new { t.Id, t.Label, t.Reward, t.RequiresPhoto, t.Categories }).ToListAsync()));

        g.MapGet("/mine", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var items = await db.PhotoReports.Where(r => r.UserId == uid).OrderByDescending(r => r.CreatedAt).ToListAsync();
            return Ok.Data(items.Select(View));
        }).RequireMember();

        // Fotoğraf diske yazılır (Uploads:Dir, varsayılan <content root>/uploads). TODO(varsayım): nesne depolama + panel moderasyonu.
        g.MapPost("", async (HttpRequest http, AppDb db, CurrentUser me, IWebHostEnvironment env, IConfiguration cfg) =>
        {
            var uid = me.Require();
            if (!http.HasFormContentType) throw ApiException.Validation("multipart/form-data bekleniyor");
            var form = await http.ReadFormAsync();
            var typeId = form["type"].FirstOrDefault() ?? "";
            var type = await db.PhotoReportTypes.FindAsync(typeId) ?? throw ApiException.Validation("Gönderi türü geçersiz", new FieldError("type", "invalid"));
            var categoryId = form["category"].FirstOrDefault();
            if (categoryId is not null && type.Categories.All(c => c.Id != categoryId)) throw ApiException.Validation("Kategori geçersiz", new FieldError("category", "invalid"));
            var note = (form["note"].FirstOrDefault() ?? "").Trim();
            if (!type.RequiresPhoto && note.Length < 10) throw ApiException.Validation("Fikrini en az 10 karakterle yaz", new FieldError("note", "minLength"));
            var photo = form.Files.GetFile("photo");
            if (type.RequiresPhoto && photo is null) throw ApiException.Validation("Fotoğraf gerekli", new FieldError("photo", "required"));
            double? lat = double.TryParse(form["lat"].FirstOrDefault(), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var la) ? la : null;
            double? lng = double.TryParse(form["lng"].FirstOrDefault(), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var ln) ? ln : null;

            var report = new PhotoReport
            {
                UserId = uid, TypeId = type.Id, TypeLabel = type.Label, CategoryId = categoryId, Note = note, Lat = lat, Lng = lng, Reward = 0,
                Title = note.Length > 0 ? (note.Length > 40 ? note[..40] + "…" : note) : $"{type.Label} · {type.Categories.FirstOrDefault(c => c.Id == categoryId)?.Label ?? "gönderi"}",
                Status = "pending", StatusNote = "İnceleniyor",
            };
            if (photo is not null)
            {
                if (photo.Length == 0 || photo.Length > MaxBytes) throw ApiException.Validation("Fotoğraf 10 MB'ı geçemez", new FieldError("photo", "size"));
                var ext = Path.GetExtension(photo.FileName).ToLowerInvariant();
                if (!AllowedExt.Contains(ext)) ext = ".jpg";
                var dir = Path.Combine(cfg["Uploads:Dir"] ?? Path.Combine(env.ContentRootPath, "uploads"), "photo-reports");
                Directory.CreateDirectory(dir);
                var path = Path.Combine(dir, report.Id + ext);
                await using (var fs = File.Create(path)) await photo.CopyToAsync(fs);
                report.PhotoPath = path;
            }
            db.PhotoReports.Add(report);
            await db.SaveChangesAsync();
            return Ok.Data(View(report), message: "Gönderin alındı; moderasyondan sonra BUAN yüklenecek.");
        }).RequireMember().DisableAntiforgery();
    }

    private static object View(PhotoReport r) => new
    {
        r.Id, r.Title, r.CreatedAt, r.TypeLabel, r.Status, r.StatusNote, r.Reward,
        thumbnailUrl = (string?)null, // TODO(varsayım): CDN/nesne depolama URL'si
    };
}
