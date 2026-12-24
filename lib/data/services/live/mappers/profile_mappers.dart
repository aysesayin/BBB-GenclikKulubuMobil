import '../../../models/profile/account_settings.dart';
import '../../../models/profile/active_session.dart';
import '../../../models/profile/child_approval.dart';
import '../../../models/profile/child_profile.dart';
import '../../../models/profile/discount.dart';
import '../../../models/profile/my_rating.dart';
import '../../../models/profile/profile_stats.dart';
import '../../../models/profile/user_document.dart';
import '../../../models/profile/user_profile.dart';

/// Canlı Kimlik / Odeme DTO'ları → mevcut profil modelleri.
/// Kaynak: `VatandasDto`, `CocukProfiliDto`, `TercihGorunumu`, `IndirimDurumOzeti`.
abstract final class ProfileMappers {
  /// `GET profil` (VatandasDto). BUAN alanları (level, buanBalance, streak) canlıda yok → model varsayılanı.
  /// `memberNo` canlıda yok (üye kartı modülü yok) → boş. Merkezi hesapta `tcNoMaskeli` null gelir.
  /// `kullaniciKodu` (ortak karar 0056): Bursa Hesabı kullanıcı kodu, saklanan biçim (ayraçsız, 8 karakter); claim
  /// gelmediyse null → ekranda yok.
  static UserProfile userProfile(Map<String, dynamic> j) => UserProfile(
    id: _s(j['id']),
    firstName: _s(j['ad']),
    lastName: _s(j['soyad']),
    tcknMasked: _s(j['tcNoMaskeli']),
    phoneMasked: _s(j['telefonMaskeli']),
    emailMasked: _s(j['epostaMaskeli']),
    avatarUrl: avatarUrl(j['avatarUrl']),
    userCode: _opt(j['kullaniciKodu']),
    birthDate: _day(j['dogumTarihi']),
    gender: gender(j['cinsiyet']),
  );

  /// Bursa Hesabı'nın `picture` claim'i (mutlak HTTPS, girişte güncellenir); boş ya da HTTPS değilse null → baş harfler
  /// (site `kimlik.ts` ile aynı kural).
  static String? avatarUrl(Object? v) {
    final s = v is String ? v.trim() : '';
    return s.startsWith('https://') ? s : null;
  }

  /// `Cinsiyet` (metin ya da sayı): alan yoksa null; tanınmayan değer "belirtilmemiş".
  static Gender? gender(Object? v) => switch (v) {
    null => null,
    'KADIN' || 2 => Gender.female,
    'ERKEK' || 1 => Gender.male,
    _ => Gender.unspecified,
  };

  /// `DateOnly` ("2006-04-12") → yerel gün; tarih saatli gelirse yalnız günü alınır. Okunamazsa null.
  static DateTime? _day(Object? v) {
    if (v is! String || v.length < 10) return null;
    final d = DateTime.tryParse(v.substring(0, 10));
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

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

  /// `POST auth/bursa-hesap/cocuklar` (MerkeziCocukEklemeDto): `profilId` liste merkezden okunamadıysa null.
  static ChildAddResult childAdd(Map<String, dynamic> j) {
    final raw = j['cocuklar'];
    final kids = raw is List ? raw.whereType<Map<dynamic, dynamic>>().map((e) => child(e.cast<String, dynamic>())).toList() : null;
    final id = j['profilId'] as String?;
    return ChildAddResult(added: id == null ? null : kids?.where((c) => c.id == id).firstOrNull, children: kids);
  }

  /// `CocukOnayIstegiDto {id, durum, veliMaskeliAd, telefonSonu, kodKanali, sonGecerlilik, kodGonderildi,
  /// yenidenGonderSaniye, profilId, cocuklar}`. `cocuklar` yalnız onaylanınca (liste eşitlenmiş) dolu.
  static ChildApprovalRequest approvalRequest(Map<String, dynamic> j) {
    final raw = j['cocuklar'];
    return ChildApprovalRequest(
      id: _s(j['id']),
      status: approvalStatus(j['durum']),
      parentMaskedName: _opt(j['veliMaskeliAd']),
      phoneEnding: _opt(j['telefonSonu']),
      codeChannel: _opt(j['kodKanali']),
      expiresAt: _date(j['sonGecerlilik']),
      codeSent: j['kodGonderildi'] == true,
      resendSeconds: _resendSeconds(j['yenidenGonderSaniye']),
      profileId: _opt(j['profilId']),
      children: raw is List ? raw.whereType<Map<dynamic, dynamic>>().map((e) => child(e.cast<String, dynamic>())).toList() : null,
    );
  }

  /// Bilinmeyen durum "bekliyor" sayılır (akış açık kalır, sonraki sorgu netleştirir).
  static ChildApprovalStatus approvalStatus(Object? durum) => switch (durum) {
    'onaylandi' => ChildApprovalStatus.approved,
    'reddedildi' => ChildApprovalStatus.rejected,
    'suresi_doldu' => ChildApprovalStatus.expired,
    'iptal' => ChildApprovalStatus.cancelled,
    _ => ChildApprovalStatus.pending,
  };

  /// `MerkeziOnayKoduGonderimi {kodKanali, yenidenGonderSaniye}`.
  static ChildApprovalResend approvalResend(Map<String, dynamic> j) =>
      ChildApprovalResend(codeChannel: _opt(j['kodKanali']), resendSeconds: _resendSeconds(j['yenidenGonderSaniye']));

  /// `MerkeziGelenOnayIstegi {id, isteyenMaskeliAd, cocukKullaniciId, cocukAd, cocukSoyad, olusmaZamani,
  /// sonGecerlilik}`. Çocuğun adı listedeki gibi kısaltılır ("Deniz S.").
  static IncomingChildApproval incomingApproval(Map<String, dynamic> j) {
    final ad = _s(j['cocukAd']).trim(), soyad = _s(j['cocukSoyad']).trim();
    final soyadKisa = soyad.isEmpty ? '' : ' ${String.fromCharCode(soyad.runes.first)}.';
    return IncomingChildApproval(
      id: _s(j['id']),
      requesterMaskedName: _opt(j['isteyenMaskeliAd']),
      childName: '$ad$soyadKisa'.trim(),
      expiresAt: _date(j['sonGecerlilik']),
    );
  }

  /// Sunucu 0 ya da boş dönerse site gibi 60 sn.
  static int _resendSeconds(Object? v) {
    final n = _i(v);
    return n > 0 ? n : ChildApprovalRequest.defaultResendSeconds;
  }

  static String? _opt(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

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
      programAnnouncements: j['duyuruAcik'] is bool ? j['duyuruAcik'] as bool : null,
    ),
  );

  /// `PUT bildirim-tercihlerim` gövdesi (`TercihGorunumu`; `duyuruAcik` dışındaki alanlar zorunlu, o yoksa değişmez).
  static Map<String, dynamic> prefsBody(NotificationChannels c) => {
    'smsAcik': c.sms,
    'epostaAcik': c.email,
    'whatsappAcik': c.whatsapp,
    'pushAcik': c.push,
    'ticariIzin': c.commercial,
    'hatirlatmaSaat': c.reminderHours.clamp(1, 168),
    'duyuruAcik': ?c.programAnnouncements,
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
    rejectReason: _s(j['redGerekcesi']).trim().isEmpty ? null : _s(j['redGerekcesi']).trim(),
  );

  /// Vatandaşa açık indirim tanımı ucu yok → tanımlar kendi haklarından türetilir (yeniden başvuru için).
  static List<DiscountType> discountTypesFrom(List<UserDiscount> mine) {
    final seen = <String>{};
    return [
      for (final d in mine)
        if (d.typeId.isNotEmpty && seen.add(d.typeId)) DiscountType(id: d.typeId, name: d.typeName),
    ];
  }

  /// `GET indirim/tanimlar` öğesi (`BasvurulabilirIndirim`).
  static DiscountType discountType(Map<String, dynamic> j) => DiscountType(
    id: _s(j['indirimId']),
    name: _s(j['ad']),
    description: _s(j['aciklama']),
    documentRequired: j['belgeGerekliMi'] != false,
  );

  static DiscountStatus discountStatus(String? durum) => switch (durum) {
    'ONAYLANDI' => DiscountStatus.approved,
    'RED' => DiscountStatus.rejected,
    'SURESI_DOLDU' => DiscountStatus.expired,
    _ => DiscountStatus.pending,
  };

  /// `OturumOzetiDto`.
  static ActiveSession session(Map<String, dynamic> j) => ActiveSession(
    id: _s(j['id']),
    deviceType: _s(j['cihazTipi']),
    deviceName: j['cihazAdi'] as String?,
    ipAddress: j['ipAdresi'] as String?,
    lastUsed: _date(j['sonKullanim']),
    isCurrent: _b(j['buCihazMi']),
  );

  /// `BenimDegerlendirmem`.
  static MyRating myRating(Map<String, dynamic> j) => MyRating(
    id: _s(j['id']),
    target: RatingTargetCode.parse(j['hedefTipi'] as String?),
    targetId: _s(j['hedefId']),
    targetName: j['hedefAdi'] as String?,
    lessonId: j['dersId'] as String?,
    score: _i(j['puan']),
    comment: _s(j['yorum']),
    anonymous: _b(j['anonimMi']),
    visibility: switch (j['durum']) {
      'GIZLI' => RatingVisibility.hidden,
      'BILDIRILEN' => RatingVisibility.reported,
      _ => RatingVisibility.published,
    },
    helpfulCount: _i(j['faydaliSayisi']),
    createdAt: _date(j['olusturmaAni']),
  );

  /// `GET degerlendirme/{tip}/{id}/hakkim`.
  static RatingEligibility ratingEligibility(Map<String, dynamic> j) {
    final m = j['mevcut'];
    return RatingEligibility(
      allowed: _b(j['hakVar']),
      message: j['mesaj'] as String?,
      existing: m is Map
          ? (id: _s(m['id']), score: _i(m['puan']), comment: _s(m['yorum']), anonymous: _b(m['anonimMi']))
          : null,
    );
  }

  static String _s(Object? v) => v == null ? '' : v.toString();
  static int _i(Object? v, {int fallback = 0}) => v is num ? v.toInt() : fallback;
  static bool _b(Object? v, {bool fallback = false}) => v is bool ? v : fallback;
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
}
