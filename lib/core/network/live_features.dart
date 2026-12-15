import 'api_endpoints.dart';

/// Canlı modda hangi alanların gerçek API'den geldiği. Hikâyeler içerikten (fırsat, etkinlik, haber, duyuru), ilgi
/// alanları profilden (`profil/ilgi-alanlari`) gelir; oyunlar cihazda oynanır. Okunamayan ya da kapalı bölüm canlıda
/// gizlenir ("Yakında" yok).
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

  /// BU'AN: görevler, seviye, seri, lig, rozet, hediye pazarı. Puan cüzdanı Bursa Hesabı'nda (bu API'de ucu yok).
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
    // Herkese açık değerlendirme listesi + faydalı/bildir (program ve tesis detayında "Değerlendirmeler").
    LiveDomain.ratings,
  };

  static bool on(LiveDomain d) => ApiConfig.isLive && enabled.contains(d);
}
