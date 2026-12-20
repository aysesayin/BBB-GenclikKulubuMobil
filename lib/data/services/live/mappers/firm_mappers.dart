import '../../../models/firm/firm.dart';
import 'content_mappers.dart';
import 'opportunity_mappers.dart';

/// Canlı firma paneli (`firma/*`) → modeller.
abstract final class FirmMappers {
  static String _str(Object? v) => ContentMappers.str(v).trim();
  static String? _opt(Object? v) {
    final s = _str(v);
    return s.isEmpty ? null : s;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
  static DateTime? _time(Object? v) => _opt(v) == null ? null : DateTime.tryParse(_str(v))?.toLocal();
  static DateTime _timeOr0(Object? v) => _time(v) ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// `FirmaOzeti {isOrtagiId, ad, logoMetni, logoUrl}` (panel başlığı da aynı alanlar). `logoUrl` sunucuya göreli
  /// gelir (`/api/v1/medya/{id}/icerik?boy=800`): fırsat görselleriyle aynı çözümleyiciyle tam adrese çevrilir.
  static FirmSummary summary(Map<String, dynamic> j) => FirmSummary(
    id: _str(j['isOrtagiId']),
    name: _str(j['ad']),
    logoText: _str(j['logoMetni']),
    logoUrl: OpportunityMappers.mediaUrl(j['logoUrl']),
  );

  static FirmOffer offer(Map<String, dynamic> j) => FirmOffer(
    id: _str(j['id']),
    title: _str(j['baslik']),
    discountLabel: _str(j['indirimEtiketi']),
    buanReward: _int(j['buanKazanim']),
    stockLeft: _int(j['kalanStok']),
    endsAt: _time(j['bitisAni']),
  );

  /// `FirmaPaneli {…FirmaOzeti, firsatlar, eskiKodAlani}`.
  static FirmPanel panel(Map<String, dynamic> j) => FirmPanel(
    firm: summary(j),
    offers: [
      for (final o in (j['firsatlar'] as List?) ?? const []) offer((o as Map).cast<String, dynamic>()),
    ],
    legacyCodes: j['eskiKodAlani'] == true,
  );

  /// `FirmaQrYaniti {icerik, kisaKod, sonAn, yenilemeSaniye, sunucuAni}`. İstemci iki saatin yalnız farkını kullanır.
  static FirmQr qr(Map<String, dynamic> j) => FirmQr(
    content: _str(j['icerik']),
    shortCode: _str(j['kisaKod']),
    expiresAt: _timeOr0(j['sonAn']),
    refreshSeconds: _int(j['yenilemeSaniye']) ?? 30,
    serverNow: _timeOr0(j['sunucuAni']),
  );

  /// `FirmaKullanimi {talepId, firsatId, firsatBasligi, kullanimAni, kisiAdi, buanKazanim, eskiKod}`.
  static FirmUsage usage(Map<String, dynamic> j) => FirmUsage(
    requestId: _str(j['talepId']),
    offerId: _str(j['firsatId']),
    offerTitle: _str(j['firsatBasligi']),
    usedAt: _timeOr0(j['kullanimAni']),
    personName: _opt(j['kisiAdi']),
    buanReward: _int(j['buanKazanim']),
    legacyCode: j['eskiKod'] == true,
  );

  /// `FirsatKodDogrulamaSonucu`.
  static FirmCodeCheck codeCheck(Map<String, dynamic> j) => FirmCodeCheck(
    valid: j['gecerliMi'] == true,
    status: _str(j['durum']),
    message: _str(j['mesaj']),
    requestId: _str(j['talepId']),
    offerTitle: _str(j['firsatBasligi']),
    partnerName: _str(j['isOrtagiAdi']),
    discountLabel: _str(j['indirimEtiketi']),
    usedAt: _time(j['kullanimAni']),
    personName: _opt(j['kisiAdi']),
  );

  /// `FirmaDavetBilgisi {firmaAdi, yetkiliAdi, sonAn}`.
  static FirmInvite invite(Map<String, dynamic> j) =>
      FirmInvite(firmName: _str(j['firmaAdi']), personName: _str(j['yetkiliAdi']), expiresAt: _time(j['sonAn']));

  /// `FirmaDavetKabulu {isOrtagiId, firmaAdi}`.
  static FirmSummary accepted(Map<String, dynamic> j) => FirmSummary(id: _str(j['isOrtagiId']), name: _str(j['firmaAdi']));
}
