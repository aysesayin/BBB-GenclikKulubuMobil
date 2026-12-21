import 'package:dio/dio.dart';

import '../../storage/secure_storage.dart';
import '../token_refresher.dart';

/// 401 alındığında jetonu yeniler ve isteği bir kez tekrarlar. Sunucu yenileme jetonunu reddederse [TokenRefresher]
/// oturumu kapatır (misafire düşer); ağ hatasında oturum korunur ve istek hatayla döner.
///
/// Düz [Interceptor]: tekrar isteği aynı istemciden geçer. Kuyruklu önleyicide tekrar da hata verirse o hata kuyrukta
/// dış isteği, dış istek de tekrarı beklerdi (kilitlenme). Eş zamanlı 401'ler tek yenilemeyi paylaşır.
class RefreshInterceptor extends Interceptor {
  RefreshInterceptor({required Dio dio, required SecureStorage secure, required TokenRefresher refresher})
    : _dio = dio,
      _secure = secure,
      _refresher = refresher;

  final Dio _dio;
  final SecureStorage _secure;
  final TokenRefresher _refresher;

  static const _retried = 'x-retried';

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final isAuthCall = req.path.startsWith('/auth/');
    if (err.response?.statusCode != 401 || isAuthCall || req.extra[_retried] == true) {
      return handler.next(err);
    }
    final current = await _secure.accessToken;
    if (current == null) return handler.next(err); // misafir
    // İstek eski jetonla gittiyse başka bir istek jetonu zaten yeniledi: yenilemeden tekrarla.
    // 401'in kodu (ör. `cocuk.oturum_kapandi`) yenileme reddedilirse giriş ekranında nedeni söylemek içindir.
    final cause = TokenRefresher.codeOf(err.response?.data);
    if (req.headers['Authorization'] == 'Bearer $current' && await _refresher.refresh(cause: cause) != RefreshResult.refreshed) {
      return handler.next(err);
    }
    req.extra[_retried] = true;
    // Çok parçalı gövde (belge yükleme) yalnız bir kez gönderilebilir.
    if (req.data case final FormData form) req.data = form.clone();
    try {
      handler.resolve(await _dio.fetch<Object?>(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
