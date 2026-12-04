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
    handler.next(options);
  }
}
