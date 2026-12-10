import '../../../models/services/application.dart';
import 'cart_mappers.dart' show CartMappers;
import 'services_mappers.dart';

/// `KayitDto` → [Application]; `kayitlarim/{id}/iptal` (204) → [CancelResult]; `kayitlarim/{id}/qr` → [ApplicationTicket].
abstract final class ApplicationMappers {
  /// `BeklemeTeklifiDto {id, kayitId, programId, programAdi, tesisAdi, teklifTarihi, sonYanitZamani, grupId, grupAdi}`.
  static WaitlistOffer offer(Map<String, dynamic> j) => WaitlistOffer(
    id: LiveJson.str(j, 'id'),
    applicationId: LiveJson.str(j, 'kayitId'),
    title: LiveJson.str(j, 'programAdi'),
    place: LiveJson.str(j, 'tesisAdi'),
    group: LiveJson.str(j, 'grupAdi'),
    deadline: LiveJson.date(j['sonYanitZamani']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );

  static ApplicationStatus status(String durum, String odeme) => switch (durum) {
    'BEKLEMEDE' => odeme == 'BEKLEMEDE' || odeme == 'YOK' ? ApplicationStatus.pendingPayment : ApplicationStatus.approved,
    'ONAYLANDI' => ApplicationStatus.approved,
    'BEKLEME_LISTESI' => ApplicationStatus.waitlist,
    'IPTAL' || 'VATANDAS_IPTAL' || 'BIRAKTI' => ApplicationStatus.cancelled,
    'TAMAMLANDI' => ApplicationStatus.attended,
    _ => ApplicationStatus.unknown,
  };

  static Application application(Map<String, dynamic> j) {
    final st = status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu'));
    final programId = LiveJson.str(j, 'programId');
    final start = LiveJson.date(j['baslangicTarihi']), end = LiveJson.date(j['bitisTarihi']);
    final time = LiveJson.str(j, 'baslangicSaati');
    final who = LiveJson.str(j, 'katilimciTipi') == CartMappers.selfType ? '' : (j['cocukId'] == null ? '' : 'Çocuk');
    final grup = LiveJson.str(j, 'grupAdi');
    final queue = (j['beklemeSirasi'] as num?)?.toInt();
    final active = switch (st) {
      ApplicationStatus.approved || ApplicationStatus.pendingPayment || ApplicationStatus.waitlist => true,
      _ => false,
    };
    final escort = LiveJson.flag(j, 'veliKaydiMi')
        ? Escort.parent
        : LiveJson.flag(j, 'veliEsligi') || j['veliKaydiId'] != null
        ? Escort.child
        : Escort.none;
    return Application(
      id: LiveJson.str(j, 'id'),
      title: LiveJson.str(j, 'programAdi'),
      subtitle: [
        LiveJson.str(j, 'tesisAdi'),
        if (start != null) end == null || end == start ? _dmy(start) : '${_dmy(start)}–${_dmy(end)}',
        if (time.length >= 5) time.substring(0, 5),
        if (grup.isNotEmpty) grup,
        if (who.isNotEmpty) who,
      ].where((s) => s.isNotEmpty).join(' · '),
      status: st,
      paid: LiveJson.str(j, 'odemeDurumu') == 'ODENDI',
      paymentDueAt: st == ApplicationStatus.pendingPayment ? LiveJson.date(j['rezervasyonBitis']) : null,
      note: queue == null ? null : 'Bekleme sırası: $queue',
      // Giriş QR'ı yalnız onaylı kayıtta (web `/bilet/{kayitId}` ile aynı); süreli olduğu için açılınca üretilir.
      ticketOnDemand: LiveJson.str(j, 'durum') == 'ONAYLANDI',
      // Veli kaydı tek başına iptal edilemez (`kayit.veli_kaydi_iptal_edilemez`); çocuğun kaydıyla kapanır.
      canCancel: active && escort != Escort.parent,
      cancelKind: switch (st) {
        ApplicationStatus.waitlist => CancelKind.withdraw,
        ApplicationStatus.pendingPayment => CancelKind.cancel,
        _ => CancelKind.request,
      },
      sourceType: ApplicationSource.service,
      sourceId: programId,
      childId: j['cocukId'] as String?,
      tile: LiveJson.tile(programId),
      icon: 'wave',
      escort: escort,
    );
  }

  static bool matchesFilter(Application a, String? status) => switch (status) {
    'active' => a.isActive,
    'past' => !a.isActive,
    _ => true,
  };

  /// `QrUretimSonucu` → [ApplicationTicket]; üretilemediyse (`basarili: false`) null.
  static ApplicationTicket? ticket(Map<String, dynamic> j) {
    final code = j['kod'] as String?;
    if (!LiveJson.flag(j, 'basarili', true) || code == null || code.isEmpty) return null;
    return ApplicationTicket(
      qrToken: code,
      code: code.length > 4 ? code.substring(code.length - 4) : code,
      validUntil: LiveJson.date(j['gecerlilik']),
    );
  }

  /// QR üretilemedi (`basarili: false`): sunucunun gerekçesi (ör. ödeme henüz kesinleşmedi).
  static ({String code, String message}) ticketFailure(Map<String, dynamic> j) =>
      (code: LiveJson.str(j, 'hataKodu', 'kayit.qr_yok'), message: LiveJson.str(j, 'mesaj'));

  static String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}
