import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

import '../session/session_controller.dart';
import '../storage/secure_storage.dart';
import 'api_endpoints.dart';
import 'dio_client.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/child_access_interceptor.dart';
import 'interceptors/error_interceptor.dart';
import 'interceptors/live_token_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/refresh_interceptor.dart';
import 'token_refresher.dart';

/// Canlı API istemcisinin Dio'su (zarfsız, Türkçe uçlar) ve önleyici sırası.
///
/// Jeton yenileme ayrı, önleyicisiz bir Dio ile yapılır ([TokenRefresher]); reddedilen yenileme oturumu kapatır.
/// [language]: `Accept-Language` (uygulama dili). [adapter] yalnız testte verilir: sahte sunucuyu hem bu istemci
/// hem yenileme istemcisi kullanır. [onChildPermissionOff]: bir istek 403 `cocuk.izin_kapali` aldı (çocuk erişimi
/// yenilenir, bkz. [ChildAccessInterceptor]). [onChildRestricted]: çocuk kısıtı 403'ü ("Velinin işi" kutusu).
Dio createLiveDio({
  required String baseUrl,
  required SecureStorage secure,
  required SessionController session,
  String Function()? language,
  HttpClientAdapter? adapter,
  void Function()? onChildPermissionOff,
  void Function(ChildRestriction r)? onChildRestricted,
}) {
  Dio bare() {
    final d = Dio(DioClient.baseOptions().copyWith(baseUrl: baseUrl));
    if (adapter != null) {
      d.httpClientAdapter = adapter;
    } else if (!kIsWeb) {
      // Dio'nun varsayılanı boştaki bağlantıyı 3 sn'de kapatır: ekranlar arası geçişte çoğu istek yeniden TCP + TLS el
      // sıkışması öderdi. Sunucu (openresty) boştaki bağlantıyı en az 45 sn açık tutuyor (15 Ara 2026 ölçümü).
      d.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..idleTimeout = const Duration(seconds: 25),
      );
    }
    return d;
  }

  final refresher = TokenRefresher(
    dio: bare()..interceptors.addAll([if (kDebugMode) LoggingInterceptor()]),
    secure: secure,
    path: LiveEndpoints.refreshToken,
    onRejected: session.signOut,
    onRejectReason: session.noteRejection,
  );
  final live = bare();
  live.interceptors.addAll([
    AuthInterceptor(secure, language: language),
    LiveTokenInterceptor(refresher: refresher, secure: secure),
    if (kDebugMode) LoggingInterceptor(),
    ErrorInterceptor(),
    if (onChildPermissionOff != null)
      ChildAccessInterceptor(onPermissionOff: onChildPermissionOff, onRestricted: onChildRestricted),
    RefreshInterceptor(dio: live, secure: secure, refresher: refresher),
  ]);
  return live;
}
