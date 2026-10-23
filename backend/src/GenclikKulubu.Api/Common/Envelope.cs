using System.Text.Json.Serialization;

namespace GenclikKulubu.Api.Common;

/// <summary>Standart yanıt zarfı: { success, data, message, errors[], meta }. Mobil uygulama bunu bekler.</summary>
public sealed record Envelope<T>(
    bool Success,
    T? Data,
    string Message = "",
    IReadOnlyList<FieldError>? Errors = null,
    PageMeta? Meta = null);

public sealed record FieldError(string Field, string Message);

public sealed record PageMeta(int Page, int PageSize, int Total);

public static class Ok
{
    public static IResult Data<T>(T data, PageMeta? meta = null, string message = "") =>
        Results.Ok(new Envelope<T>(true, data, message, [], meta));

    public static IResult Empty(string message = "") =>
        Results.Ok(new Envelope<object>(true, new { }, message, []));
}

/// <summary>İş kuralı hataları; middleware doğru HTTP koduna ve zarfa çevirir.</summary>
public class ApiException(int status, string message, IReadOnlyList<FieldError>? errors = null) : Exception(message)
{
    public int Status { get; } = status;
    public IReadOnlyList<FieldError> Errors { get; } = errors ?? [];

    public static ApiException NotFound(string what = "Kayıt") => new(404, $"{what} bulunamadı");
    public static ApiException Unauthorized() => new(401, "Oturum gerekli");
    public static ApiException Forbidden(string message) => new(403, message);
    public static ApiException Conflict(string message) => new(409, message);
    public static ApiException Validation(string message, params FieldError[] errors) => new(422, message, errors);
    public static ApiException RateLimited(string message = "Çok sık istek") => new(429, message);
}

public sealed class EnvelopeExceptionMiddleware(RequestDelegate next, ILogger<EnvelopeExceptionMiddleware> log)
{
    public async Task Invoke(HttpContext ctx)
    {
        try
        {
            await next(ctx);
            // Yetki katmanından gelen çıplak 401/403'leri zarfa sar.
            if (!ctx.Response.HasStarted && ctx.Response.StatusCode is 401 or 403 && ctx.Response.ContentLength is null)
            {
                var msg = ctx.Response.StatusCode == 401 ? "Oturum gerekli" : "Bu işlem için yetkin yok";
                await ctx.Response.WriteAsJsonAsync(new Envelope<object>(false, null, msg, []));
            }
        }
        catch (ApiException e)
        {
            ctx.Response.StatusCode = e.Status;
            await ctx.Response.WriteAsJsonAsync(new Envelope<object>(false, null, e.Message, e.Errors));
        }
        catch (Exception e)
        {
            log.LogError(e, "İşlenmeyen hata {Path}", ctx.Request.Path);
            ctx.Response.StatusCode = 500;
            await ctx.Response.WriteAsJsonAsync(new Envelope<object>(false, null, "Beklenmeyen bir hata oluştu", []));
        }
    }
}

/// <summary>Sayfalama sorgu parametreleri (?page=&pageSize=).</summary>
public sealed record Paging(int Page = 1, int PageSize = 20)
{
    public int Skip => Math.Max(0, (Page - 1) * PageSize);
    public int Take => Math.Clamp(PageSize, 1, 100);
    public PageMeta Meta(int total) => new(Page, Take, total);
}
