import 'package:dio/dio.dart';

import '../storage/secure_storage.dart';

/// [TokenRefresher.refresh] sonucu.
enum RefreshResult {
  /// Yeni jetonlar güvenli depoya yazıldı.
  refreshed,

  /// Sunucu yenileme jetonunu açıkça reddetti (geçersiz, süresi dolmuş ya da hesap kapalı) → oturum kapatıldı.
  rejected,

  /// Geçici hata (bağlantı yok, zaman aşımı, 429, 5xx, ara katmanın başka 4xx'i) → oturum korunur; sonraki istek
  /// yeniden dener.
  failed,
}

/// Erişim jetonunu yeniler.
///
/// - **Kendi Dio'su vardır**, ana istemcinin önleyicilerinden geçmez. Bir önleyicinin içinden aynı istemciyle istek
///   atmak Dio'nun `QueuedInterceptor` kuyruğunda kilitlenir: dış istek, kuyrukta kendi arkasında bekleyen yenilemeyi
///   bekler ve hiçbir istek sonuçlanmaz.
/// - **Tek uçuş:** aynı anda gelen tüm çağrılar aynı yenilemeyi bekler. Sunucu jetonu döndürür (her yenilemede yeni
///   çift üretilir, eski yenileme jetonu geçersizleşir); aynı jetonla ikinci bir yenileme 401 alır ve oturumu düşürürdü.
class TokenRefresher {
  TokenRefresher({
    required Dio dio,
    required SecureStorage secure,
    required this.path,
    this.envelope = false,
    Future<void> Function()? onRejected,
  }) : _dio = dio,
       _secure = secure,
       _onRejected = onRejected;

  final Dio _dio;
  final SecureStorage _secure;

  /// Sunucu yenileme jetonunu reddettiğinde (oturum kapatma).
  final Future<void> Function()? _onRejected;

  /// Canlı: `LiveEndpoints.refreshToken`, zarfsız `TokenYaniti`. Mock / yerel: `{data:{…}}` zarfı ([envelope]).
  final String path;
  final bool envelope;

  Future<RefreshResult>? _inFlight;

  /// Süren bir yenileme varsa onu bekler, yoksa yenisini başlatır. Hata fırlatmaz (beklenmedik hata → [RefreshResult.failed]).
  Future<RefreshResult> refresh() => _inFlight ??= _guarded().whenComplete(() => _inFlight = null);

  Future<RefreshResult> _guarded() async {
    try {
      return await _run();
    } on Object {
      return RefreshResult.failed;
    }
  }

  Future<RefreshResult> _run() async {
    final sent = await _secure.refreshToken;
    if (sent == null) return _reject(sent);
    final Map<String, dynamic>? data;
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: {'refreshToken': sent});
      data = envelope ? (res.data?['data'] as Map?)?.cast<String, dynamic>() : res.data;
    } on DioException catch (e) {
      return isRejection(e.response?.statusCode, _code(e.response?.data)) ? _reject(sent) : RefreshResult.failed;
    }
    // Yenileme sürerken çıkış yapıldıysa (ya da başka hesapla girildiyse) gelen jetonlar yazılmaz.
    if (await _secure.refreshToken != sent) return RefreshResult.failed;
    try {
      await saveFrom(data, _secure, fallbackRefresh: sent);
    } on StateError {
      return _reject(sent);
    }
    return RefreshResult.refreshed;
  }

  /// Reddedilen jeton hâlâ depodaysa oturum kapatılır (bu arada yeni oturum açıldıysa ona dokunulmaz).
  Future<RefreshResult> _reject(String? sent) async {
    if (await _secure.refreshToken == sent) await _onRejected?.call();
    return RefreshResult.rejected;
  }

  /// Oturumu kapatan kesin ret (site ve panelle aynı kural, web `oturum-yenileyici.ts`): 401 (jeton geçersiz ya da
  /// süresi dolmuş) ya da hesabın kapalı olduğunu söyleyen 403 ([rejectingCodes]). Başka 4xx (WAF'ın 403'ü, 429,
  /// 400…) geçicidir: jeton korunur, bir sonraki istek yeniden dener.
  static bool isRejection(int? status, [String? code]) => status == 401 || (status == 403 && rejectingCodes.contains(code));

  /// Kesin ret sayılan 403 kodları (`vatandas.yasakli`: hesap kullanıma kapalı, `kullanici.pasif`: hesap aktif değil).
  static const rejectingCodes = {'vatandas.yasakli', 'kullanici.pasif'};

  static String? _code(Object? body) => switch (body) {
    {'kod': final String kod} => kod,
    _ => null,
  };

  /// Yenileme yanıtını güvenli depoya yazar (`TokenYaniti`). Yanıtta erişim jetonu yoksa [StateError].
  static Future<void> saveFrom(Map<String, dynamic>? data, SecureStorage secure, {required String fallbackRefresh}) async {
    final access = data?['accessToken'] as String?;
    if (access == null) throw StateError('refresh yanıtı token içermiyor');
    final expiry = data?['accessTokenBitis'] as String?;
    await secure.saveTokens(
      access: access,
      refresh: data?['refreshToken'] as String? ?? fallbackRefresh,
      accessExpiry: expiry == null ? null : DateTime.tryParse(expiry),
      sessionId: data?['oturumId'] as String?,
    );
  }
}
