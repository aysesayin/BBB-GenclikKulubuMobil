// Mobil E2E API yardımcıları — web E2E'sinin `panel/site/tests/e2e/yardimcilar.ts` karşılığı (aynı sözleşme: yerel
// GK API'si, demo seed, OTP kodu yanıtta). İstekler testin koştuğu cihazdan gider: emülatörde host 10.0.2.2.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// API kökü (`/api/v1` dahil). Uygulamanın canlı istemcisiyle aynı define: `--dart-define=LIVE_API_BASE=…`.
const apiBase = String.fromEnvironment('LIVE_API_BASE', defaultValue: 'http://10.0.2.2:5199/api/v1');

/// Demo vatandaş telefonları 0-tabanlı: `555000000{0,1,2,3,6,8,9}`, `55500000{10,11,12}`. `…03` (2 çocuk) veli.
/// OTP telefon başına 5 sn bekletir (`otp.cok_sik_istek`): web E2E'si gibi her senaryo kendi numarasını kullanır.
abstract final class DemoPhones {
  /// Profil senaryosu — çocuklu veli (dolu ekranlar); web `VELI_TELEFONU`.
  static const parent = '5550000003';

  /// Favoriler senaryosu (yalnız bu dosyada; web `favoriler.spec.ts` `5550009106` kullanır, çakışmasın).
  static const favorites = '5550000008';

  /// Çocuk profili velisi (`DemoVerisi.CocukProfili.cs`); çocuğu "Ada" 12 yaşında (Minik üye). Web `COCUK_VELISI_TELEFONU`.
  static const childParent = '5550009201';
}

/// Yönetici (demo `BaslangicYoneticisi`); web `yoneticiOturumu`.
const _adminUser = 'admin';
const _adminPassword = 'DegistirBeniHemen123';

/// API oturumu (web `ApiOturumu`). [accessExpiry]/[sessionId] uygulamanın güvenli deposuna gerçek girişteki gibi yazılır.
class ApiSession {
  const ApiSession({required this.access, required this.refresh, this.accessExpiry, this.sessionId});

  factory ApiSession.fromTokenJson(Map<String, dynamic> j) => ApiSession(
    access: j['accessToken'] as String,
    refresh: j['refreshToken'] as String,
    accessExpiry: DateTime.tryParse(j['accessTokenBitis'] as String? ?? ''),
    sessionId: j['oturumId'] as String?,
  );

  final String access, refresh;
  final DateTime? accessExpiry;
  final String? sessionId;
}

/// Yanıt: durum kodu ve (varsa) JSON gövdesi.
class ApiResponse {
  const ApiResponse(this.status, this.body);

  final int status;
  final Object? body;

  bool get ok => status >= 200 && status < 300;
  Map<String, dynamic> get map => (body as Map).cast<String, dynamic>();
  List<Map<String, dynamic>> get list => [for (final e in body! as List) (e as Map).cast<String, dynamic>()];

  @override
  String toString() => 'HTTP $status ${jsonEncode(body)}';
}

final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

/// Yetkili (ya da [session] verilmezse misafir) API çağrısı; web `apiCagir`. [path] `/api/v1` sonrası (`profil`, …).
Future<ApiResponse> apiCall(String path, {ApiSession? session, String method = 'GET', Object? body}) async {
  final uri = Uri.parse('$apiBase/${path.startsWith('/') ? path.substring(1) : path}');
  final req = await _client.openUrl(method, uri);
  req.headers.set(HttpHeaders.acceptHeader, 'application/json');
  req.headers.set(HttpHeaders.acceptLanguageHeader, 'tr');
  if (session != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${session.access}');
  if (body != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
  }
  final res = await req.close().timeout(const Duration(seconds: 30));
  final text = await res.transform(utf8.decoder).join();
  Object? json;
  if (text.isNotEmpty) {
    try {
      json = jsonDecode(text);
    } on FormatException {
      json = text;
    }
  }
  return ApiResponse(res.statusCode, json);
}

/// Beklenen durum değilse anlaşılır hatayla düşer.
Future<ApiResponse> apiExpect(String path, {ApiSession? session, String method = 'GET', Object? body, Set<int> ok = const {200, 201, 204}}) async {
  final r = await apiCall(path, session: session, method: method, body: body);
  if (!ok.contains(r.status)) throw StateError('$method $path → $r');
  return r;
}

/// OTP ile API oturumu (web `apiOturumu`). Aynı telefona 5 sn içinde ikinci kod istenemez: bekleyip yeniden dener.
/// Geliştirmede kod yanıtta döner (`Kimlik:KodYanittaDonsun`); dönmüyorsa API geliştirme ortamında değildir.
Future<ApiSession> apiSession(String phone, {String deviceName = 'e2e-mobil'}) async {
  String? code;
  for (var attempt = 0; attempt < 6 && code == null; attempt++) {
    final sent = await apiCall('auth/otp-gonder', method: 'POST', body: {'telefonNo': phone, 'amac': 'GIRIS'});
    if (sent.ok) {
      code = (sent.body as Map?)?['kod'] as String?;
      if (code == null) throw StateError('OTP kodu yanıtta yok — API geliştirme ortamında değil (KodYanittaDonsun)');
      break;
    }
    final kod = sent.body is Map ? (sent.body! as Map)['kod'] : null;
    if (sent.status == 429 || kod == 'otp.cok_sik_istek') {
      await Future<void>.delayed(const Duration(seconds: 6));
      continue;
    }
    throw StateError('OTP gönderilemedi ($phone): $sent');
  }
  if (code == null) throw StateError('OTP alınamadı ($phone) — bekleme sonrası da reddedildi');
  final verified = await apiExpect(
    'auth/otp-dogrula',
    method: 'POST',
    body: {'telefonNo': phone, 'kod': code, 'amac': 'GIRIS', 'cihazTipi': 'ANDROID', 'cihazAdi': deviceName},
    ok: {200},
  );
  return ApiSession.fromTokenJson(verified.map);
}

/// Yönetici oturumu (web `yoneticiOturumu`): `auth/yonetim/giris`.
Future<ApiSession> adminSession() async {
  final r = await apiExpect('auth/yonetim/giris', method: 'POST', body: {'kullaniciAdi': _adminUser, 'parola': _adminPassword}, ok: {200});
  return ApiSession.fromTokenJson(r.map);
}

/// API oturumunu kapatır (temizlik; cihaz/oturum listesinde birikmesin). Hata yutulur.
Future<void> apiSignOut(ApiSession s) async {
  try {
    await apiCall('auth/cikis', session: s, method: 'POST', body: {'refreshToken': s.refresh});
  } on Object {
    // temizlik
  }
}
