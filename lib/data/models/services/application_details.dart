/// Başvuru ayrıntısı: katılımlar, telafi ve iade talepleri, istenen belgeler, kalan hak, kabul edilen onay metinleri.
library;

enum AttendanceStatus { attended, absent, excused, late, unknown }

class AttendanceRecord {
  const AttendanceRecord({
    required this.lessonId,
    required this.date,
    this.time = '',
    this.status = AttendanceStatus.unknown,
    this.makeUpAllowed = false,
  });

  final String lessonId;
  final DateTime? date;

  /// `HH:mm`.
  final String time;
  final AttendanceStatus status;

  /// Sunucu bu ders için telafi talebine izin veriyor.
  final bool makeUpAllowed;
}

enum MakeUpReason { excuse, report }

enum RequestStatus { requested, pending, approved, rejected, planned, completed, failed, sending, cancelled, unknown }

class MakeUpRequest {
  const MakeUpRequest({
    required this.id,
    required this.registrationId,
    this.lessonDate,
    this.status = RequestStatus.unknown,
    this.makeUpDate,
    this.note,
  });

  final String id, registrationId;
  final DateTime? lessonDate, makeUpDate;
  final RequestStatus status;
  final String? note;

  /// Sonuçlanmamış talep iptal edilebilir.
  bool get cancellable => status == RequestStatus.requested || status == RequestStatus.pending;
}

class RefundRequest {
  const RefundRequest({
    required this.registrationId,
    this.status = RequestStatus.unknown,
    this.requested = 0,
    this.approved,
    this.createdAt,
    this.couponCode,
    this.balanceInstitution,
  });

  final String registrationId;
  final RequestStatus status;
  final num requested;
  final num? approved;
  final DateTime? createdAt;
  final String? couponCode;

  /// Bakiyeye tamamlanan iadede kurum adı (`bakiyeKurumAdi`, karar 0007): "İaden {kurum} bakiyene eklendi".
  final String? balanceInstitution;

  /// Vatandaşa gösterilecek tutar (sitenin `iadeTutari`'yla aynı): karar verilmeden (`TALEP`, `ONAY_BEKLIYOR`) ve
  /// rette null; istenen tutar öneridir, yönetici düşürebilir (proje kararı 0014).
  num? get shownAmount => switch (status) {
    RequestStatus.requested || RequestStatus.pending || RequestStatus.rejected => null,
    _ => approved ?? requested,
  };

  /// Sunucu onaylanmış (ödemesi bekleyen; gider pusulasında kalıcı) ve ödemesi başarısız talebi de açık sayar
  /// (`iade.talep_mevcut`): bunlardan biri varken yeni iade istenemez. Gönderilmekte olan da beklenir.
  bool get open => switch (status) {
    RequestStatus.requested || RequestStatus.pending || RequestStatus.approved || RequestStatus.failed || RequestStatus.sending => true,
    _ => false,
  };
}

/// Başvurunun istenen belgesi için personel kararı (`KayitBelgeKarari`).
enum DocumentDecision { pending, approved, rejected, unknown }

/// Başvurularım › belgeler (`GET kayitlarim/{id}/belgeler`, `KayitBelgemDto`, proje kararı 0013).
class RegistrationDocument {
  const RegistrationDocument({
    required this.id,
    required this.name,
    this.required = true,
    this.decision = DocumentDecision.unknown,
    this.note,
    this.fromEarlier = false,
    this.fileName,
  });

  final String id, name;
  final bool required;
  final DocumentDecision decision;

  /// Personelin vatandaşa yazdığı gerekçe (geri çevirmede zorunlu).
  final String? note;

  /// Daha önceki başvuruda uygun bulunan belgeden geldi (yeniden yüklenmedi).
  final bool fromEarlier;
  final String? fileName;

  /// Yalnız geri çevrilen (`UYGUN_DEGIL`) belge yeniden yüklenir.
  bool get canReupload => decision == DocumentDecision.rejected;
}

/// Başvuru ekranında programın istediği belge (`GET rezervasyon/istenen-belgeler`, `IstenenBelgeDto`).
class RequiredDocument {
  const RequiredDocument({
    required this.id,
    required this.name,
    this.description,
    this.required = true,
    this.alreadyApproved = false,
  });

  /// Program belge şartının kimliği (`sartId`); sepete eklemede `istenenBelgeler {sartId: belgeId}`.
  final String id, name;
  final String? description;
  final bool required;

  /// Aynı tanımdan süresi geçmemiş uygun kararı var: yeniden yüklenmez, yükleme alanı gizlenir.
  final bool alreadyApproved;

  /// Kullanıcının yüklemesi gerekiyor mu?
  bool get needsUpload => !alreadyApproved;
}

class RemainingQuota {
  const RemainingQuota({required this.name, this.limit = '', this.total = 0, this.remaining = 0});

  final String name, limit;
  final int total, remaining;
}

class AcceptedConsent {
  const AcceptedConsent({required this.title, this.body = '', this.acceptedAt});

  final String title, body;
  final DateTime? acceptedAt;
}
