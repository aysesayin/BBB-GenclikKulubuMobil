import 'api_endpoints.dart';

/// Canlı modda hangi alanların gerçek API'den geldiği. Listede olmayan alanların (hikâyeler, ilgi alanları, oyunlar,
/// BU'AN cüzdanı / market / lig / rozet gibi merkezî puan uçları) canlıda karşılığı yoktur; ekranları canlıda gizlidir.
enum LiveDomain {
  auth,
  services,
  profile,
  notifications,
  content,
  events,
  support,
  surveys,
  ratings,

  /// Dijital üye kartı (`kartim/kod`); web'de `OZELLIKLER.dijitalKart`.
  card,

  /// Fırsatlar (`firsatlar`, `firsatlarim`); favoriler cihazda.
  opportunities,

  /// BU'AN görevleri (`buan/gorevler`, `buan/gorevlerim`). Cüzdan, market, lig, rozet uçları henüz yok.
  buan,
}

abstract final class LiveFeatures {
  static const Set<LiveDomain> enabled = {
    LiveDomain.auth,
    LiveDomain.services,
    LiveDomain.profile,
    LiveDomain.notifications,
    LiveDomain.content,
    LiveDomain.events,
    LiveDomain.support,
    LiveDomain.card,
    LiveDomain.surveys,
    LiveDomain.opportunities,
    LiveDomain.buan,
    // ratings: canlı uç var, mobilde ekran yok → uyarlayıcı yazılmadı.
  };

  static bool on(LiveDomain d) => ApiConfig.isLive && enabled.contains(d);
}
