import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../../storage/secure_storage.dart';

/// Bearer token, dil ve cihaz başlıklarını ekler.
class AuthInterceptor extends Interceptor {
  /// [language]: uygulamanın arayüz dili (sunucu misafirde içerik dilini `Accept-Language`'dan seçer);
  /// verilmezse cihaz dili.
  AuthInterceptor(this._secure, {String Function()? language}) : _language = language;

  final SecureStorage _secure;
  final String Function()? _language;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _secure.accessToken;
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    options.headers['Accept-Language'] = _language?.call() ?? WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final device = await _secure.deviceId;
    if (device != null) options.headers['X-Device-Id'] = device;
    handler.next(options);
  }
}
