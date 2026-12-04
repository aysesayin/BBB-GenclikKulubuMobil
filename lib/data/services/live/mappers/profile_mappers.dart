import '../../../models/profile/account_settings.dart';
import '../../../models/profile/child_profile.dart';
import '../../../models/profile/discount.dart';
import '../../../models/profile/profile_stats.dart';
import '../../../models/profile/user_document.dart';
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

  /// `GET bildirim-tercihlerim` (`TercihGorunumu`, kanal bazlı) → [NotificationPrefs.channels]. Varsayılanlar
  /// sunucudaki `BildirimTercihi.Varsayilan` ile aynı.
  static NotificationPrefs prefs(Map<String, dynamic> j, {String language = 'tr'}) => NotificationPrefs(
    language: language,
    channels: NotificationChannels(
      push: _b(j['pushAcik'], fallback: true),
      sms: _b(j['smsAcik'], fallback: true),
      email: _b(j['epostaAcik'], fallback: true),
      whatsapp: _b(j['whatsappAcik']),
      commercial: _b(j['ticariIzin']),
      reminderHours: _i(j['hatirlatmaSaat'], fallback: 24),
    ),
  );

  /// `PUT bildirim-tercihlerim` gövdesi (`TercihGorunumu`; tüm alanlar zorunlu).
  static Map<String, dynamic> prefsBody(NotificationChannels c) => {
    'smsAcik': c.sms,
    'epostaAcik': c.email,
    'whatsappAcik': c.whatsapp,
    'pushAcik': c.push,
    'ticariIzin': c.commercial,
    'hatirlatmaSaat': c.reminderHours.clamp(1, 168),
  };

  /// `BelgeOzeti {belgeId, orijinalDosyaAdi, durum, taramaSonucu, gecerlilikBitis, olusturmaAni, belgeTipi}`.
  static UserDocument document(Map<String, dynamic> j) => UserDocument(
    id: _s(j['belgeId']),
    fileName: _s(j['orijinalDosyaAdi']),
    state: switch (_s(j['durum'])) {
      'YUKLENIYOR' => DocumentState.uploading,
      'TARAMA_BEKLIYOR' => DocumentState.scanning,
      'AKTIF' => DocumentState.active,
      'REDDEDILDI' => DocumentState.rejected,
      'SURESI_DOLDU' => DocumentState.expired,
      'SILINDI' => DocumentState.deleted,
      _ => DocumentState.unknown,
    },
    createdAt: _date(j['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    type: _s(j['belgeTipi']).isEmpty ? null : _s(j['belgeTipi']),
    validUntil: _date(j['gecerlilikBitis']),
  );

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
