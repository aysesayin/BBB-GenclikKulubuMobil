using System.Runtime.CompilerServices;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>
/// BUAN modülü: cüzdan/seviye/seri/geçmiş, görevler ve görev akışları (çark, QR, adım, video, quiz),
/// pazar (ödül takası), sosyal (lig, rozet, davet), oyunlar, Çek Kazan. Her alt grup kendi dosyasında.
/// </summary>
public static class BuanEndpoints
{
    public static void MapBuanEndpoints(this RouteGroupBuilder api)
    {
        // Kayıt kancasını (cüzdan açma + hoş geldin bonusu) yükle.
        RuntimeHelpers.RunClassConstructor(typeof(BuanHooks).TypeHandle);
        BuanHooks.Touch();

        var buan = api.MapGroup("/buan").WithTags("Buan");
        buan.MapBuanWalletEndpoints();
        buan.MapBuanTaskEndpoints();
        buan.MapBuanQuizVideoEndpoints();
        buan.MapBuanMarketEndpoints();
        buan.MapBuanSocialEndpoints();
        api.MapGamesEndpoints();
        api.MapPhotoReportEndpoints();
    }
}
