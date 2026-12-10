import '../../core/di/locator.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/session/session_controller.dart';
import '../../core/storage/cache_store.dart';
import '../../core/storage/secure_storage.dart';
import '../../data/models/auth/auth_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/profile_repository.dart';

/// Oturumun Bursa Hesabı izni bir işleme yetmediğinde (işlem durumu "yeniden bağlan", `scope_yetersiz`,
/// `merkezi_kimlik.yeniden_giris`) girişi uygulama içi pencerede yeniler: kişi oturumdan düşmez, tarayıcı açılmaz.
///
/// `null` → oturum yenilendi (çağıran ekranını tazeler). [CancelledException] → kişi pencereyi kapattı, oturum
/// olduğu gibi kalır. Diğer hatalar olağan hata iletisiyle gösterilir.
Future<AppException?> reconnectBursaHesap() async {
  final secure = sl<SecureStorage>();
  final session = sl<SessionController>();
  final previousSession = await secure.sessionId;
  final previousUser = session.user;
  final result = await sl<AuthRepository>().signInWithBursaHesap();
  switch (result) {
    case Failure(:final error):
      return error;
    case Success(:final data):
      // Profil okunamadıysa ad/soyad boş döner: eldeki kullanıcı korunur.
      final user = data.user.id.isEmpty ? previousUser : data.user.toSessionUser();
      if (user == null) return const UnauthorizedException();
      // Pencerede başka hesapla girildiyse önceki hesabın önbelleği gösterilmesin.
      if (previousUser != null && previousUser.id != user.id) await sl<CacheStore>().clearApiCache();
      await session.signIn(accessToken: data.accessToken, refreshToken: data.refreshToken, user: user);
      // Yenisi açıldı: eski oturum sunucuda açık kalmasın ("Açık oturumlar"da iki kez görünürdü).
      final current = await secure.sessionId;
      if (previousSession != null && previousSession != current) await sl<ProfileRepository>().closeSession(previousSession);
      return null;
  }
}
