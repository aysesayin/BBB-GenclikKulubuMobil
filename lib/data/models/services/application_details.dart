/// Başvuru ayrıntısı: katılımlar, telafi ve iade talepleri, kalan hak, kabul edilen onay metinleri.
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
    required this.lessonId,
    this.lessonDate,
    this.status = RequestStatus.unknown,
    this.makeUpDate,
    this.createdAt,
    this.note,
  });

  final String id, registrationId, lessonId;
  final DateTime? lessonDate, makeUpDate, createdAt;
  final RequestStatus status;
  final String? note;

  /// Sonuçlanmamış talep iptal edilebilir.
  bool get cancellable => status == RequestStatus.requested || status == RequestStatus.pending;
}

class RefundRequest {
  const RefundRequest({
    required this.id,
    required this.registrationId,
    this.status = RequestStatus.unknown,
    this.requested = 0,
    this.approved,
    this.createdAt,
    this.note,
    this.couponCode,
    this.balanceInstitution,
  });

  final String id, registrationId;
  final RequestStatus status;
  final num requested;
  final num? approved;
  final DateTime? createdAt;
  final String? note, couponCode;

  /// Bakiyeye tamamlanan iadede kurum adı (`bakiyeKurumAdi`, karar 0007): "İaden {kurum} bakiyene eklendi".
  final String? balanceInstitution;

  bool get open => status == RequestStatus.requested || status == RequestStatus.pending || status == RequestStatus.sending;
}

/// `iade/hesapla`: sunucunun hesapladığı iade (tutar talepte istemciden gönderilmez).
class RefundQuote {
  const RefundQuote({
    required this.amount,
    this.paid = 0,
    this.used = 0,
    this.deduction = 0,
    this.attended,
    this.total,
    this.coupon = false,
  });

  final num amount, paid, used, deduction;
  final int? attended, total;

  /// İade kupon olarak yapılır (kurum iade yöntemi KUPON).
  final bool coupon;
}

class RefundResult {
  const RefundResult({this.amount, this.couponCode, this.paidBack = false});

  final num? amount;
  final String? couponCode;
  final bool paidBack;
}

class RemainingQuota {
  const RemainingQuota({required this.name, this.limit = '', this.used = 0, this.total = 0, this.remaining = 0});

  final String name, limit;
  final int used, total, remaining;
}

class AcceptedConsent {
  const AcceptedConsent({required this.title, this.body = '', this.acceptedAt});

  final String title, body;
  final DateTime? acceptedAt;
}
