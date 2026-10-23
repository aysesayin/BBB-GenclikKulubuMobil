using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/services/groups, /pools, /sports-branches, /tennis-products, /facilities/{id}/items — katalog (misafire açık).</summary>
public static class FacilityEndpoints
{
    public static void MapFacilityEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/services").WithTags("Services");

        g.MapGet("/groups", async (AppDb db) =>
            Ok.Data(await db.ServiceGroups.OrderBy(x => x.Order)
                .Select(x => new { x.Id, x.Title, x.Subtitle, x.Icon, x.Tile, x.Route }).ToListAsync()));

        g.MapGet("/pools", async (AppDb db) =>
        {
            var items = await db.Pools.OrderBy(p => p.Order).Select(p => new { p.Id, p.Name, p.District, p.TypeLabel, p.Tile }).ToListAsync();
            return Ok.Data(new { items, ageRules = SessionCatalog.PoolAgeRules, dailySwimConfirmation = true });
        });

        g.MapGet("/sports-branches", async (AppDb db) =>
        {
            var terms = await db.SportTerms.OrderBy(t => t.Order).Select(t => new { t.Id, t.Label }).ToListAsync();
            var ageGroups = await db.AgeGroups.OrderBy(a => a.Order).Select(a => new { a.Id, a.Label }).ToListAsync();
            var branches = await db.SportBranches.OrderBy(b => b.Order).ToListAsync();
            // Kalan kontenjan canlı: kalemin gelecekteki açık seansları içindeki en yüksek boş yer.
            var itemIds = branches.SelectMany(b => b.Offers.Select(o => o.ItemId)).Distinct().ToList();
            var left = await SessionCatalog.LeftByItemAsync(db, itemIds);
            return Ok.Data(new
            {
                terms, ageGroups,
                branches = branches.Select(b => new
                {
                    b.Id, b.Name, b.Icon, b.Tile,
                    offers = b.Offers.Select(o => new { o.TermId, o.AgeGroupId, o.ItemId, left = left.TryGetValue(o.ItemId, out var l) ? l : o.Left }),
                }),
            });
        });

        g.MapGet("/tennis-products", async (AppDb db) =>
            Ok.Data(await db.TennisProducts.OrderBy(t => t.Order)
                .Select(t => new { t.Id, t.ItemId, t.Name, t.Subtitle, t.Tile, t.AgeGroupIds }).ToListAsync()));

        g.MapGet("/facilities/{facilityId}/items", async (string facilityId, AppDb db) =>
        {
            var items = await db.ServiceItems.Where(i => i.FacilityId == facilityId).OrderBy(i => i.Order)
                .Select(i => new { i.Id, i.FacilityId, i.Title, i.Tags, i.Price, i.PriceUnit, i.Tile, i.Icon }).ToListAsync();
            if (items.Count == 0 && !await db.Pools.AnyAsync(p => p.Id == facilityId)) throw ApiException.NotFound("Tesis");
            return Ok.Data(items);
        });
    }
}
