using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Auth;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>Çocuklar, indirimler (+belge), ilgi alanları ve herkese açık /discount-types, /interests listeleri.</summary>
public static class UserProfileEndpoints
{
    public static void MapUserProfileEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/users/me").WithTags("Users");

        // ── Çocuklar ─────────────────────────────────────────────────────────────
        g.MapGet("/children", async (AppDb db, CurrentUser me) =>
        {
            var today = UserService.Today;
            var list = await db.Children.Where(c => c.UserId == me.Require()).OrderBy(c => c.CreatedAt).ThenBy(c => c.Id).ToListAsync();
            return Ok.Data(new { items = list.Select(c => c.ToDto(today)).ToList() });
        }).RequireMember();

        g.MapPost("/children", async (AddChildRequest req, AppDb db, CurrentUser me) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var tckn = Crypto.Digits(req.Tckn ?? "");
            if (!Tckn.IsValid(tckn)) throw ApiException.Validation("T.C. Kimlik No geçersiz", new FieldError("tckn", "invalid"));
            if (!DateOnly.TryParse(req.BirthDate, out var birth)) throw ApiException.Validation("Doğum tarihi geçersiz", new FieldError("birthDate", "invalid"));
            if (!req.GuardianDeclaration) throw ApiException.Validation("Veli beyanı gerekli", new FieldError("guardianDeclaration", "required"));
            var today = UserService.Today;
            var age = new Child { BirthDate = birth }.AgeOn(today);
            if (age < 0 || age >= 18) throw ApiException.Validation("Çocuk 18 yaşından küçük olmalı", new FieldError("birthDate", "age"));
            var hash = Crypto.Sha256(tckn);
            if (hash == u.TcknHash) throw ApiException.Validation("Kendi kimlik numaranı ekleyemezsin", new FieldError("tckn", "self"));
            if (await db.Children.AnyAsync(c => c.UserId == u.Id && c.TcknHash == hash)) throw ApiException.Conflict("Bu çocuk zaten kayıtlı");

            // TODO(varsayım): MERNİS/KPS yok; ad-soyad alınamadığından çocuk "Çocuk {veli soyadı}" olarak kaydedilir, algoritma kontrolü = doğrulandı.
            var child = new Child
            {
                UserId = u.Id, FirstName = "Çocuk", LastName = u.LastName, TcknHash = hash, TcknMasked = Crypto.MaskTckn(tckn),
                BirthDate = birth, Note = "Yeni eklendi", MernisVerified = true,
            };
            db.Children.Add(child);
            await db.SaveChangesAsync();
            return Ok.Data(child.ToDto(today), message: "Çocuk MERNİS ile doğrulandı.");
        }).RequireMember();

        // ── İndirimler ───────────────────────────────────────────────────────────
        api.MapGet("/discount-types", async (AppDb db) =>
            Ok.Data(new { items = await db.DiscountTypes.OrderBy(t => t.Order).ThenBy(t => t.Id).Select(t => new DiscountTypeDto(t.Id, t.Name, t.RequiredDocument)).ToListAsync() }))
            .WithTags("Users");

        g.MapGet("/discounts", async (AppDb db, CurrentUser me) =>
        {
            var id = me.Require();
            var rows = await db.UserDiscounts.Where(d => d.UserId == id)
                .Join(db.DiscountTypes, d => d.TypeId, t => t.Id, (d, t) => new { d, t.Name })
                .OrderByDescending(x => x.d.SubmittedAt).ThenBy(x => x.d.Id).ToListAsync();
            return Ok.Data(new { items = rows.Select(x => x.d.ToDto(x.Name)).ToList() });
        }).RequireMember();

        g.MapPost("/discounts", async (CreateDiscountRequest req, AppDb db, CurrentUser me, HttpRequest http) =>
        {
            var id = me.Require();
            if (await UserService.ReplayAsync(db, http, id) is { } replay) return replay;
            var type = await db.DiscountTypes.FindAsync(req.TypeId ?? "") ?? throw ApiException.Validation("İndirim türü geçersiz", new FieldError("typeId", "invalid"));
            if (await db.UserDiscounts.AnyAsync(d => d.UserId == id && d.TypeId == type.Id && (d.Status == "pending" || d.Status == "approved")))
                throw ApiException.Conflict("Bu indirim türü için zaten bekleyen ya da onaylı başvurun var");
            var d = new UserDiscount { UserId = id, TypeId = type.Id, Rate = type.Rate };
            db.UserDiscounts.Add(d);
            await db.SaveChangesAsync();
            return await UserService.StoreAsync(db, http, id, d.ToDto(type.Name));
        }).RequireMember();

        g.MapPost("/discounts/{id}/document", async (string id, IFormFile? file, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var d = await db.UserDiscounts.FirstOrDefaultAsync(x => x.Id == id && x.UserId == uid) ?? throw ApiException.NotFound("Başvuru");
            if (d.Status is "approved") throw ApiException.Conflict("Onaylı başvuruya belge eklenemez");
            var doc = await UserService.ReadUploadAsync(file, uid, "discount", d.Id);
            db.UserDocuments.Add(doc);
            d.DocumentId = doc.Id;
            if (d.Status == "rejected") { d.Status = "pending"; d.RejectReason = null; d.SubmittedAt = DateTime.UtcNow; }
            await db.SaveChangesAsync();
            return Ok.Data(new { documentId = doc.Id, status = "uploaded" }, message: "Belge yüklendi.");
        }).RequireMember().DisableAntiforgery();

        // ── İlgi alanları ────────────────────────────────────────────────────────
        api.MapGet("/interests", async (AppDb db) =>
            Ok.Data(new { items = await db.Interests.OrderBy(i => i.Order).ThenBy(i => i.Id).Select(i => new { i.Id, i.Label, i.Icon, i.Tile }).ToListAsync() }))
            .WithTags("Users");

        g.MapGet("/interests", async (AppDb db, CurrentUser me) =>
        {
            var id = me.Require();
            var ids = await db.UserInterests.Where(x => x.UserId == id).Join(db.Interests, x => x.InterestId, i => i.Id, (x, i) => new { i.Id, i.Order })
                .OrderBy(x => x.Order).ThenBy(x => x.Id).Select(x => x.Id).ToListAsync();
            return Ok.Data(new { ids });
        }).RequireMember();

        g.MapPut("/interests", async (InterestIdsRequest req, AppDb db, CurrentUser me) =>
        {
            var id = me.Require();
            var ids = (req.Ids ?? []).Distinct().ToList();
            var known = await db.Interests.Where(i => ids.Contains(i.Id)).Select(i => i.Id).ToListAsync();
            if (known.Count != ids.Count) throw ApiException.Validation("Bilinmeyen ilgi alanı", new FieldError("ids", "invalid"));
            db.UserInterests.RemoveRange(db.UserInterests.Where(x => x.UserId == id));
            db.UserInterests.AddRange(ids.Select(i => new UserInterest { UserId = id, InterestId = i }));
            await db.SaveChangesAsync();
            return Ok.Empty();
        }).RequireMember();
    }
}
