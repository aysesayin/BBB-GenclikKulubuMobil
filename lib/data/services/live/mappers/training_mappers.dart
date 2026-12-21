import '../../../../core/network/api_endpoints.dart';
import '../../../models/services/session.dart';
import '../../../models/training/athlete_dues.dart';
import '../../../models/training/training_branch.dart';
import 'services_mappers.dart';

/// Antrenman branşları ve aidatlar (`antrenman/branslar`, `aidatlarim`). Örnek veri de aynı alan adlarını taşır.
abstract final class TrainingMappers {
  /// `{id, ad, slug, kisaAciklama, ikon, kapakMedyaId, aylikTutar, menudeGoster, kategoriSayisi}`.
  static TrainingBranch branch(Map<String, dynamic> j) {
    final cover = LiveJson.str(j, 'kapakMedyaId').trim();
    return TrainingBranch(
      name: LiveJson.str(j, 'ad'),
      slug: LiveJson.str(j, 'slug'),
      info: _text(j['kisaAciklama']),
      icon: LiveJson.str(j, 'ikon'),
      coverUrl: cover.isEmpty ? null : '${LiveEndpoints.mediaUrl(cover)}?boy=1600',
      monthlyFee: LiveJson.number(j, 'aylikTutar'),
      groupCount: LiveJson.integer(j, 'kategoriSayisi'),
    );
  }

  /// Branş + `tanitim`, `kategoriler[]`.
  static TrainingBranchDetail detail(Map<String, dynamic> j) => TrainingBranchDetail(
        branch: branch(j),
        about: [
          for (final part in LiveJson.str(j, 'tanitim').split(RegExp(r'\r?\n\s*\n')))
            if (part.trim() case final p when p.isNotEmpty) p,
        ],
        groups: [for (final k in LiveJson.maps(j['kategoriler'])) _group(k)],
      );

  /// `{id, ad, tesis {ad, slug}, sart {yasTuru, enAz, enCok, cinsiyet, aciklama}, gunler, baslangicSaati, bitisSaati,
  /// kontenjan}`.
  static TrainingGroup _group(Map<String, dynamic> j) {
    final place = _map(j['tesis']);
    final rule = _map(j['sart']);
    return TrainingGroup(
      id: LiveJson.str(j, 'id'),
      name: LiveJson.str(j, 'ad'),
      facilityName: LiveJson.str(place, 'ad'),
      facilitySlug: LiveJson.str(place, 'slug'),
      ageKind: switch (rule['yasTuru']) {
        'YAS' => TrainingAgeKind.age,
        'DOGUM_YILI' => TrainingAgeKind.birthYear,
        _ => TrainingAgeKind.none,
      },
      min: (rule['enAz'] as num?)?.toInt(),
      max: (rule['enCok'] as num?)?.toInt(),
      gender: switch (rule['cinsiyet']) {
        'KADIN' => Gender.female,
        'ERKEK' => Gender.male,
        _ => Gender.unknown,
      },
      ruleNote: _text(rule['aciklama']),
      days: _days(j['gunler']),
      start: _hour(j['baslangicSaati']),
      end: _hour(j['bitisSaati']),
      capacity: LiveJson.integer(j, 'kontenjan'),
    );
  }

  /// `GET aidatlarim` satırı.
  static AthleteDues athlete(Map<String, dynamic> j) => AthleteDues(
        id: LiveJson.str(j, 'sporcuId'),
        name: LiveJson.str(j, 'sporcuAdi'),
        active: j['durum'] != 'PASIF',
        branch: LiveJson.str(j, 'bransAdi'),
        branchSlug: LiveJson.str(j, 'bransSlug'),
        group: LiveJson.str(j, 'kategoriAdi'),
        facility: LiveJson.str(j, 'tesisAdi'),
        days: _days(j['gunler']),
        start: _hour(j['baslangicSaati']),
        end: _hour(j['bitisSaati']),
        monthlyFee: LiveJson.number(j, 'aylikTutar'),
        debt: LiveJson.number(j, 'toplamBorc'),
        overdueCount: LiveJson.integer(j, 'gecikmisAy'),
        paymentOpen: LiveJson.flag(j, 'odemeAcik'),
        months: [for (final a in LiveJson.maps(j['aylar'])) _month(a)]..sort((a, b) => a.key.compareTo(b.key)),
      );

  /// `{ay, odenecekTutar, durum, sonOdemeTarihi, gecikti, odenebilir}`.
  static DuesMonth _month(Map<String, dynamic> j) => DuesMonth(
        key: LiveJson.str(j, 'ay'),
        amount: LiveJson.number(j, 'odenecekTutar'),
        status: switch (j['durum']) {
          'ODENDI' => DuesMonthStatus.paid,
          'MUAF' => DuesMonthStatus.exempt,
          'IPTAL' => DuesMonthStatus.removed,
          'IADE_EDILDI' => DuesMonthStatus.refunded,
          _ => LiveJson.flag(j, 'gecikti') ? DuesMonthStatus.overdue : DuesMonthStatus.unpaid,
        },
        dueDate: LiveJson.date(j['sonOdemeTarihi']),
        payable: LiveJson.flag(j, 'odenebilir'),
      );

  /// `GET aidatlarim/odemeler` satırı.
  static DuesPayment payment(Map<String, dynamic> j) => DuesPayment(
        id: LiveJson.str(j, 'id'),
        athlete: LiveJson.str(j, 'sporcuAdi'),
        branch: LiveJson.str(j, 'bransAdi'),
        amount: LiveJson.number(j, 'tutar'),
        status: switch (j['durum']) {
          'ODENDI' => DuesPaymentStatus.paid,
          'BASARISIZ' => DuesPaymentStatus.failed,
          'YENILENDI' => DuesPaymentStatus.renewed,
          'IADE_EDILDI' => DuesPaymentStatus.refunded,
          'UYGULANAMADI' => DuesPaymentStatus.notApplied,
          _ => DuesPaymentStatus.pending,
        },
        at: (LiveJson.date(j['sonucAni']) ?? LiveJson.date(j['olusturmaAni']))?.toLocal(),
        months: [for (final a in LiveJson.strings(j, 'aylar')) ?DateTime.tryParse(a)],
      );

  static Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

  static String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

  static List<int> _days(Object? v) =>
      ({for (final d in (v as List?)?.whereType<num>() ?? const <num>[]) d.toInt()}.where((d) => d >= 1 && d <= 7).toList()..sort());

  /// "17:00:00" → "17:00".
  static String _hour(Object? v) => v is String && v.length >= 5 ? v.substring(0, 5) : '';
}
