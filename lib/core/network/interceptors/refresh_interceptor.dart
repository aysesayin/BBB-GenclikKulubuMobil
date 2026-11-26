import 'package:dio/dio.dart';

import '../../session/session_controller.dart';
import '../../storage/secure_storage.dart';
import '../api_endpoints.dart';

/// 401 alındığında refresh token ile yeni access token alır ve isteği
/// bir kez tekrarlar. Refresh başarısızsa oturum kapatılır (misafire düşer).
class RefreshInterceptor extends QueuedInterceptor {
  RefreshInterceptor({
    required Dio dio,
    required SecureStorage secure,
    required SessionController session,
    this.refreshPath = ApiEndpoints.refreshToken,
    this.envelope = true,
  }) : _dio = dio,
       _secure = secure,
       _session = session;

  final Dio _dio;
  final SecureStorage _secure;
  final SessionController _session;

  /// Canlı API: `LiveEndpoints.refreshToken`, zarfsız `TokenYaniti`.
  final String refreshPath;
  final bool envelope;

  /// Yenileme sonucunu güvenli depoya yazar (zarflı `{data:{…}}` ya da düz `TokenYaniti`).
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

  static const _retried = 'x-retried';

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final isAuthCall = req.path.startsWith('/auth/');
    if (err.response?.statusCode != 401 || isAuthCall || req.extra[_retried] == true) {
      return handler.next(err);
    }
    final refresh = await _secure.refreshToken;
    if (refresh == null) return handler.next(err);
    try {
      final res = await _dio.post<Map<String, dynamic>>(refreshPath, data: {'refreshToken': refresh});
      final data = envelope ? (res.data?['data'] as Map?)?.cast<String, dynamic>() : res.data;
      await saveFrom(data, _secure, fallbackRefresh: refresh);
      req.headers['Authorization'] = 'Bearer ${await _secure.accessToken}';
      req.extra[_retried] = true;
      handler.resolve(await _dio.fetch<Object?>(req));
    } on Object {
      await _session.signOut();
      handler.next(err);
    }
  }
}
