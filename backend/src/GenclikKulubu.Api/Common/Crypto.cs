using System.Security.Cryptography;
using System.Text;

namespace GenclikKulubu.Api.Common;

public static class Crypto
{
    /// <summary>TCKN eşleme için tuzlu SHA-256 (açık metin hiç saklanmaz).</summary>
    public static string Sha256(string value, string salt = "genclik-kulubu") =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(salt + ":" + value)));

    /// <summary>Şifre: PBKDF2 (100k, SHA-256), "salt:hash" biçiminde.</summary>
    public static string HashPassword(string password)
    {
        var salt = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, 100_000, HashAlgorithmName.SHA256, 32);
        return $"{Convert.ToBase64String(salt)}:{Convert.ToBase64String(hash)}";
    }

    public static bool VerifyPassword(string password, string stored)
    {
        var parts = stored.Split(':');
        if (parts.Length != 2) return false;
        var salt = Convert.FromBase64String(parts[0]);
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, 100_000, HashAlgorithmName.SHA256, 32);
        return CryptographicOperations.FixedTimeEquals(hash, Convert.FromBase64String(parts[1]));
    }

    public static string MaskTckn(string tckn) => tckn.Length == 11 ? $"{tckn[..4]}*****{tckn[9..]}" : "***********";
    public static string MaskPhone(string phone)
    {
        var d = new string(phone.Where(char.IsDigit).ToArray());
        if (d.Length == 10) d = "0" + d;
        return d.Length == 11 ? $"{d[..4]} *** ** {d[9..]}" : phone;
    }
    public static string MaskEmail(string? email)
    {
        if (string.IsNullOrEmpty(email) || !email.Contains('@')) return "";
        var at = email.IndexOf('@');
        var local = email[..at];
        return local.Length <= 2 ? $"{local[0]}***{email[at..]}" : $"{local[0]}***{local[^1]}{email[at..]}";
    }

    public static string Digits(string s) => new(s.Where(char.IsDigit).ToArray());
    public static string Code(int digits) => RandomNumberGenerator.GetInt32((int)Math.Pow(10, digits)).ToString().PadLeft(digits, '0');
}
