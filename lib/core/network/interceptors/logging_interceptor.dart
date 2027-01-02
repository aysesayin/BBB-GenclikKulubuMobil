import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Yalnız debug derlemede; TCKN, şifre, token, kart gibi alanları maskeler (`kart` iç içe nesnenin tamamı).
class LoggingInterceptor extends Interceptor {
  static const _sensitive = {
    'tckn', 'password', 'newPassword', 'accessToken', 'refreshToken', 'otp', 'pin', 'code', 'kart', 'anahtar', 'araSayfaKey',
    'teslimAdresi', 'tcKimlikNo', 'dogumTarihi',
    // Bursa Hesabı işlemleri: doğrulama kodları, yeni iletişim bilgisi ve oturum jetonları (backend de loglamaz).
    'kod', 'eskiKod', 'yeniKod', 'totpKodu', 'yeniTelefon', 'yeniEposta', 'durumToken', 'mevcutRefreshToken',
    // Bilgi Yarışması turu: misafir turunun tek erişim anahtarı (backend de loglamaz).
    'turId',
    // Fatura adresi.
    'il', 'ilce', 'adres',
  };

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kDebugMode) debugPrint('→ ${options.method} ${options.path} ${_mask(options.data)}');
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    if (kDebugMode) debugPrint('← ${response.statusCode} ${response.requestOptions.path}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) debugPrint('✕ ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.path}');
    handler.next(err);
  }

  /// Gövdenin loglanan hâli: hassas alanlar `***`.
  @visibleForTesting
  static Object? mask(Object? data) => _mask(data);

  static Object? _mask(Object? data) {
    if (data is! Map) return data;
    return {for (final e in data.entries) e.key: _sensitive.contains(e.key) ? '***' : e.value};
  }
}
