import '../../../models/services/program_extras.dart';
import '../../../models/services/registration_status.dart';
import 'application_mappers.dart' show ApplicationMappers;
import 'services_mappers.dart';

/// Program kayıt durumu (Paket A, `docs/entegrasyon/mobil-program-kayit.md`) ve programın yan uçları
/// (seri, grup uygunluğu, iptal önizlemesi, gönderilen başvuru).
abstract final class RegistrationMappers {
  static RegistrationCode code(Object? kod) => switch (kod?.toString().toUpperCase()) {
    'ACIK' => RegistrationCode.open,
    'HENUZ_BASLAMADI' => RegistrationCode.notYetOpen,
    'SATIS_BITTI' => RegistrationCode.salesEnded,
    'PROGRAM_BASLADI' => RegistrationCode.programStarted,
    'KAPALI' => RegistrationCode.closed,
    'DAVETLI' => RegistrationCode.invited,
    _ => RegistrationCode.unknown,
  };

  static Occupancy occupancy(Object? doluluk) => switch (doluluk?.toString().toUpperCase()) {
    'YER_VAR' => Occupancy.available,
    'BEKLEME_LISTESI' => Occupancy.waitlist,
    'DOLU' => Occupancy.full,
    _ => Occupancy.unknown,
  };

  /// `kayitEylemi` (ortak karar 0071): bilinmeyen ya da eksik değer `KAYDOL`.
  static RegistrationAction action(Object? kayitEylemi) => switch (kayitEylemi?.toString().trim().toUpperCase()) {
    'BASVUR' => RegistrationAction.apply,
    'YOK' => RegistrationAction.none,
    _ => RegistrationAction.register,
  };

  /// `ProgramOzetDto` / `ProgramDetayDto` → [RegistrationStatus]. `kayitDurumu` yoksa (eski sunucu)
  /// `kayitAlinabilirMi`'den. [now] yanıtın alındığı an (testte sabitlenir).
  static RegistrationStatus status(Map<String, dynamic> j, {DateTime? now}) {
    final d = j['kayitDurumu'] is Map ? (j['kayitDurumu'] as Map).cast<String, dynamic>() : null;
    final flag = j['kayitAlinabilirMi'];
    // Eski yanıtta durum yoksa: davetli model (site de böyle), sonra `kayitAlinabilirMi`.
    final c = d != null
        ? code(d['kod'])
        : j['kayitModeli']?.toString().toUpperCase() == 'DAVETLI'
        ? RegistrationCode.invited
        : flag == true
        ? RegistrationCode.open
        : flag == false
        ? RegistrationCode.closed
        : RegistrationCode.unknown;
    final seconds = d?['acilisaKalanSaniye'];
    return RegistrationStatus(
      code: c,
      salesStart: utc(d?['satisBaslangici']),
      salesEnd: utc(d?['satisKapanis']),
      opensAt: c == RegistrationCode.notYetOpen && seconds is num
          ? (now ?? DateTime.now()).add(Duration(seconds: seconds.toInt()))
          : null,
      occupancy: occupancy(j['doluluk']),
      action: action(j['kayitEylemi']),
      staffOnly: j['personeleOzel'] == true,
    );
  }

  /// Zaman dilimi işaretsiz tarih UTC kabul edilir (`Kind=Unspecified`); yerel saate çevrilir.
  static DateTime? utc(Object? v) {
    final s = v?.toString().trim() ?? '';
    if (s.isEmpty) return null;
    final marked = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(s);
    return DateTime.tryParse(marked ? s : '${s}Z')?.toLocal();
  }

  static GroupAvailability groupAvailability(Map<String, dynamic> j) => GroupAvailability(
    groupId: LiveJson.str(j, 'grupId'),
    available: LiveJson.flag(j, 'uygun', true),
    reasonCode: j['nedenKodu'] as String?,
    message: j['mesaj'] as String?,
  );

  static ProgramPeriod period(Map<String, dynamic> j, {DateTime? now}) {
    final type = LiveJson.str(j, 'kategoriTipi').toUpperCase();
    final code = LiveJson.str(j, 'kategoriKodu').toUpperCase();
    return ProgramPeriod(
      id: LiveJson.str(j, 'id'),
      title: LiveJson.str(j, 'ad'),
      termLabel: [LiveJson.str(j, 'ustDonemAdi'), LiveJson.str(j, 'donemAdi')].where((s) => s.isNotEmpty).join(' · '),
      placeName: LiveJson.str(j, 'tesisAdi'),
      startsOn: LiveJson.date(j['baslangicTarihi']),
      endsOn: LiveJson.date(j['bitisTarihi']),
      isEvent: type == 'ETKINLIK' || code == 'ETKINLIK',
      registration: status(j, now: now),
    );
  }

  static SubmittedApplication submitted(Map<String, dynamic> j) => SubmittedApplication(
    answers: [
      for (final y in LiveJson.maps(j['yanitlar']))
        SubmittedAnswer(key: LiveJson.str(y, 'anahtar'), label: LiveJson.str(y, 'etiket'), value: LiveJson.str(y, 'deger')),
    ],
    healthNote: _nullable(j['saglikNotu']),
  );

  static CancelPreview cancelPreview(Map<String, dynamic> j) => CancelPreview(
    registrationId: LiveJson.str(j, 'kayitId'),
    programTitle: LiveJson.str(j, 'programAdi'),
    cancellable: LiveJson.flag(j, 'iptalEdilebilir', true),
    cancelDeadline: utc(j['iptalSonAn']),
    blocker: _nullable(j['iptalEngeli']),
    blockerMessage: _nullable(j['iptalEngeliMesaji']),
    paid: LiveJson.number(j, 'odenenTutar'),
    refunded: LiveJson.number(j, 'iadeEdilenTutar'),
    couponRestored: LiveJson.number(j, 'kuponGeriYuklenecek'),
    balanceRestored: LiveJson.number(j, 'bakiyeGeriYuklenecek'),
    needsApproval: LiveJson.flag(j, 'onayGerekir'),
    deadlinePassed: LiveJson.flag(j, 'sureGecmis'),
    canRequest: LiveJson.flag(j, 'iptalTalebiGonderilebilir'),
    refundMethod: _nullable(j['kurumIadeYontemi']),
    pendingRequest: switch (j['bekleyenTalep']) {
      final Map<String, dynamic> t => ApplicationMappers.cancelRequest(t),
      _ => null,
    },
    closesTogether: LiveJson.maps(j['birlikteKapanacaklar']).length,
    offersToWaitlist: LiveJson.flag(j, 'beklemeListesineTeklifGider'),
    balanceInstitution: _nullable(j['iadeBakiyeKurumu']),
  );

  static String? _nullable(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }
}
