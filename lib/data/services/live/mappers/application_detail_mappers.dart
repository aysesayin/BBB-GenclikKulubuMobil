import '../../../models/services/application_details.dart';
import 'services_mappers.dart';

/// `kayitlarim/{id}/katilimlarim|onaylar|belgeler`, `kayitlarim/kalan-hak`, `rezervasyon/istenen-belgeler`, `telafi/*`,
/// `iade/taleplerim` → başvuru ayrıntısı modelleri.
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

  /// `KayitBelgemDto {id, ad, zorunlu, karar, not, kararAni, yuklemeAni, oncekiKarardan, dosyaAdi}`.
  static RegistrationDocument document(Map<String, dynamic> j) => RegistrationDocument(
    id: LiveJson.str(j, 'id'),
    name: LiveJson.str(j, 'ad'),
    required: LiveJson.flag(j, 'zorunlu', true),
    decision: switch (LiveJson.str(j, 'karar')) {
      'BEKLIYOR' => DocumentDecision.pending,
      'UYGUN' => DocumentDecision.approved,
      'UYGUN_DEGIL' => DocumentDecision.rejected,
      _ => DocumentDecision.unknown,
    },
    note: _text(j['not']),
    decidedAt: LiveJson.date(j['kararAni']),
    uploadedAt: LiveJson.date(j['yuklemeAni']),
    fromEarlier: LiveJson.flag(j, 'oncekiKarardan'),
    fileName: _text(j['dosyaAdi']),
  );

  /// `IstenenBelgeDto {sartId, ad, aciklama, zorunlu, oncekiKararGecerli}`.
  static RequiredDocument required(Map<String, dynamic> j) => RequiredDocument(
    id: LiveJson.str(j, 'sartId'),
    name: LiveJson.str(j, 'ad'),
    description: _text(j['aciklama']),
    required: LiveJson.flag(j, 'zorunlu', true),
    alreadyApproved: LiveJson.flag(j, 'oncekiKararGecerli'),
  );

  static String? _text(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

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
