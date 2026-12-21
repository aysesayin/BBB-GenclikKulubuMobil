import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/locator.dart';
import '../../core/router/routes.dart';
import '../../core/session/child_access_controller.dart';
import '../../core/session/session_controller.dart';
import '../../data/models/profile/child_access.dart';

/// Kişinin istediği çıkışın yolu.
enum SignOutPath {
  /// Düz çıkış (`signOutEverywhere`): yetişkin, `KENDI_GIRISI` çocuk ve çıkış onayı istemeyen oturum.
  plain,

  /// Veli bağlamış çocuk oturumu (`cikisOnayiGerekli`): PIN/veli onayı ekranı; düz çıkış çağrılmaz.
  childApproval,
}

/// Kişinin istediği bütün çıkış girişleri (Profil › Çıkış, Kolay Mod, silme talebi sonrası, "yeniden giriş") buradan
/// geçer (sözleşme `mobil-cocuk-profili.md` §4–5):
///
/// - Erişim `cikisOnayiGerekli` diyorsa ekran ([Routes.childSignOut]) açılır; token'lar sunucu onayı olmadan
///   silinmez.
/// - Değilse düz çıkış; sunucu yine de 403 `cocuk.cikis_onayi_gerekli` derse (erişim eskiydi) oturum açık kalır, erişim
///   yenilenir ve aynı ekran açılır.
/// - Sunucunun zaten kapattığı oturumlar (yenileme reddi) bu yoldan geçmez: `SessionController.signOut` doğrudan.
abstract final class ChildSignOutFlow {
  static SignOutPath pathFor(ChildAccess access) =>
      access.isChild && access.logoutApprovalRequired ? SignOutPath.childApproval : SignOutPath.plain;

  /// Ekranı açmadan karar ve düz çıkış (test edilebilir çekirdek). [SignOutOutcome.approvalRequired] → çağıran
  /// çıkış ekranını açar; [SignOutOutcome.signedOut] → yerel oturum silindi.
  static Future<SignOutOutcome> run({required SessionController session, required ChildAccess access}) async {
    if (pathFor(access) == SignOutPath.childApproval) return SignOutOutcome.approvalRequired;
    return session.signOutEverywhere();
  }

  /// Uygulamanın erişim denetçisi (DI'sız testte yok → yetişkin).
  static ChildAccess get currentAccess =>
      sl.isRegistered<ChildAccessController>() ? sl<ChildAccessController>().access : ChildAccess.adult;

  /// Onay ekranı mı açılacak (onay sorusu gösterilmeden doğrudan ekrana gidilir; ekranın kendisi onaydır).
  static bool needsApproval([ChildAccess? access]) => pathFor(access ?? currentAccess) == SignOutPath.childApproval;

  /// Kişinin istediği çıkış: karar + düz çıkış ya da çıkış ekranı. Düz çıkış başarılıysa [afterSignOut]'a gidilir;
  /// null → yönlendirici korumalı sayfadan karşılamaya kendisi atar (dönüş adresiyle, ör. "yeniden giriş").
  static Future<void> signOut(
    BuildContext context, {
    SessionController? session,
    ChildAccess? access,
    String? afterSignOut = Routes.welcome,
  }) async {
    final router = GoRouter.of(context);
    final s = session ?? sl<SessionController>();
    final outcome = await run(session: s, access: access ?? currentAccess);
    switch (outcome) {
      case SignOutOutcome.signedOut:
        if (afterSignOut != null) router.go(afterSignOut);
      case SignOutOutcome.approvalRequired:
        await router.push<void>(Routes.childSignOut);
    }
  }
}
