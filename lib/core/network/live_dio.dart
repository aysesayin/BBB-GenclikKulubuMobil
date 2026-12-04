import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../session/session_controller.dart';
import '../storage/secure_storage.dart';
import 'api_endpoints.dart';
import 'dio_client.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/error_interceptor.dart';
import 'interceptors/live_token_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/refresh_interceptor.dart';
import 'token_refresher.dart';

/// Canlı API istemcisinin Dio'su (zarfsız, Türkçe uçlar) ve önleyici sırası.
///
/// Jeton yenileme ayrı, önleyicisiz bir Dio ile yapılır ([TokenRefresher]); reddedilen yenileme oturumu kapatır.
/// [language]: `Accept-Language` (uygulama dili). [adapter] yalnız testte verilir: sahte sunucuyu hem bu istemci
/// hem yenileme istemcisi kullanır.
Dio createLiveDio({
  required String baseUrl,
  required SecureStorage secure,
  required SessionController session,
  String Function()? language,
  HttpClientAdapter? adapter,
}) {
  Dio bare() {
    final d = Dio(DioClient.baseOptions().copyWith(baseUrl: baseUrl));
    if (adapter != null) d.httpClientAdapter = adapter;
    return d;
  }

  final refresher = TokenRefresher(
    dio: bare()..interceptors.addAll([if (kDebugMode) LoggingInterceptor()]),
    secure: secure,
    path: LiveEndpoints.refreshToken,
    onRejected: session.signOut,
  );
  final live = bare();
  live.interceptors.addAll([
    AuthInterceptor(secure, language: language),
    LiveTokenInterceptor(refresher: refresher, secure: secure),
    if (kDebugMode) LoggingInterceptor(),
    ErrorInterceptor(),
    RefreshInterceptor(dio: live, secure: secure, refresher: refresher),
  ]);
  return live;
}
