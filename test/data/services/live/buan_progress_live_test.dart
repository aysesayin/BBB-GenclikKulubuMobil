import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı BU'AN ilerlemesi: seviye, giriş serisi, rozetler ve haftalık lig (docs/entegrasyon/mobil-buan.md, Paket 5).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> seri({int gun = 3, int? bonusGunu = 7, int? bonusPuani = 50}) => {
    'gun': gun,
    'bugunGirildi': true,
    'enUzun': 9,
    'bonusGunu': bonusGunu,
    'bonusPuani': bonusPuani,
    'hafta': [
      for (var i = 0; i < 7; i++)
        {'tarih': '2026-12-${(7 + i).toString().padLeft(2, '0')}', 'girildi': i >= 1 && i <= 3, 'bugun': i == 3},
    ],
  };

  Map<String, dynamic> satir(int sira, int puan, {bool ben = false, String? bolge}) =>
      {
        'sira': sira,
        'ad': 'Kişi $sira.',
        'basHarfler': 'K$sira',
        'puan': puan,
        'ben': ben,
        'arkadas': false,
        'bolge': bolge,
        // 1: https görsel, 2: https değil (yok sayılır), diğerleri: alan yok.
        if (sira == 1) 'gorselAdresi': 'https://hesap.test/api/v1/avatarlar/a.webp',
        if (sira == 2) 'gorselAdresi': 'http://hesap.test/a.webp',
      };

  Map<String, dynamic> lig({String katilim = 'KATILIYOR', bool etkin = true, int? kalan = 120, String? ust = 'Altın'}) => {
    'etkin': etkin,
    'kapsam': 'GENEL',
    'katilim': katilim,
    'ilceKodu': katilim == 'KATILIYOR' ? 'NILUFER' : null,
    'ilceDegisebilirAni': katilim == 'KATILIYOR' ? '2027-01-05T09:00:00Z' : null,
    'kademe': {'sira': 2, 'ad': 'Gümüş', 'yukselmeSayisi': 2, 'dusmeSayisi': 1},
    'ustKademe': ust,
    'altKademe': 'Bronz',
    'hafta': '2026-12-07',
    'haftaSonu': '2026-12-13T21:00:00Z',
    'siralama': [satir(1, 900, bolge: 'YUKSELME'), satir(2, 700, bolge: 'YUKSELME'), satir(3, 400, ben: true), satir(4, 50, bolge: 'DUSME')],
    'ben': katilim == 'KATILIYOR' ? satir(3, 400, ben: true) : null,
    'yukselmeyeKalan': kalan,
    'ilceler': [
      {'kod': 'NILUFER', 'ad': 'Nilüfer'},
      {'kod': 'BURSA_DISI', 'ad': 'Bursa dışı'},
    ],
  };

  late List<RequestOptions> calls;

  Future<LiveBuanService> service(Map<String, Object Function(RequestOptions)> routes) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    calls = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route?.call(o) ?? {'status': 404, 'kod': 'yok'};
          final status = body is Map && body['status'] is int ? body['status'] as int : 200;
          final r = Response<Object?>(requestOptions: o, statusCode: status, data: body);
          if (status >= 400) {
            h.reject(DioException(requestOptions: o, response: r, type: DioExceptionType.badResponse), true);
          } else {
            h.resolve(r, true);
          }
        },
      ),
    );
    return LiveBuanService(DioClient(dio: dio, cache: cache, envelope: false));
  }

  group('seri', () {
    test('gün, bonus ve pazartesi–pazar haftası', () {
      final s = BuanMappers.streak(seri());
      expect((s.days, s.bonusDay, s.bonusAmount), (3, 7, 50));
      expect(s.week, hasLength(7));
      expect([for (final d in s.week) d.done], [false, true, true, true, false, false, false]);
      expect([for (final d in s.week) d.today], [false, false, false, true, false, false, false]);
      expect(s.week.first.date, DateTime(2026, 12, 7));
    });

    test('bonus kapalıysa (null ya da 0) bonus yok', () {
      expect(BuanMappers.streak(seri(bonusGunu: null, bonusPuani: null)).bonusDay, isNull);
      final zero = BuanMappers.streak(seri(bonusPuani: 0));
      expect((zero.bonusDay, zero.bonusAmount), (null, null));
    });

    test('canlı servis buan/seri okur; uç yoksa (404) UnavailableException', () async {
      expect((await (await service({'GET /buan/seri': (_) => seri()})).streak()).dataOrNull?.days, 3);
      expect((await (await service({})).streak()).errorOrNull, isA<UnavailableException>());
    });
  });

  test('seviye: sıra, ad, sonrakine kalan, ilerleme ve seviye yolu', () async {
    final s = await service({
      'GET /buan/seviye': (_) => {
        'seviye': 2,
        'ad': 'Kâşif',
        'sonrakiAd': 'Gezgin',
        'toplam': 640,
        'sonrakineKalan': 360,
        'ilerleme': 0.32,
        'seviyeler': [
          {'sira': 1, 'ad': 'Çaylak', 'esik': 0},
          {'sira': 2, 'ad': 'Kâşif', 'esik': 500},
          {'sira': 3, 'ad': 'Gezgin', 'esik': 1000},
        ],
      },
    });
    final lv = (await s.level()).dataOrNull!;
    expect((lv.level, lv.name, lv.nextName, lv.pointsToNext, lv.progress), (2, 'Kâşif', 'Gezgin', 360, 0.32));
    expect(lv.tiers, ['Çaylak', 'Kâşif', 'Gezgin']);
  });

  test('rozetler: kazanılan ve kilitli; koşul alanları, ikon kataloğu eşlemesi', () async {
    final s = await service({
      'GET /buan/rozetler': (_) => [
        {'id': 'r1', 'ad': 'İlk adım', 'aciklama': 'İlk görevini tamamladın', 'ikon': 'steps', 'kosulTuru': 'ILK_TAMAMLAMA',
          'kosulKazanimTuru': null, 'hedef': 1, 'mevcut': 1, 'kazanildi': true, 'kazanmaAni': '2026-12-08T10:00:00Z', 'bonus': 0},
        {'id': 'r2', 'ad': 'Merkez gezgini', 'aciklama': null, 'ikon': 'compass', 'kosulTuru': 'FARKLI_TESIS_GELIS',
          'kosulKazanimTuru': null, 'hedef': 10, 'mevcut': 7, 'kazanildi': false, 'kazanmaAni': null, 'bonus': 100},
        {'id': 'r3', 'ad': 'Erişilebilir', 'aciklama': null, 'ikon': 'accessible', 'kosulTuru': 'ILK_TAMAMLAMA',
          'kosulKazanimTuru': null, 'hedef': 1, 'mevcut': 0, 'kazanildi': false, 'kazanmaAni': null, 'bonus': 0},
      ],
    });
    final list = (await s.badges()).dataOrNull!;
    // Çizimi olmayan katalog adı (accessible) yıldız olur.
    expect([for (final b in list) (b.id, b.earned, b.icon)], [('r1', true, 'step'), ('r2', false, 'compass'), ('r3', false, 'star')]);
    final locked = list[1];
    expect((locked.conditionKind, locked.current, locked.target, locked.bonus, locked.description), ('FARKLI_TESIS_GELIS', 7, 10, 100, ''));
    expect(list[0].earnedAt, DateTime.utc(2026, 12, 8, 10).toLocal());
    expect(list.map((b) => b.tile), [1, 2, 3]);
  });

  group('lig', () {
    test('kapsam sorguya gider; kademe, bölgeler satırlardan, ilçe gezilemez', () async {
      final s = await service({'GET /buan/lig': (_) => lig()});
      final l = (await s.leaderboard(scope: BuanLeagueScope.district, districtId: 'X')).dataOrNull!;
      expect(calls.single.queryParameters, {'kapsam': 'ILCE'});
      expect((l.tierName, l.promoteTo, l.relegateTo, l.promoteCount, l.relegateCount), ('Gümüş', 'Altın', 'Bronz', 2, 1));
      expect((l.join, l.enabled, l.serverZones, l.districtBrowsable, l.districtId), (BuanLeagueJoin.joined, true, true, false, 'NILUFER'));
      expect([for (final e in l.entries) e.zone], [BuanLeagueZone.promotion, BuanLeagueZone.promotion, null, BuanLeagueZone.relegation]);
      expect([for (final e in l.entries) e.avatarUrl], ['https://hesap.test/api/v1/avatarlar/a.webp', null, null, null]);
      expect((l.me?.rank, l.me?.isMe, l.pointsToPromotion), (3, true, 120));
      expect(l.seasonEndsAt.toUtc(), DateTime.utc(2026, 12, 13, 21));
      expect(l.districtChangeAt?.toUtc(), DateTime.utc(2027, 1, 5, 9));
      expect(l.districts.map((d) => d.id), ['NILUFER', 'BURSA_DISI']);
    });

    final ladder = [
      {'sira': 1, 'ad': 'Bronz', 'yukselmeSayisi': 5, 'dusmeSayisi': 0, 'benim': false},
      {'sira': 2, 'ad': 'Gümüş', 'yukselmeSayisi': 2, 'dusmeSayisi': 1, 'benim': true},
      {'sira': 3, 'ad': 'Altın', 'yukselmeSayisi': 0, 'dusmeSayisi': 3, 'benim': false},
    ];

    test('merdiven: kendi kademesi gösterilirken izleme yok, kademe sorguya yazılmaz', () async {
      final s = await service({'GET /buan/lig': (_) => {...lig(), 'kademeler': ladder, 'gosterilenKademeSira': 2}});
      final l = (await s.leaderboard(scope: BuanLeagueScope.global)).dataOrNull!;
      expect(calls.single.queryParameters, {'kapsam': 'GENEL'});
      expect([for (final t in l.tiers) (t.order, t.name, t.mine)], [(1, 'Bronz', false), (2, 'Gümüş', true), (3, 'Altın', false)]);
      expect((l.ownTier, l.shownTier, l.watching, l.tierName, l.me?.rank), (2, 2, false, 'Gümüş', 3));
    });

    test('başka kademe: ad, komşular ve sayılar merdivenden; ben ve yükselmeye kalan yok', () async {
      final s = await service({
        'GET /buan/lig': (_) => {...lig(kalan: null), 'ben': null, 'kademeler': ladder, 'gosterilenKademeSira': 3},
      });
      final l = (await s.leaderboard(scope: BuanLeagueScope.global, tier: 3)).dataOrNull!;
      expect(calls.single.queryParameters, {'kapsam': 'GENEL', 'kademe': 3});
      expect((l.watching, l.tierName, l.promoteTo, l.relegateTo, l.promoteCount, l.relegateCount), (true, 'Altın', null, 'Gümüş', 0, 3));
      expect((l.me, l.pointsToPromotion), (null, null));
      // İlçe yalnız kendi liginde: kademe gönderilmez.
      await s.leaderboard(scope: BuanLeagueScope.district, tier: 3);
      expect(calls.last.queryParameters, {'kapsam': 'ILCE'});
    });

    test('katılım durumları', () {
      expect(BuanMappers.league(lig(katilim: 'KATILMIYOR')).join, BuanLeagueJoin.notJoined);
      expect(BuanMappers.league(lig(katilim: 'VELI_ONAYI_GEREKLI')).join, BuanLeagueJoin.parentRequired);
      expect(BuanMappers.league(lig(katilim: 'UYGUN_DEGIL')).join, BuanLeagueJoin.ineligible);
      expect(BuanMappers.league(lig(etkin: false)).enabled, isFalse);
    });

    test('katıl: açık rıza + ilçe gövdesi; ayrıl: DELETE', () async {
      final s = await service({
        'POST /buan/lig/katilim': (_) => lig(),
        'DELETE /buan/lig/katilim': (_) => lig(katilim: 'KATILMIYOR'),
      });
      expect((await s.joinLeague(districtId: 'NILUFER')).dataOrNull?.join, BuanLeagueJoin.joined);
      expect(calls.single.data, {'onay': true, 'ilceKodu': 'NILUFER'});
      expect((await s.leaveLeague()).dataOrNull?.join, BuanLeagueJoin.notJoined);
      expect(calls.last.method, 'DELETE');
    });

    test('ilçe ayda bir: 422 buan.ilce_degisim_siniri hata olarak döner', () async {
      final s = await service({
        'POST /buan/lig/katilim': (_) => {'status': 422, 'kod': 'buan.ilce_degisim_siniri', 'mesaj': 'İlçe ayda bir değişir.'},
      });
      expect((await s.joinLeague(districtId: 'NILUFER')).errorOrNull, isA<AppException>());
    });

    test('Keşfet lig kartı: yalnız katılana; ilerleme yükselme bölgesine, en üst kademede kalan yok', () {
      final now = DateTime.utc(2026, 12, 12, 21);
      final card = BuanMappers.homeLeague(BuanMappers.league(lig()), now: now)!;
      expect((card.tier, card.rank, card.pointsToPromotion, card.secondsLeft, card.topTier), ('Gümüş', 3, 120, 86400, false));
      expect(card.progress, closeTo(400 / 520, 1e-9));
      expect(BuanMappers.homeLeague(BuanMappers.league(lig(katilim: 'KATILMIYOR')), now: now), isNull);
      expect(BuanMappers.homeLeague(BuanMappers.league(lig(etkin: false)), now: now), isNull);
      final top = BuanMappers.homeLeague(BuanMappers.league(lig(kalan: null, ust: null)), now: now)!;
      expect((top.topTier, top.progress), (true, 1));
    });
  });

  group('geçmiş (buan/gecmisim)', () {
    Map<String, dynamic> gecmis(List<Object> rows, {int total = 45}) =>
        {'kayitlar': rows, 'sayfa': 1, 'boyut': LiveBuanService.historyPageSize, 'toplamKayit': total};
    final rows = <Object>[
      {
        'id': 'b1',
        'kaynak': 'BONUS',
        'ad': 'Giriş serisi: 14 gün',
        'tutar': 500,
        'durum': 'YAZILDI',
        'tarih': '2026-12-22T06:10:00Z',
        'gorevKodu': null,
        'gorevTuru': null,
        'bonusTuru': 'SERI',
        'retGerekcesi': null,
      },
      {
        'id': 'g1',
        'kaynak': 'BUAN',
        'ad': 'Takip Et Kazan',
        'tutar': 300,
        'durum': 'REDDEDILDI',
        'tarih': '2026-12-21T18:02:00Z',
        'gorevKodu': 'takip-instagram',
        'gorevTuru': 'SOSYAL_TAKIP',
        'bonusTuru': null,
        'retGerekcesi': 'Takip görünmüyor.',
      },
      // Sonradan eklenen bonus türü atlanmaz: "Bonus" olarak listelenir. Bonusta gerekçe gelse de yazılmaz.
      {'id': 'b2', 'kaynak': 'BONUS', 'ad': 'Yeni bonus', 'tutar': 40, 'durum': 'YAZILACAK', 'tarih': '2026-12-20T08:00:00Z', 'bonusTuru': 'YENI', 'retGerekcesi': 'x'},
      for (final (i, t) in ['SEVIYE', 'ROZET', 'LIG', 'FIRSAT'].indexed)
        {'id': 'k$i', 'kaynak': 'BONUS', 'ad': t, 'tutar': 10, 'durum': 'YAZILAMADI', 'tarih': '2026-12-19T08:00:00Z', 'bonusTuru': t},
    ];

    test('görev + bonus satırları: kaynak, bonus türü, durum, ret gerekçesi yalnız görevde; sayfa imleci', () async {
      final svc = await service({'GET /buan/gecmisim': (_) => gecmis(rows)});
      final first = (await svc.transactions(filter: BuanTxFilter.all)).dataOrNull!;
      expect(calls.single.path, '/buan/gecmisim');
      expect(calls.single.queryParameters, {'sayfa': 1, 'boyut': LiveBuanService.historyPageSize});
      expect(first.items.map((t) => t.source), [BuanTxSource.bonus, BuanTxSource.buan, ...List.filled(5, BuanTxSource.bonus)]);
      expect(first.items.map((t) => t.bonusKind), [
        BuanBonusKind.streak,
        null,
        null,
        BuanBonusKind.level,
        BuanBonusKind.badge,
        BuanBonusKind.league,
        BuanBonusKind.opportunity,
      ]);
      expect(first.items.take(3).map((t) => t.status), [BuanTxStatus.done, BuanTxStatus.rejected, BuanTxStatus.queued]);
      expect(first.items.map((t) => t.note), [null, 'Takip görünmüyor.', null, null, null, null, null]);
      expect((first.items.first.title, first.items.first.amount), ('Giriş serisi: 14 gün', 500));
      expect(first.nextCursor, '2');

      await svc.transactions(filter: BuanTxFilter.all, cursor: '2');
      expect(calls.last.queryParameters['sayfa'], 2);
      expect((await svc.transactions(filter: BuanTxFilter.spend)).dataOrNull!.items, isEmpty);
      expect(calls, hasLength(2));
    });

    test('eski sunucu (404): gorevlerim\'e düşer ve bu oturumda gecmisim yeniden istenmez', () async {
      final svc = await service({
        'GET /buan/gorevlerim': (_) => gecmis([
          {'id': 'g1', 'gorevKodu': 'TEK_ANKET', 'gorevAdi': 'Tanışma anketi', 'durum': 'YAZILDI', 'tutar': 30, 'tarih': '2026-12-01T10:00:00Z'},
        ], total: 1),
      });
      final first = (await svc.transactions(filter: BuanTxFilter.all)).dataOrNull!;
      expect(calls.map((c) => c.path), ['/buan/gecmisim', '/buan/gorevlerim']);
      expect((first.items.single.title, first.items.single.source), ('Tanışma anketi', BuanTxSource.buan));
      expect(first.nextCursor, isNull);
      await svc.transactions(filter: BuanTxFilter.all);
      expect(calls.map((c) => c.path), ['/buan/gecmisim', '/buan/gorevlerim', '/buan/gorevlerim']);
    });
  });

  group('özet (buan/ozetim)', () {
    test('cüzdan açık: harcanabilir, rezerve, döküm', () async {
      final svc = await service({
        'GET /buan/ozetim': (_) => {
          'harcanabilir': 1200,
          'rezerve': 300,
          'toplamKazanilan': 2500,
          'harcanan': 1000,
          'onayBekleyen': 50,
          'cuzdan': 'ACIK',
        },
      });
      final s = (await svc.summary()).dataOrNull!;
      expect(s, const BuanSummary(spendable: 1200, reserved: 300, totalEarned: 2500, spent: 1000, pendingApproval: 50));
      expect(s.hasSpendable, isTrue);
    });

    test('cüzdan durumları; cüzdan alanları null; tanınmayan durum "alınamadı"', () {
      BuanSummary of(String cuzdan) => BuanMappers.summary({
        'harcanabilir': null,
        'rezerve': null,
        'toplamKazanilan': 2500,
        'harcanan': null,
        'onayBekleyen': 50,
        'cuzdan': cuzdan,
      });
      expect(of('KAPALI').wallet, BuanWalletState.closed);
      expect(of('HESAP_BAGLI_DEGIL').wallet, BuanWalletState.notLinked);
      expect(of('ALINAMADI').wallet, BuanWalletState.unavailable);
      expect(of('YENI').wallet, BuanWalletState.unavailable);
      final k = of('KAPALI');
      expect((k.spendable, k.reserved, k.spent, k.totalEarned, k.pendingApproval, k.hasSpendable), (null, null, null, 2500, 50, false));
    });

    test('uç yoksa (404) UnavailableException', () async {
      expect((await (await service({})).summary()).errorOrNull, isA<UnavailableException>());
    });
  });
}
