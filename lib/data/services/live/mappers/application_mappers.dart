import '../../../models/home/app_link.dart';
import '../../../models/services/application.dart';
import 'place_mappers.dart' show HomeContentMappers;
import 'services_mappers.dart';

/// `KayitDto` → [Application]; `kayitlarim/{id}/iptal` (204) → [CancelResult]; `kayitlarim/{id}/qr` → [ApplicationTicket];
/// `kayitlarim/{id}/iptal-talebi` → [CancelRequest].
abstract final class ApplicationMappers {
  /// `KatilimciTipi.COCUGU`: kayıt çocuk adına.
  static const childType = 'COCUGU';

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
    'BELGE_INCELEMEDE' => ApplicationStatus.documentReview,
    'IPTAL' || 'VATANDAS_IPTAL' => ApplicationStatus.cancelled,
    'BIRAKTI' => ApplicationStatus.left,
    'TAMAMLANDI' => ApplicationStatus.attended,
    _ => ApplicationStatus.unknown,
  };

  /// Profildeki "Katıldığın etkinlik" sayacına girer mi? Sunucunun katılımcı kuralıyla aynı: kesinleşmiş kayıt
  /// (ONAYLANDI, TAMAMLANDI, BIRAKTI), veli eşlik kaydı sayılmaz. Onaylı kayıt başladıysa sayılır (seansta seans günü,
  /// değilse ilk gün bugün ya da önce; bilet okutulduysa hemen). İptal, ödeme bekleyen, yedek, belge incelemede ve
  /// ödemesi tamamlanmayan sayılmaz. Velinin oturumunda çocuk adına kayıt sayılmaz (katılan çocuktur); çocuk
  /// oturumunda liste zaten yalnız çocuğun kayıtlarıdır ([includeChildren]).
  static bool countsAsAttended(Map<String, dynamic> j, {required DateTime today, bool includeChildren = false}) {
    if (LiveJson.flag(j, 'odemeTamamlanmadi') || LiveJson.flag(j, 'veliKaydiMi')) return false;
    if (!includeChildren && LiveJson.str(j, 'katilimciTipi') == childType) return false;
    switch (LiveJson.str(j, 'durum')) {
      case 'TAMAMLANDI' || 'BIRAKTI':
        return true;
      case 'ONAYLANDI':
        if (j['girisAni'] != null) return true;
        final d = LiveJson.date(j['seansTarihi']) ?? LiveJson.date(j['baslangicTarihi']);
        return d == null || !DateTime(d.year, d.month, d.day).isAfter(DateTime(today.year, today.month, today.day));
      default:
        return false;
    }
  }

  /// Sunucunun verdiği program yolu (`/programlar/…`, `/havuzlar/{tesis}/{program}`, `/spor-okullari/…`) → uygulamadaki
  /// program ya da seans sayfası; yol yoksa null. Tanınmayan yol [programId] ile program sayfasını açar.
  static AppLink? programLink(Object? path, {String programId = ''}) {
    if (path is! String || path.trim().isEmpty) return null;
    final link = HomeContentMappers.linkFor(path);
    if (const {'event', 'sessions'}.contains(link.type) && (link.id?.isNotEmpty ?? false)) return link;
    return programId.isEmpty ? null : AppLink(type: 'event', id: programId);
  }

  static Application application(Map<String, dynamic> j) {
    // Ödeme tamamlanmadıysa sunucuda durum IPTAL'dir ama kayıt hiç oluşmamıştır (site de "iptal" demez).
    final st = LiveJson.flag(j, 'odemeTamamlanmadi')
        ? ApplicationStatus.paymentIncomplete
        : status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu'));
    final programId = LiveJson.str(j, 'programId');
    final start = LiveJson.date(j['baslangicTarihi']), end = LiveJson.date(j['bitisTarihi']);
    final time = LiveJson.str(j, 'baslangicSaati');
    final grup = LiveJson.str(j, 'grupAdi');
    final active = switch (st) {
      ApplicationStatus.approved || ApplicationStatus.pendingPayment || ApplicationStatus.waitlist || ApplicationStatus.documentReview => true,
      _ => false,
    };
    // Proje kararı 0014: iade edilmemiş ödemesi olan kayıt doğrudan iptal edilmez, iptal talebi gönderilir. Düğme
    // sunucunun kararıyla çizilir (site Başvurularım ile aynı); bekleyen talepte yerine "Talebi geri çek" gelir.
    final needsApproval = LiveJson.flag(j, 'iptalOnayGerekir');
    final canRequest = LiveJson.flag(j, 'iptalTalebiGonderilebilir');
    final request = switch (j['iptalTalebi']) {
      final Map<String, dynamic> t => cancelRequest(t),
      _ => null,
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
      ].where((s) => s.isNotEmpty).join(' · '),
      status: st,
      paid: LiveJson.str(j, 'odemeDurumu') == 'ODENDI',
      paymentDueAt: st == ApplicationStatus.pendingPayment ? LiveJson.date(j['rezervasyonBitis']) : null,
      queuePosition: (j['beklemeSirasi'] as num?)?.toInt(),
      // Giriş QR'ı yalnız onaylı kayıtta (web `/bilet/{kayitId}` ile aynı); süreli olduğu için açılınca üretilir.
      ticketOnDemand: LiveJson.str(j, 'durum') == 'ONAYLANDI',
      // Veli kaydı tek başına iptal edilemez (`kayit.veli_kaydi_iptal_edilemez`); çocuğun kaydıyla kapanır.
      canCancel: active && escort != Escort.parent && !(request?.pending ?? false) && (!needsApproval || canRequest),
      cancelKind: switch (st) {
        _ when needsApproval => CancelKind.request,
        ApplicationStatus.waitlist => CancelKind.withdraw,
        _ => CancelKind.cancel,
      },
      sourceType: ApplicationSource.service,
      sourceId: programId,
      childId: j['cocukId'] as String?,
      forChild: LiveJson.str(j, 'katilimciTipi') == childType,
      category: switch (j['kategoriAdi']) {
        final String c when c.trim().isNotEmpty => c.trim(),
        _ => null,
      },
      tile: LiveJson.tile(programId),
      icon: 'wave',
      escort: escort,
      cancelNeedsApproval: needsApproval,
      canRequestCancel: canRequest,
      cancelBlocker: switch (j['iptalEngeli']) {
        final String b when b.isNotEmpty => b,
        _ => null,
      },
      cancelRequest: request,
      documentReview: switch (j['belgeDurumu']) {
        'BEKLIYOR' => DocumentReview.pending,
        'UYGUN' => DocumentReview.approved,
        'GERI_CEVRILDI' => DocumentReview.returned,
        _ => null,
      },
      documentDeadline: LiveJson.date(j['belgeYuklemeBitis']),
      retryLink: programLink(j['yenidenDenemeYolu'], programId: programId),
      placeName: LiveJson.str(j, 'tesisAdi').trim(),
      placeAddress: switch (j['tesisAdresi']) {
        final String a when a.trim().isNotEmpty => a.trim(),
        _ => null,
      },
      placeLat: (j['tesisEnlem'] as num?)?.toDouble(),
      placeLng: (j['tesisBoylam'] as num?)?.toDouble(),
      schedule: schedule(j),
      nextTermLink: programLink(j['sonrakiProgramYolu']),
    );
  }

  /// Ders takvimi; seans kaydında ([seansTarihi]) tek gün. Tarih ya da saat eksikse null.
  static LessonSchedule? schedule(Map<String, dynamic> j) {
    final session = LiveJson.date(j['seansTarihi']);
    final start = session ?? LiveJson.date(j['baslangicTarihi']), end = session ?? LiveJson.date(j['bitisTarihi']);
    final from = LiveJson.str(j, 'baslangicSaati'), to = LiveJson.str(j, 'bitisSaati');
    if (start == null || end == null || from.length < 5 || to.length < 5) return null;
    return LessonSchedule(
      startsOn: start,
      endsOn: end,
      startTime: from.substring(0, 5),
      endTime: to.substring(0, 5),
      weekdays: session != null ? const [] : [for (final d in (j['dersGunleri'] as List?) ?? const []) if (d is num) d.toInt()],
    );
  }

  /// `IptalTalebiOzetDto {id, durum, talepTarihi, kararTarihi, kararNotu, iadeTutari, belgeVar, aciklama}`.
  static CancelRequest cancelRequest(Map<String, dynamic> j) => CancelRequest(
    id: LiveJson.str(j, 'id'),
    status: switch (LiveJson.str(j, 'durum')) {
      'BEKLIYOR' => CancelRequestStatus.pending,
      'ONAYLANDI' => CancelRequestStatus.approved,
      'REDDEDILDI' => CancelRequestStatus.rejected,
      'GERI_CEKILDI' => CancelRequestStatus.withdrawn,
      'KAPANDI' => CancelRequestStatus.closed,
      _ => CancelRequestStatus.unknown,
    },
    requestedAt: LiveJson.date(j['talepTarihi']),
    decidedAt: LiveJson.date(j['kararTarihi']),
    decisionNote: switch (j['kararNotu']) {
      final String n when n.trim().isNotEmpty => n.trim(),
      _ => null,
    },
    refundAmount: j['iadeTutari'] as num?,
    hasDocument: LiveJson.flag(j, 'belgeVar'),
    note: switch (j['aciklama']) {
      final String n when n.trim().isNotEmpty => n.trim(),
      _ => null,
    },
  );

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
