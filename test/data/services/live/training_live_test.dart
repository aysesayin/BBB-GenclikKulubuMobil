import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_branch.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/training_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:flutter_test/flutter_test.dart';

/// Canlı: antrenman branşları (`antrenman/branslar`) ve aidatlar (`aidatlarim`).
void main() {
  test('branş: ad, kapak adresi, aylık tutar, grup sayısı; boş açıklama null', () {
    final b = TrainingMappers.branch(const {
      'id': 'g',
      'ad': 'Yüzme',
      'slug': 'yuzme',
      'kisaAciklama': null,
      'ikon': 'swim',
      'kapakMedyaId': 'm1',
      'aylikTutar': 600.00,
      'menudeGoster': true,
      'kategoriSayisi': 1,
    });
    expect((b.name, b.slug, b.info, b.icon, b.monthlyFee, b.groupCount), ('Yüzme', 'yuzme', null, 'swim', 600, 1));
    expect(b.coverUrl, '${LiveEndpoints.mediaUrl('m1')}?boy=1600');
    expect(TrainingMappers.branch(const {'ad': 'Judo', 'slug': 'judo'}).coverUrl, isNull);
  });

  test('branş sayfası: tanıtım ham taşınır; grubun tesisi, şartı, gün ve saati okunur', () {
    final d = TrainingMappers.detail(const {
      'ad': 'Yüzme',
      'slug': 'yuzme',
      'tanitim': 'Birinci.\r\n\r\nİkinci\nsatır.\n\n\n',
      'kategoriler': [
        {
          'id': 'k1',
          'ad': 'Yüzme Alt Yapı',
          'tesis': {'id': 't', 'ad': 'Mihraplı Havuzu', 'slug': 'mihrapli'},
          'sart': {'yasTuru': 'DOGUM_YILI', 'enAz': 2010, 'enCok': 2014, 'cinsiyet': 'KADIN', 'aciklama': ' '},
          'gunler': [4, 2],
          'baslangicSaati': '17:00:00',
          'bitisSaati': '19:30:00',
          'kontenjan': 30,
        },
        {'id': 'k2', 'ad': 'Serbest'},
      ],
    });
    expect(d.about, 'Birinci.\r\n\r\nİkinci\nsatır.');
    final g = d.groups.first;
    expect((g.facilityName, g.facilitySlug, g.ageKind, g.min, g.max), ('Mihraplı Havuzu', 'mihrapli', TrainingAgeKind.birthYear, 2010, 2014));
    expect((g.gender, g.ruleNote, g.days.join(), g.start, g.end, g.capacity), (Gender.female, null, '24', '17:00', '19:30', 30));
    final bare = d.groups.last;
    expect((bare.facilityName, bare.ageKind, bare.gender, bare.days.length, bare.start), ('', TrainingAgeKind.none, Gender.unknown, 0, ''));
  });

  test('branş tanıtımı HTML (0.44.0): eski düz kayıt <p> ile, zengin değer olduğu gibi; boş gövde null', () {
    String? about(Object? v) => TrainingMappers.detail({'ad': 'Yüzme', 'slug': 'yuzme', 'tanitim': v}).about;
    expect(about('<p>Birinci.</p><p>İkinci<br>satır.</p>'), '<p>Birinci.</p><p>İkinci<br>satır.</p>');
    const rich = '<h2>Program</h2><ul><li><strong>Salı</strong></li></ul><table><tr><td>a</td></tr></table>';
    expect(about(rich), rich);
    expect(about('<p></p>'), isNull);
    expect(about('<p>&nbsp;</p>'), isNull);
    expect(about(null), isNull);
  });

  test('grup: kalan yer, dolu, sezon ve cinsiyet (yalnız açık sezon listelenir)', () {
    final d = TrainingMappers.detail(const {
      'ad': 'Yüzme',
      'slug': 'yuzme',
      'kategoriler': [
        {
          'id': 'k1',
          'ad': 'Minikler',
          'sart': {'yasTuru': 'YAS', 'enAz': 7, 'enCok': 10, 'cinsiyet': 'ERKEK', 'aciklama': null},
          'kontenjan': 24,
          'kalanKontenjan': 3,
          'doluMu': false,
          'sezon': {'ad': '2026–2027', 'baslangic': '2026-09-01', 'bitis': '2027-06-30'},
        },
        {'id': 'k2', 'ad': 'Takım', 'kontenjan': 10, 'kalanKontenjan': 0, 'doluMu': true, 'sezon': null},
        {'id': 'k3', 'ad': 'Serbest', 'kontenjan': null, 'kalanKontenjan': null, 'doluMu': false},
        {'id': 'k4', 'ad': 'Yarım sezon', 'sezon': {'ad': 'X', 'baslangic': null, 'bitis': '2027-06-30'}},
      ],
    });
    final [open, full, free, half] = d.groups;
    expect((open.remaining, open.full, open.gender, open.season?.name), (3, false, Gender.male, '2026–2027'));
    expect((open.season!.start, open.season!.end), (DateTime(2026, 9), DateTime(2027, 6, 30)));
    expect((full.remaining, full.full, full.season), (0, true, null));
    expect((free.remaining, free.full, free.capacity), (null, false, 0));
    expect(half.season, isNull);
  });

  test('aidat kartı: aylar eskiden yeniye; geciken, muaf ve bilinmeyen durum', () {
    final a = TrainingMappers.athlete(const {
      'sporcuId': 's1',
      'sporcuAdi': 'Ela',
      'durum': 'PASIF',
      'bransAdi': 'Yüzme',
      'bransSlug': 'yuzme',
      'toplamBorc': 1200.5,
      'gecikmisAy': 1,
      'odemeAcik': true,
      'aylar': [
        {'ay': '2026-12-01', 'odenecekTutar': 600.5, 'durum': 'ODENMEDI', 'gecikti': false, 'odenebilir': true, 'sonOdemeTarihi': '2026-12-10'},
        {'ay': '2026-10-01', 'odenecekTutar': 0, 'durum': 'MUAF'},
        {'ay': '2026-11-01', 'odenecekTutar': 600, 'durum': 'ODENMEDI', 'gecikti': true, 'odenebilir': true},
        {'ay': '2027-01-01', 'odenecekTutar': 600, 'durum': 'YENI_DURUM'},
      ],
    });
    expect((a.active, a.debt, a.overdueCount, a.paymentOpen), (false, 1200.5, 1, true));
    expect(a.months.map((m) => m.status), [DuesMonthStatus.exempt, DuesMonthStatus.overdue, DuesMonthStatus.unpaid, DuesMonthStatus.unpaid]);
    expect(a.months.map((m) => m.payable), [false, true, true, false]);
    expect(a.months[2].dueDate, DateTime(2026, 12, 10));
  });

  test('ödeme geçmişi: sonuç anı yoksa oluşturma anı; durumlar', () {
    DuesPayment of(String durum, {String? sonuc}) => TrainingMappers.payment({
          'id': 'o',
          'sporcuAdi': 'Ela',
          'tutar': 600,
          'durum': durum,
          'olusturmaAni': '2026-12-04T10:00:00Z',
          'sonucAni': sonuc,
          'aylar': ['2026-11-01', '2026-12-01'],
        });
    expect(of('BEKLEMEDE').status, DuesPaymentStatus.pending);
    expect(of('BEKLEMEDE').at, DateTime.utc(2026, 12, 4, 10).toLocal());
    expect(of('ODENDI', sonuc: '2026-12-04T10:05:00Z').at, DateTime.utc(2026, 12, 4, 10, 5).toLocal());
    expect(of('UYGULANAMADI').status, DuesPaymentStatus.notApplied);
    expect(of('ODENDI').months, [DateTime(2026, 11), DateTime(2026, 12)]);
  });

  test('sitedeki adresler uygulama sayfasını açar', () {
    expect(routeForLink(HomeContentMappers.linkFor('/branslar/yuzme')), Routes.trainingBranch('yuzme'));
    expect(routeForLink(HomeContentMappers.linkFor('/branslar')), Routes.sportsSchools);
    expect(routeForLink(HomeContentMappers.linkFor('/hesabim/aidatlar')), Routes.dues);
    expect(PushPayload.routeForTarget('/hesabim/aidatlar'), Routes.dues);
    expect(Routes.isProtected(Routes.dues), isTrue);
    expect(Routes.isProtected(Routes.trainingBranch('yuzme')), isFalse);
  });
}
