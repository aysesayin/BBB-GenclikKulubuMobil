import 'api_endpoints.dart';

/// Canlı modda hangi alanların gerçek API'den geldiği. Listede olmayan alanlar
/// (BUAN, Fırsatlar, harita, hikâyeler, kart QR, davet, fotoğraf raporu, oyunlar)
/// canlı modda da mock interceptor'dan yanıtlanır ve ekranda "demo" etiketi taşır.
enum LiveDomain { auth, services, profile, notifications, content, events, support, surveys, ratings }

abstract final class LiveFeatures {
  static const Set<LiveDomain> enabled = {
    LiveDomain.auth,
    LiveDomain.services,
    LiveDomain.profile,
    LiveDomain.notifications,
    LiveDomain.content,
    LiveDomain.events,
    LiveDomain.support,
    // surveys / ratings: canlı uçlar var, mobilde ekran yok → uyarlayıcı yazılmadı.
  };

  static bool on(LiveDomain d) => ApiConfig.isLive && enabled.contains(d);

  /// Canlı modda mock'tan sürmeye devam eden alanlar için ekran rozeti.
  static bool get showDemoBadge => ApiConfig.isLive;
}
