/// Profil ek uçlarının modelleri: karne (`GET karnem`), bağlı giriş yöntemleri (`profil/giris-baglantilari`) ve
/// Bursa Hesabı nitelik başvuruları (`auth/bursa-hesap/nitelik-basvurulari`). Yalnız canlı API'de var; düz sınıflar.
library;

/// Sunucu tarihi: saat dilimi işaretsizse UTC kabul edilir (`Kind=Unspecified`).
DateTime? parseServerTime(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(v);
  return DateTime.tryParse(hasZone ? v : '${v}Z');
}

double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Puanın kayıt hakkına etkisi (`KayitYetkisi`).
enum ReportCardPermission { normal, delayedNotice, quotaOnly, unknown }

/// Öncelik puanı karnesi (v8 §12.1): puan 0–100, kayıt duyurusunun gecikmesi, hareketler ve yürürlükteki kurallar.
class ReportCard {
  const ReportCard({required this.score, required this.delayMinutes, required this.permission, required this.history, this.rules});

  factory ReportCard.fromJson(Map<String, dynamic> j) => ReportCard(
    score: _num(j['oncelikPuani']),
    delayMinutes: (j['gecikmeDakikasi'] as num?)?.toInt() ?? 0,
    permission: switch (j['yetki']) {
      'NORMAL' || 1 => ReportCardPermission.normal,
      'GECIKMELI_BILDIRIM' || 2 => ReportCardPermission.delayedNotice,
      'KONTENJAN_VARSA' || 3 => ReportCardPermission.quotaOnly,
      _ => ReportCardPermission.unknown,
    },
    history: [
      for (final h in (j['gecmis'] as List?) ?? const [])
        if (h is Map<String, dynamic>) ReportCardEntry.fromJson(h),
    ],
    rules: j['kurallar'] is Map<String, dynamic> ? ReportCardRules.fromJson(j['kurallar'] as Map<String, dynamic>) : null,
  );

  final double score;
  final int delayMinutes;
  final ReportCardPermission permission;
  final List<ReportCardEntry> history;
  final ReportCardRules? rules;
}

/// Karnedeki tek hareket (`PuanHareketiOzeti`). [event]: `KATILIM_VAR`, `KATILIM_YOK`, `KAYIT_BIRAKTI`,
/// `KAYIT_TAMAMLADI`, `DONEM_TAMAMLADI`, `MANUEL_DUZELTME` (bilinmeyen kod olduğu gibi kalır).
class ReportCardEntry {
  const ReportCardEntry({required this.id, required this.event, required this.change, required this.after, this.note, this.at});

  factory ReportCardEntry.fromJson(Map<String, dynamic> j) => ReportCardEntry(
    id: (j['hareketId'] ?? '').toString(),
    event: (j['olayTipi'] ?? '').toString(),
    change: _num(j['puanDegisimi']),
    after: _num(j['islemSonrasiPuan']),
    note: (j['aciklama'] as String?)?.trim().isEmpty ?? true ? null : (j['aciklama'] as String).trim(),
    at: parseServerTime(j['olusturmaAni']),
  );

  final String id, event;
  final double change, after;
  final String? note;
  final DateTime? at;
}

/// Puanı oluşturan kurallar (`KarneKurallari`; panelden değişir, sabit yazılmaz).
class ReportCardRules {
  const ReportCardRules({
    required this.attended,
    required this.absent,
    required this.termCompleted,
    required this.perfectAttendanceBonus,
    required this.dropped,
    required this.noShow,
    required this.max,
    required this.delayFactor,
    required this.delayedNoticeThreshold,
    required this.restrictedThreshold,
  });

  factory ReportCardRules.fromJson(Map<String, dynamic> j) => ReportCardRules(
    attended: _num(j['katilimVar']),
    absent: _num(j['katilimYok']),
    termCompleted: _num(j['donemTamamladi']),
    perfectAttendanceBonus: _num(j['sifirDevamsizlikBonusu']),
    dropped: _num(j['kayitBirakti']),
    noShow: _num(j['hicGelmedi']),
    max: _num(j['ustSinir']),
    delayFactor: (j['gecikmeCarpani'] as num?)?.toInt() ?? 0,
    delayedNoticeThreshold: _num(j['gecikmeliBildirimEsigi']),
    restrictedThreshold: _num(j['kisitliKayitEsigi']),
  );

  final double attended, absent, termCompleted, perfectAttendanceBonus, dropped, noShow, max;
  final int delayFactor;
  final double delayedNoticeThreshold, restrictedThreshold;
}

/// Bağlı dış giriş yöntemi (`GirisBaglantisiDto`). [displayName] sunucuda maskelenir.
class LoginLink {
  const LoginLink({required this.id, required this.method, this.displayName, this.linkedAt, this.lastUsed});

  factory LoginLink.fromJson(Map<String, dynamic> j) => LoginLink(
    id: (j['id'] ?? '').toString(),
    method: (j['yontemTipi'] ?? '').toString(),
    displayName: j['gorunenAd'] as String?,
    linkedAt: parseServerTime(j['baglanmaTarihi']),
    lastUsed: parseServerTime(j['sonKullanim']),
  );

  final String id, method;
  final String? displayName;
  final DateTime? linkedAt, lastUsed;
}

/// Nitelik/başvuru durumu (merkez): `beklemede`, `onayli`, `reddedildi`, `suresi_doldu`.
enum QualificationStatus { pending, approved, rejected, expired, unknown }

/// Bursa Hesabı'ndaki bir nitelik ya da başvuru (`MerkeziNitelikKaydiDto`; belge kimliği ve ayrıntı dönmez).
class Qualification {
  const Qualification({
    required this.id,
    required this.type,
    required this.status,
    required this.source,
    this.institution,
    this.rejectReason,
    this.validUntil,
    this.createdAt,
    this.decidedAt,
    this.documentCount = 0,
  });

  factory Qualification.fromJson(Map<String, dynamic> j) => Qualification(
    id: (j['id'] ?? '').toString(),
    type: (j['tur'] ?? '').toString(),
    status: switch (j['durum']) {
      'beklemede' => QualificationStatus.pending,
      'onayli' => QualificationStatus.approved,
      'reddedildi' => QualificationStatus.rejected,
      'suresi_doldu' => QualificationStatus.expired,
      _ => QualificationStatus.unknown,
    },
    source: (j['kaynak'] ?? '').toString(),
    institution: j['kurumAdi'] as String?,
    rejectReason: j['retGerekcesi'] as String?,
    validUntil: parseServerTime(j['gecerlilikBitis']),
    createdAt: parseServerTime(j['olusmaZamani']),
    decidedAt: parseServerTime(j['kararZamani']),
    documentCount: (j['belgeSayisi'] as num?)?.toInt() ?? 0,
  );

  final String id, type, source;
  final QualificationStatus status;
  final String? institution, rejectReason;
  final DateTime? validUntil, createdAt, decidedAt;
  final int documentCount;

  /// Yalnız incelemedeki başvuru geri çekilebilir (merkez: `geri_cekilemez`).
  bool get withdrawable => status == QualificationStatus.pending;
}

/// Nitelikler + şu an başvurulabilen türler (`engelli`, `sehit_yakini`, `gazi`, `gazi_yakini`).
class QualificationList {
  const QualificationList({required this.items, required this.applicableTypes});

  factory QualificationList.fromJson(Map<String, dynamic> j) => QualificationList(
    items: [
      for (final q in (j['nitelikler'] as List?) ?? const [])
        if (q is Map<String, dynamic>) Qualification.fromJson(q),
    ],
    applicableTypes: [...((j['basvurulabilirTurler'] as List?) ?? const []).whereType<String>()],
  );

  final List<Qualification> items;
  final List<String> applicableTypes;
}

/// Başvuru belgesi: yerel dosya yolu ve kanonik MIME (`application/pdf`, `image/jpeg`, `image/png`).
class QualificationDocument {
  const QualificationDocument({required this.path, required this.mime, required this.sizeBytes, this.name = ''});

  final String path, mime, name;
  final int sizeBytes;

  /// Merkez kuralı: belge başına en çok 10 MB, en çok 3 belge.
  static const maxBytes = 10 * 1024 * 1024;
  static const maxCount = 3;
}

/// Türün ayrıntısı (merkez `NitelikKurallari`): engelli → `engelOrani` 1–100, şehit/gazi yakını → `yakinlik`.
abstract final class QualificationRules {
  static const types = ['engelli', 'sehit_yakini', 'gazi', 'gazi_yakini'];
  static const martyrRelations = ['es', 'anne', 'baba', 'cocuk', 'kardes'];
  static const veteranRelations = ['es', 'anne', 'baba', 'cocuk'];

  static List<String> relationsOf(String type) => switch (type) {
    'sehit_yakini' => martyrRelations,
    'gazi_yakini' => veteranRelations,
    _ => const [],
  };

  static Map<String, String> detail({required String type, int? disabilityRate, String? relationship}) {
    if (type == 'engelli') return {'engelOrani': '${disabilityRate ?? 0}'};
    if (relationsOf(type).isNotEmpty) return {'yakinlik': relationship ?? ''};
    return const {};
  }
}
