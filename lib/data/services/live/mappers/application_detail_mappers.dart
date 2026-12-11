import '../../../models/services/application_details.dart';
import 'services_mappers.dart';

/// `kayitlarim/{id}/katilimlarim|onaylar`, `kayitlarim/kalan-hak`, `telafi/*`, `iade/*` → başvuru ayrıntısı modelleri.
abstract final class ApplicationDetailMappers {
  static AttendanceRecord attendance(Map<String, dynamic> j) {
    final time = LiveJson.str(j, 'baslangicSaati');
    return AttendanceRecord(
      lessonId: LiveJson.str(j, 'dersId'),
      date: LiveJson.date(j['dersTarihi']),
      time: time.length >= 5 ? time.substring(0, 5) : time,
      status: switch (LiveJson.str(j, 'durum')) {
        'KATILDI' => AttendanceStatus.attended,
        'KATILMADI' => AttendanceStatus.absent,
        'MAZERETLI' => AttendanceStatus.excused,
        'GEC_GELDI' => AttendanceStatus.late,
        _ => AttendanceStatus.unknown,
      },
      makeUpAllowed: LiveJson.flag(j, 'telafiTalepEdilebilir'),
    );
  }

  static RequestStatus status(String v) => switch (v) {
    'TALEP' => RequestStatus.requested,
    'ONAY_BEKLIYOR' => RequestStatus.pending,
    'ONAYLANDI' => RequestStatus.approved,
    'RED' => RequestStatus.rejected,
    'PLANLANDI' => RequestStatus.planned,
    'TAMAMLANDI' => RequestStatus.completed,
    'ODEME_BASARISIZ' => RequestStatus.failed,
    'GONDERILIYOR' => RequestStatus.sending,
    'IPTAL' || 'VATANDAS_IPTAL' => RequestStatus.cancelled,
    _ => RequestStatus.unknown,
  };

  static MakeUpRequest makeUp(Map<String, dynamic> j) => MakeUpRequest(
    id: LiveJson.str(j, 'id'),
    registrationId: LiveJson.str(j, 'kayitId'),
    lessonId: LiveJson.str(j, 'kacirilanDersId'),
    lessonDate: LiveJson.date(j['kacirilanDersTarihi']),
    status: status(LiveJson.str(j, 'durum')),
    makeUpDate: LiveJson.date(j['telafiSeansTarihi']),
    createdAt: LiveJson.date(j['talepTarihi']),
    note: j['aciklama'] as String?,
  );

  static RefundRequest refund(Map<String, dynamic> j) => RefundRequest(
    id: LiveJson.str(j, 'id'),
    registrationId: LiveJson.str(j, 'kayitId'),
    status: status(LiveJson.str(j, 'durum')),
    requested: LiveJson.number(j, 'tutarTalep'),
    approved: j['tutarOnaylanan'] as num?,
    createdAt: LiveJson.date(j['talepTarihi']),
    note: j['aciklama'] as String?,
    couponCode: j['kuponKodu'] as String?,
    balanceInstitution: switch (j['bakiyeKurumAdi']) {
      final String name when name.trim().isNotEmpty => name.trim(),
      _ => null,
    },
  );

  /// `basarili: false` → null (gerekçe [failure] ile okunur).
  static RefundQuote? quote(Map<String, dynamic> j) => j['basarili'] == false
      ? null
      : RefundQuote(
          amount: LiveJson.number(j, 'iadeTutari'),
          paid: LiveJson.number(j, 'odenenTutar'),
          used: LiveJson.number(j, 'kullanilanTutar'),
          deduction: LiveJson.number(j, 'kesintiTutari'),
          attended: (j['katilinanDers'] as num?)?.toInt(),
          total: (j['toplamDers'] as num?)?.toInt(),
          coupon: LiveJson.str(j, 'yontem').toUpperCase() == 'KUPON',
        );

  static RefundResult? refundResult(Map<String, dynamic> j) => j['basarili'] == false
      ? null
      : RefundResult(
          amount: j['tutar'] as num?,
          couponCode: j['kuponKodu'] as String?,
          paidBack: LiveJson.flag(j, 'paraIadeEdildi'),
        );

  static ({String code, String message}) failure(Map<String, dynamic> j) =>
      (code: LiveJson.str(j, 'hataKodu'), message: LiveJson.str(j, 'mesaj'));

  static RemainingQuota quota(Map<String, dynamic> j) => RemainingQuota(
    name: LiveJson.str(j, 'kuralAdi'),
    limit: LiveJson.str(j, 'limitMetni'),
    used: LiveJson.integer(j, 'kullanilanHak'),
    total: LiveJson.integer(j, 'toplamHak'),
    remaining: LiveJson.integer(j, 'kalanHak'),
  );

  static AcceptedConsent consent(Map<String, dynamic> j) => AcceptedConsent(
    title: LiveJson.str(j, 'baslik'),
    body: LiveJson.str(j, 'icerik'),
    acceptedAt: LiveJson.date(j['kabulAni']),
  );
}
