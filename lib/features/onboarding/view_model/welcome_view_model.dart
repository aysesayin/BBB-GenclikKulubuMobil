import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/live_features.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../data/repositories/app_repository.dart';

/// A3 · Karşılama / karar: kayıt, giriş ya da misafir olarak gezme.
/// `?from=` (misafir duvarından gelindiyse) girişten sonra dönülecek yol.
class WelcomeViewModel extends BaseViewModel {
  WelcomeViewModel(this._session, this._app, {this.from});

  final SessionController _session;
  final AppRepository _app;
  final String? from;

  /// "100 BUAN seni bekliyor" rozetindeki onboarding bonusu; canlıda 0.
  int get bonus => _app.current.onboardingBonus;

  /// Rozet çizilir mi: bonus varsa tutarıyla; yoksa canlıda BU'AN görevleri açıkken tutarsız ("BU'AN seni bekliyor",
  /// puan görevlerle Bursa Hesabı cüzdanına yazılır). Mock'ta bonus 0 ise eskisi gibi rozet yok.
  bool get showsPill => bonus > 0 || LiveFeatures.on(LiveDomain.buan);

  /// Üstte kayan etiketler (`a|b|c`). Bonus yoksa (canlı) indirim / BUAN vaadi taşıyanlar ("%40 İndirim",
  /// "+2.000 BUAN") çıkarılır: canlı sistemde karşılığı yok.
  static List<String> tagsFor(String raw, {bool? live}) {
    final tags = raw.split('|');
    if (!(live ?? ApiConfig.isLive)) return tags;
    return tags.where((t) => !t.contains('%') && !t.toUpperCase().contains('BUAN')).toList();
  }

  /// Giriş ekranına `from` taşınır.
  String get loginRoute =>
      from == null || from!.isEmpty ? Routes.login : Uri(path: Routes.login, queryParameters: {'from': from}).toString();

  /// Misafir: onboarding bir daha gösterilmez, doğrudan Keşfet.
  Future<String> continueAsGuest() async {
    _session.continueAsGuest();
    await _session.markOnboardingSeen();
    return Routes.home;
  }
}
