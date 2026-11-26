import '../../../models/profile/account_settings.dart';
import '../../../models/profile/child_profile.dart';
import '../../../models/profile/discount.dart';
import '../../../models/profile/profile_stats.dart';
import '../../../models/profile/user_profile.dart';

/// Canlı Kimlik / Odeme DTO'ları → mevcut profil modelleri.
/// Kaynak: `VatandasDto`, `CocukProfiliDto`, `TercihGorunumu`, `IndirimDurumOzeti`.
abstract final class ProfileMappers {
  /// `GET profil` (VatandasDto). BUAN alanları (level, buanBalance, streak) canlıda yok → model varsayılanı.
  /// `memberNo` canlıda yok (üye kartı modülü yok) → boş. Merkezi hesapta `tcNoMaskeli` null gelir.
  static UserProfile userProfile(Map<String, dynamic> j) => UserProfile(
    id: _s(j['id']),
    firstName: _s(j['ad']),
    lastName: _s(j['soyad']),
    tcknMasked: _s(j['tcNoMaskeli']),
    phoneMasked: _s(j['telefonMaskeli']),
    emailMasked: _s(j['epostaMaskeli']),
    avatarUrl: j['avatarUrl'] as String?,
  );

  /// Profil sayaçları: canlıda ayrı istatistik ucu yok; `VatandasDto.kayitSayisi` tek sayaçtır.
  // TODO(varsayım): `eventsAttended` ← `kayitSayisi` (program kayıtları); BUAN/rozet/sıralama 0 kalır (karo gizlenir).
  static ProfileStats statsFromProfile(Map<String, dynamic> j) => ProfileStats(eventsAttended: _i(j['kayitSayisi']));

  /// `GET profil/cocuklar` öğesi (CocukProfiliDto). KVKK: soyad baş harfe indirilir ("Deniz S.").
  static ChildProfile child(Map<String, dynamic> j) {
    final ad = _s(j['ad']).trim(), soyad = _s(j['soyad']).trim();
    final soyadKisa = soyad.isEmpty ? '' : ' ${String.fromCharCode(soyad.runes.first)}.';
    return ChildProfile(
      id: _s(j['id']),
      displayName: '$ad$soyadKisa'.trim(),
      initial: ad.isEmpty ? '' : String.fromCharCode(ad.runes.first),
      age: _i(j['yas']),
      // Merkezden (hesap.bursa.bel.tr) gelen çocuk kimlik doğrulamasından geçmiştir.
      mernisVerified: true,
    );
  }

  /// `GET bildirim-tercihlerim` (TercihGorunumu: kanal bazlı) → kategori bazlı [NotificationPrefs].
  // TODO(varsayım): canlı tercih kanal (sms/eposta/push) ve ticari izin düzeyinde; kategori eşlemesi:
  // events/opportunities ← pushAcik, announcements ← ticariIzin, streak/achievements (BUAN) ← pushAcik.
  static NotificationPrefs prefs(Map<String, dynamic> j, {String language = 'tr'}) {
    final push = _b(j['pushAcik'], fallback: true);
    return NotificationPrefs(
      opportunities: push,
      events: push,
      streakReminder: push,
      announcements: _b(j['ticariIzin']),
      achievements: push,
      language: language,
    );
  }

  /// `PUT bildirim-tercihlerim` gövdesi: canlıdaki diğer kanallar [current] üzerinden korunur.
  static Map<String, dynamic> prefsBody(NotificationPrefs p, Map<String, dynamic> current) => {
    'smsAcik': _b(current['smsAcik'], fallback: true),
    'epostaAcik': _b(current['epostaAcik'], fallback: true),
    'whatsappAcik': _b(current['whatsappAcik']),
    'pushAcik': p.events || p.opportunities,
    'ticariIzin': p.announcements,
    'hatirlatmaSaat': _i(current['hatirlatmaSaat'], fallback: 20),
  };

  /// `GET indirimlerim` öğesi (IndirimDurumOzeti).
  static UserDiscount discount(Map<String, dynamic> j) => UserDiscount(
    id: _s(j['hakId']),
    typeId: _s(j['indirimId']),
    typeName: _s(j['ad']),
    status: discountStatus(j['durum'] as String?),
    validUntil: _date(j['bitis']),
    // TODO(varsayım): başvuru tarihi DTO'da yok; `baslangic` en yakın alan.
    submittedAt: _date(j['baslangic']),
  );

  /// Vatandaşa açık indirim tanımı ucu yok → tanımlar kendi haklarından türetilir (yeniden başvuru için).
  static List<DiscountType> discountTypesFrom(List<UserDiscount> mine) {
    final seen = <String>{};
    return [
      for (final d in mine)
        if (d.typeId.isNotEmpty && seen.add(d.typeId)) DiscountType(id: d.typeId, name: d.typeName),
    ];
  }

  static DiscountStatus discountStatus(String? durum) => switch (durum) {
    'ONAYLANDI' => DiscountStatus.approved,
    'RED' => DiscountStatus.rejected,
    'SURESI_DOLDU' => DiscountStatus.expired,
    _ => DiscountStatus.pending,
  };

  static String _s(Object? v) => v == null ? '' : v.toString();
  static int _i(Object? v, {int fallback = 0}) => v is num ? v.toInt() : fallback;
  static bool _b(Object? v, {bool fallback = false}) => v is bool ? v : fallback;
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
}
