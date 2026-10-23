using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;

namespace GenclikKulubu.Api.Common;

public static class JwtAuth
{
    public const string Scheme = JwtBearerDefaults.AuthenticationScheme;

    public static IServiceCollection AddJwtAuth(this IServiceCollection services, IConfiguration cfg)
    {
        var key = cfg["Jwt:Key"] ?? throw new InvalidOperationException("Jwt:Key eksik (appsettings)");
        services.AddAuthentication(Scheme).AddJwtBearer(o =>
        {
            o.TokenValidationParameters = new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = cfg["Jwt:Issuer"] ?? "genclik-kulubu",
                ValidateAudience = false,
                ValidateLifetime = true,
                ClockSkew = TimeSpan.FromSeconds(30),
                IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)),
            };
        });
        services.AddAuthorization();
        services.AddSingleton<TokenService>();
        return services;
    }
}

/// <summary>Access (15 dk) + refresh (30 gün) token üretimi.</summary>
public sealed class TokenService(IConfiguration cfg)
{
    private readonly SymmetricSecurityKey _key = new(Encoding.UTF8.GetBytes(cfg["Jwt:Key"]!));
    private readonly string _issuer = cfg["Jwt:Issuer"] ?? "genclik-kulubu";

    public string Access(string userId, string role = "member") => Issue(userId, role, TimeSpan.FromMinutes(15), "access");
    public string Refresh(string userId) => Issue(userId, "member", TimeSpan.FromDays(30), "refresh");

    public string? UserIdFromRefresh(string token)
    {
        try
        {
            var p = new JwtSecurityTokenHandler().ValidateToken(token, new TokenValidationParameters
            {
                ValidIssuer = _issuer, ValidateIssuer = true, ValidateAudience = false, IssuerSigningKey = _key,
            }, out _);
            return p.FindFirstValue("typ") == "refresh" ? p.FindFirstValue(ClaimTypes.NameIdentifier) : null;
        }
        catch { return null; }
    }

    private string Issue(string userId, string role, TimeSpan ttl, string typ)
    {
        var jwt = new JwtSecurityToken(
            issuer: _issuer,
            claims: [new(ClaimTypes.NameIdentifier, userId), new(ClaimTypes.Role, role), new("typ", typ)],
            expires: DateTime.UtcNow.Add(ttl),
            signingCredentials: new SigningCredentials(_key, SecurityAlgorithms.HmacSha256));
        return new JwtSecurityTokenHandler().WriteToken(jwt);
    }
}

/// <summary>İstekteki kullanıcı. Misafir uçlarında null olabilir; üye uçlarında Require() kullanın.</summary>
public sealed class CurrentUser
{
    private string? _id;

    public void Bind(HttpContext ctx) => _id = ctx.User.FindFirstValue(ClaimTypes.NameIdentifier);

    public string? Id => _id;
    public bool IsAuthenticated => _id is not null;
    public string Require() => _id ?? throw ApiException.Unauthorized();
}

public static class EndpointAuthExtensions
{
    /// <summary>Üye gerektiren uç: 401 zarfı; CurrentUser bağlanır.</summary>
    public static RouteHandlerBuilder RequireMember(this RouteHandlerBuilder b) =>
        b.RequireAuthorization().AddEndpointFilter(async (ctx, next) =>
        {
            ctx.HttpContext.RequestServices.GetRequiredService<CurrentUser>().Bind(ctx.HttpContext);
            return await next(ctx);
        });

    /// <summary>Misafire açık ama üye kimliği varsa okur.</summary>
    public static RouteHandlerBuilder OptionalMember(this RouteHandlerBuilder b) =>
        b.AddEndpointFilter(async (ctx, next) =>
        {
            ctx.HttpContext.RequestServices.GetRequiredService<CurrentUser>().Bind(ctx.HttpContext);
            return await next(ctx);
        });
}
