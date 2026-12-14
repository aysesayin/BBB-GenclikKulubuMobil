import 'package:dio/dio.dart';

import '../../storage/secure_storage.dart';
import '../token_refresher.dart';
import 'refresh_interceptor.dart';

/// Canlı API `ClockSkew=0` ile çalışır: erişim jetonu bitmeden ([margin] kala) istek öncesi yenilenir.
/// 401 sonrası yenileme [RefreshInterceptor]'dadır; ikisi aynı [TokenRefresher]'ı (tek uçuş) paylaşır.
///
/// Düz [Interceptor]: eş zamanlı istekler sıraya girmez, hepsi aynı yenilemeyi bekler. Yenileme kendi Dio'suyla
/// yapılır; bu istemciyi önleyicinin içinden çağırmak kuyruklu önleyicide kilitlenirdi.
class LiveTokenInterceptor extends Interceptor {
  LiveTokenInterceptor({required TokenRefresher refresher, required SecureStorage secure, this.margin = const Duration(seconds: 45)})
    : _refresher = refresher,
      _secure = secure;

  final TokenRefresher _refresher;
  final SecureStorage _secure;
  final Duration margin;

  /// Oturum uçları "bu cihaz"ı yenileme jetonuyla tanır: [currentRefreshHeader] başlığı ya da gövdede
  /// [currentRefreshField] alanı. Jeton her yenilemede döner; çağıranın okuduğu değer, istek öncesi yenilemede ya da
  /// 401 tekrarında eskir. Bu yüzden değer gönderim anında saklı jetonla yeniden yazılır (tekrar da bu önleyiciden geçer).
  static const currentRefreshHeader = 'X-Mevcut-Refresh-Token';
  static const currentRefreshField = 'mevcutRefreshToken';

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // `auth/*` yenileme tetiklemez: çıkış gövdesindeki yenileme jetonu bu arada döndürülse çıkış geçersiz kalırdı.
    if (options.path.startsWith('/auth/')) return handler.next(options);
    final expiry = await _secure.accessExpiry;
    if (expiry != null && DateTime.now().toUtc().add(margin).isAfter(expiry)) {
      final result = await _refresher.refresh();
      if (result == RefreshResult.refreshed) {
        final access = await _secure.accessToken;
        if (access != null) options.headers['Authorization'] = 'Bearer $access';
      } else if (result == RefreshResult.rejected) {
        // Oturum kapandı: istek misafir olarak gider (herkese açık uçlar çalışmaya devam eder).
        options.headers.remove('Authorization');
      }
      // failed (ağ hatası): istek eski jetonla gider; 401 gelirse RefreshInterceptor yeniden dener.
    }
    await _attachCurrentRefresh(options);
    handler.next(options);
  }

  Future<void> _attachCurrentRefresh(RequestOptions options) async {
    final data = options.data;
    final body = data is Map<String, Object?> && data.containsKey(currentRefreshField) ? data : null;
    final inHeader = options.headers.containsKey(currentRefreshHeader);
    if (!inHeader && body == null) return;
    final refresh = await _secure.refreshToken;
    if (refresh == null || refresh.isEmpty) return; // oturum kapandı: istek zaten misafir gider
    if (inHeader) options.headers[currentRefreshHeader] = refresh;
    if (body != null) options.data = <String, Object?>{...body, currentRefreshField: refresh};
  }
}
