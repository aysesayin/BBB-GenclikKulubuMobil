using System.Globalization;
using System.Net;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>Sahte 3D Secure sayfası: "Ödemeyi tamamla" düğmesi POST /cart/pay/{id}/confirm çağırır.</summary>
public static class PayPage
{
    public static string Html(ServiceOrder order)
    {
        var id = WebUtility.HtmlEncode(order.Id);
        var total = order.Total.ToString("N2", CultureInfo.GetCultureInfo("tr-TR"));
        var paid = order.Status == "paid";
        return $$"""
<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Sanal POS · Demo</title>
<style>
 body{font-family:system-ui,sans-serif;background:#f3f6f9;margin:0;display:flex;min-height:100vh;align-items:center;justify-content:center}
 .card{background:#fff;border-radius:16px;padding:28px;max-width:360px;width:90%;box-shadow:0 8px 30px rgba(0,0,0,.08)}
 h1{font-size:18px;margin:0 0 4px} .muted{color:#667;font-size:13px} .total{font-size:28px;font-weight:700;margin:18px 0}
 button{width:100%;padding:14px;border:0;border-radius:12px;background:#0d6b8a;color:#fff;font-size:16px;cursor:pointer}
 button[disabled]{background:#9bb} .ok{color:#1a7f37;font-weight:600;margin-top:14px}
</style></head><body>
<div class="card">
 <h1>Bursa Büyükşehir Gençlik Kulübü</h1>
 <div class="muted">Demo 3D Secure doğrulaması · Sipariş {{id}}</div>
 <div class="total">{{total}} ₺</div>
 <button id="pay" {{(paid ? "disabled" : "")}}>{{(paid ? "Ödendi" : "Ödemeyi tamamla")}}</button>
 <div id="msg" class="ok">{{(paid ? "Bu sipariş zaten ödendi. Uygulamaya dönebilirsin." : "")}}</div>
</div>
<script>
 document.getElementById('pay').onclick = async () => {
   const b = document.getElementById('pay'); b.disabled = true;
   const r = await fetch('/api/v1/cart/pay/{{id}}/confirm', { method: 'POST' });
   const j = await r.json();
   document.getElementById('msg').textContent = j.success ? 'Ödeme tamamlandı. Uygulamaya dönebilirsin.' : (j.message || 'Ödeme başarısız');
   if (!j.success) b.disabled = false; else b.textContent = 'Ödendi';
 };
</script></body></html>
""";
    }
}
