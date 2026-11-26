import 'package:dio/dio.dart';

import '../../storage/secure_storage.dart';
import '../api_endpoints.dart';
import 'refresh_interceptor.dart';

/// Canlı API `ClockSkew=0` ile çalışır: erişim jetonu bitmeden ([margin] kala)
/// istek öncesi yenilenir. 401 sonrası yenileme yine [RefreshInterceptor]'dadır.
class LiveTokenInterceptor extends QueuedInterceptor {
  LiveTokenInterceptor({required Dio dio, required SecureStorage secure, this.margin = const Duration(seconds: 45)})
    : _dio = dio,
      _secure = secure;

  final Dio _dio;
  final SecureStorage _secure;
  final Duration margin;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.path.startsWith('/auth/')) return handler.next(options);
    final expiry = await _secure.accessExpiry;
    final refresh = await _secure.refreshToken;
    if (expiry != null && refresh != null && DateTime.now().toUtc().add(margin).isAfter(expiry)) {
      try {
        final res = await _dio.post<Map<String, dynamic>>(LiveEndpoints.refreshToken, data: {'refreshToken': refresh});
        await RefreshInterceptor.saveFrom(res.data, _secure, fallbackRefresh: refresh);
        options.headers['Authorization'] = 'Bearer ${await _secure.accessToken}';
      } on Object {
        // Yenileme başarısızsa istek eski jetonla gider; 401 gelirse RefreshInterceptor oturumu kapatır.
      }
    }
    handler.next(options);
  }
}
