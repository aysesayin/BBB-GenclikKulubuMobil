import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/session/session_controller.dart';
import '../../../data/models/profile/profile_stats.dart';
import '../../../data/models/profile/user_profile.dart';
import '../../../data/repositories/profile_repository.dart';

/// Profil ekranı verisi: kullanıcı + sayaçlar.
class ProfileOverview {
  const ProfileOverview({required this.user, required this.stats});

  final UserProfile user;
  final ProfileStats stats;
}

/// I1 · Profil. `GET /users/me` zorunlu; `GET /users/me/stats` hata verirse sayaçlar boş gösterilir.
class ProfileViewModel extends LoadableViewModel<ProfileOverview> {
  ProfileViewModel(this._repo);

  final ProfileRepository _repo;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<ProfileOverview>> fetch() async {
    final meFuture = _repo.me();
    final statsFuture = _repo.stats();
    final me = await meFuture;
    final stats = await statsFuture;
    return switch (me) {
      Failure(:final error) => Failure(error),
      Success(data: final user, fromCache: final meCached) => Success(
        ProfileOverview(user: user, stats: stats.dataOrNull ?? const ProfileStats()),
        fromCache: meCached || (stats is Success<ProfileStats> && stats.fromCache),
      ),
    };
  }

  /// Profil görseli değişti: dönen adres ([url], yalnız https; null → baş harfler) ekranda hemen kullanılır. Yeniden
  /// okumaya gerek yok (sözleşme §3: değiştiren uç görselin yeni hâlini verir, `GET profil` de aynı anda güncellenir).
  void applyPicture(String? url) {
    final current = state.dataOrPrevious;
    if (current == null) return;
    final safe = url != null && url.startsWith('https://') ? url : null;
    state = ViewSuccess(ProfileOverview(user: current.user.copyWith(avatarUrl: safe), stats: current.stats));
  }

  /// Sunucu ve Bursa Hesabı oturumunu kapatmayı dener (hata yok sayılır), sonra yerel oturumu temizler.
  /// Düz çıkış; [SignOutOutcome.approvalRequired] → sunucu çocuk oturumunun onaylı çıkışını istedi (oturum açık).
  Future<SignOutOutcome> signOut(SessionController session) => session.signOutEverywhere();
}
