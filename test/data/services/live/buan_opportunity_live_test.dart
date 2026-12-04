import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_opportunity_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı Fırsatlar (`firsatlar*`), BU'AN görevleri (`buan/gorevler*`), Günlük Şans ve Keşfet blokları — web sitesiyle
/// aynı uçlar ve DTO'lar (camelCase, enum adları metin).
void main() {
  Map<String, dynamic> page(List<Object> rows, {int size = 20, int? total}) =>
      {'kayitlar': rows, 'sayfa': 1, 'boyut': size, 'toplamKayit': total ?? rows.length};

  Map<String, dynamic> deal({String id = 'o1', String? endsAt, int? stock, int? meters}) => {
    'id': id,
    'baslik': 'Kahve %20 indirim',
    'kategori': 'YEMEK',
    'indirimEtiketi': '%20',
    'kullanimModeli': 'KASADA_QR',
    'isOrtagi': {'ad': 'Kafe Gençlik', 'logoMetni': 'KG', 'logoUrl': '/api/v1/medya/m1/icerik?boy=800'},
    'bitisAni': endsAt,
    'stok': stock,
    'kalanStok': stock == null ? null : stock - 1,
    'mesafeMetre': meters,
    'konumEtiketi': 'Nilüfer',
    'yeniMi': true,
  };

  List<Map<String, dynamic>> tasks() => [
    {
      'kod': 'HAFTALIK_KITAP',
      'tur': 'BEYAN',
      'ad': 'Kütüphanede kitap oku',
      'grup': 'HAFTALIK',
      'tutar': 50,
      'siklikTuru': 'HAFTADA_N',
      'siklikDegeri': 2,
      'onayGerekir': true,
      'metinGerekir': true,
      'kurallar': ['Haftada en çok iki kez'],
      'adimlar': ['Kütüphaneye git'],
      'kisiDurumu': 'YAPILABILIR',
      'donemdeTamamlanan': 1,
      'donemHakki': 2,
      'baglanti': 'https://kutuphane.bursa.bel.tr',
    },
    {
      'kod': 'GUNLUK_SANS',
      'tur': 'SANS',
      'ad': 'Günlük Şans',
      'grup': 'GUNLUK',
      'tutar': 10,
      'tutarUst': 200,
      'siklikTuru': 'N_GUNDE_BIR',
      'siklikDegeri': 1,
      'sansDilimleri': [10, 20, 50, 200],
      'onayGerekir': false,
      'kisiDurumu': 'YAPILABILIR',
    },
    {
      'kod': 'TEK_ANKET',
      'tur': 'BEYAN',
      'ad': 'Tanışma anketi',
      'grup': 'TEK_SEFERLIK',
      'tutar': 30,
      'siklikTuru': 'BIR_KEZ',
      'siklikDegeri': 1,
      'onayGerekir': false,
      'kisiDurumu': 'TAMAMLANDI',
      'baglanti': 'http://guvensiz.example',
    },
    {
      'kod': 'GUNLUK_YURU',
      'tur': 'BEYAN',
      'ad': 'Yürüyüş',
      'grup': 'GUNLUK',
      'tutar': 20,
      'siklikTuru': 'N_GUNDE_BIR',
      'siklikDegeri': 1,
      'kisiDurumu': 'TAMAMLANDI',
      'sonrakiZaman': '2026-12-04T00:00:00+03:00',
    },
    {'kod': 'YAS_DISI', 'tur': 'BEYAN', 'ad': 'Gece koşusu', 'grup': 'KAMPANYA', 'tutar': 40, 'kisiDurumu': 'UYGUN_DEGIL', 'minYas': 18},
  ];

  group('LiveOpportunityService', () {
    test('liste: önerilen sıralama; iş ortağı, indirim, mesafe, sınırsız stok ve süresiz fırsat eşlenir', () async {
      final server = _FakeServer({
        'GET /firsatlar': (_) => page([deal(meters: 2400), deal(id: 'o2', stock: 10, endsAt: '2026-12-10T21:00:00Z')]),
      });
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      final list = (await svc.list(category: 'YEMEK')).dataOrNull!;
      expect(server.of('GET', '/firsatlar').single.queryParameters, {'kategori': 'YEMEK', 'siralama': 'ONERILEN', 'sayfa': 1, 'boyut': 20});
      final first = list.first;
      expect(first.brand, 'Kafe Gençlik');
      expect(first.discountLabel, '%20');
      expect(first.claimType, ClaimType.qr);
      expect(first.locationLabel, '2,4 km');
      expect(first.logoUrl, endsWith('/api/v1/medya/m1/icerik?boy=800'));
      expect(first.stockTotal, 0, reason: 'stok boş = sınırsız');
      expect(first.daysLeft(DateTime.now()), isNull, reason: 'bitiş yok = süresiz');
      expect(list[1].stockTotal, 10);
      expect(list[1].stockRemaining, 9);
      expect(list[1].endsAt, DateTime.utc(2026, 12, 10, 21));
    });

    test('Yakınımda: konum sorulur, enlem/boylam gönderilir, mesafe metre olarak yazılır', () async {
      final server = _FakeServer({'GET /firsatlar': (_) => page([deal(meters: 650)])});
      var asked = 0;
      final svc = LiveOpportunityService(
        await server.client(),
        cache: server.cache,
        askLocation: () async {
          asked++;
          return (40.2, 29.0);
        },
      );
      final list = (await svc.list(filter: OpportunityFilter.nearby)).dataOrNull!;
      expect(asked, 1);
      final q = server.of('GET', '/firsatlar').single.queryParameters;
      expect(q, containsPair('siralama', 'YAKIN'));
      expect(q, containsPair('enlem', 40.2));
      expect(q, containsPair('boylam', 29.0));
      expect(list.single.locationLabel, '650 m');
    });

    test('kategoriler: fırsatı olmayan atılır, en çok fırsatı olan önce (eşitlikte site sırası)', () async {
      final server = _FakeServer({
        'GET /firsatlar/kategoriler': (_) => [
          {'kategori': 'ULASIM', 'firsatSayisi': 1},
          {'kategori': 'EGLENCE', 'firsatSayisi': 0},
          {'kategori': 'YEMEK', 'firsatSayisi': 3},
          {'kategori': 'KITAP', 'firsatSayisi': 1},
        ],
      });
      final cats = (await LiveOpportunityService(await server.client(), cache: server.cache).categories()).dataOrNull!;
      expect(cats.map((c) => c.id), ['YEMEK', 'ULASIM', 'KITAP']);
      expect(cats.first.label, 'Yemek');
      expect(cats.map((c) => c.usageRank), [0, 1, 2]);
    });

    test('talep: Idempotency-Key başlığı; kasada QR → QR içeriği + yedek kod, marka detaydan', () async {
      final server = _FakeServer({
        'GET /firsatlar/o1': (_) => {...deal(), 'aciklama': 'Her gün geçerli', 'subeler': <Object>[]},
        'POST /firsatlar/o1/talep': (_) => {
          'talepId': 't1',
          'firsatId': 'o1',
          'kullanimModeli': 'KASADA_QR',
          'kod': 'QR-123',
          'yedekKod': '482913',
          'sonKullanmaAni': '2026-12-04T12:00:00Z',
        },
      });
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      final c = (await svc.claim('o1', idempotencyKey: 'k-1')).dataOrNull!;
      expect(server.of('POST', '/firsatlar/o1/talep').single.headers['Idempotency-Key'], 'k-1');
      expect(c.type, ClaimType.qr);
      expect(c.qr, 'QR-123');
      expect(c.pin, '482913');
      expect(c.code, isNull);
      expect(c.brand, 'Kafe Gençlik');
      expect(c.expiresAt, DateTime.utc(2026, 12, 4, 12));
    });

    test('talep reddi (422 stok bitti) → ValidationException, kod ve sunucu mesajı', () async {
      final server = _FakeServer({
        'GET /firsatlar/o1': (_) => deal(),
        'POST /firsatlar/o1/talep': (_) => const _Status(422, {'title': 'Bu fırsatın stoku bitti.', 'status': 422, 'kod': 'firsat.stok_bitti'}),
      });
      final e = (await LiveOpportunityService(await server.client(), cache: server.cache).claim('o1', idempotencyKey: 'k')).errorOrNull;
      expect(e, isA<ValidationException>());
      expect(e?.code, 'firsat.stok_bitti');
      expect(e?.serverMessage, 'Bu fırsatın stoku bitti.');
    });

    test('favoriler cihazda tutulur: işaretlenen fırsat listede favori; favori süzgeci tek büyük sayfa ister', () async {
      final server = _FakeServer({'GET /firsatlar': (_) => page([deal(), deal(id: 'o2')])});
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      await svc.setFavorite('o2', value: true);
      final all = (await svc.list()).dataOrNull!;
      expect({for (final o in all) o.id: o.isFavorite}, {'o1': false, 'o2': true});
      await svc.list(filter: OpportunityFilter.favorites);
      expect(server.of('GET', '/firsatlar').last.queryParameters['boyut'], LiveOpportunityService.favoritesPageSize);
      await svc.setFavorite('o2', value: false);
      expect((await svc.list()).dataOrNull!.any((o) => o.isFavorite), isFalse);
    });

    test('Fırsatlarım: durumlar eşlenir; kod yalnız aktif talepte bilete dönüşür', () async {
      final server = _FakeServer({
        'GET /firsatlarim': (_) => page([
          {
            'talepId': 't1',
            'firsatId': 'o1',
            'baslik': 'Kahve',
            'isOrtagiAdi': 'Kafe',
            'durum': 'AKTIF',
            'kullanimModeli': 'KISIYE_OZEL_KOD',
            'kod': 'ABC123',
            'kodQrGosterilir': true,
          },
          {'talepId': 't2', 'firsatId': 'o2', 'baslik': 'Sinema', 'isOrtagiAdi': 'Sinema', 'durum': 'KULLANILDI', 'kullanimModeli': 'KASADA_QR'},
          {'talepId': 't3', 'firsatId': 'o3', 'baslik': 'Kitap', 'isOrtagiAdi': 'Kitapçı', 'durum': 'SURESI_DOLDU', 'kullanimModeli': 'ORTAK_KOD'},
        ]),
      });
      final items = (await LiveOpportunityService(await server.client(), cache: server.cache).mine()).dataOrNull!;
      expect(items.map((i) => i.status), [WalletStatus.active, WalletStatus.used, WalletStatus.expired]);
      expect(items.first.claim?.code, 'ABC123');
      expect(items.first.claim?.showQr, isTrue);
      expect(items[1].claim, isNull);
    });
  });

  group('LiveBuanService', () {
    test('görevler: bölümler site sırasıyla; kişi durumu, sıklık, ilerleme, metin ve bağlantı eşlenir', () async {
      final server = _FakeServer({'GET /buan/gorevler': (_) => tasks()});
      final groups = (await LiveBuanService(await server.client()).tasks()).dataOrNull!;
      expect(groups.map((g) => g.id), ['daily', 'weekly', 'once', 'campaign']);

      final daily = groups.first.tasks;
      expect(daily.map((t) => t.id), ['GUNLUK_SANS', 'GUNLUK_YURU']);
      expect(daily.first.type, BuanTaskType.spin);
      expect(daily.first.pointsMax, 200);
      expect(daily[1].status, BuanTaskStatus.locked);
      expect(daily[1].lock, BuanTaskLock.limit);
      expect(daily[1].availableAt, DateTime.parse('2026-12-04T00:00:00+03:00'));

      final weekly = groups[1].tasks.single;
      expect(weekly.type, BuanTaskType.declare);
      expect(weekly.frequency, 'Haftada 2');
      expect(weekly.progress, .5);
      expect(weekly.requiresText, isTrue);
      expect(weekly.needsApproval, isTrue);
      expect(weekly.link, 'https://kutuphane.bursa.bel.tr');
      expect(weekly.rules, ['Haftada en çok iki kez']);
      expect(weekly.steps, ['Kütüphaneye git']);

      final once = groups[2].tasks.single;
      expect(once.status, BuanTaskStatus.done);
      expect(once.needsApproval, isFalse);
      expect(once.link, isNull, reason: 'yalnız https bağlantı açılır');

      expect(groups[3].tasks.single.lock, BuanTaskLock.age);
    });

    test('tamamla: metin gövdede; panel onayı → bekliyor, anında yazılan puan → bitti + kazanılan', () async {
      final server = _FakeServer({
        'POST /buan/gorevler/HAFTALIK_KITAP/tamamla': (_) => {'tamamlamaId': 'c1', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50},
        'POST /buan/gorevler/TEK_ANKET/tamamla': (_) => {'tamamlamaId': 'c2', 'durum': 'YAZILDI', 'tutar': 30},
      });
      final svc = LiveBuanService(await server.client());
      final pending = (await svc.completeTask('HAFTALIK_KITAP', declared: true, text: 'Kitabımı okudum')).dataOrNull!;
      expect(server.of('POST', '/buan/gorevler/HAFTALIK_KITAP/tamamla').single.data, {'metin': 'Kitabımı okudum'});
      expect(pending.status, BuanTaskStatus.pending);
      expect(pending.awarded, isNull);

      final done = (await svc.completeTask('TEK_ANKET', declared: true)).dataOrNull!;
      expect(server.of('POST', '/buan/gorevler/TEK_ANKET/tamamla').single.data, isEmpty);
      expect(done.status, BuanTaskStatus.done);
      expect(done.awarded, 30);
    });

    test('tamamlama reddi (422 dönem hakkı doldu) → ValidationException, kod ve mesaj', () async {
      final server = _FakeServer({
        'POST /buan/gorevler/GUNLUK_YURU/tamamla': (_) =>
            const _Status(422, {'title': 'Bu dönemki hakkını kullandın.', 'status': 422, 'kod': 'buan.donem_hakki_doldu'}),
      });
      final e = (await LiveBuanService(await server.client()).completeTask('GUNLUK_YURU', declared: true)).errorOrNull;
      expect(e, isA<ValidationException>());
      expect(e?.code, 'buan.donem_hakki_doldu');
      expect(e?.serverMessage, 'Bu dönemki hakkını kullandın.');
    });

    test('geçmiş: sayfa imleci; durum ve ret gerekçesi; harcama süzgeci istek atmaz', () async {
      final server = _FakeServer({
        'GET /buan/gorevlerim': (_) => page(
          [
            {'id': 'g1', 'gorevKodu': 'HAFTALIK_KITAP', 'gorevAdi': 'Kütüphanede kitap oku', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50, 'tarih': '2026-12-02T10:00:00Z'},
            {
              'id': 'g2',
              'gorevKodu': 'TEK_ANKET',
              'gorevAdi': 'Tanışma anketi',
              'durum': 'REDDEDILDI',
              'tutar': 30,
              'retGerekcesi': 'Kanıt eksik',
              'tarih': '2026-12-01T10:00:00Z',
            },
            {'id': 'g3', 'gorevKodu': 'GUNLUK_SANS', 'gorevAdi': 'Günlük Şans', 'durum': 'YAZILDI', 'tutar': 20, 'tarih': '2026-11-30T10:00:00Z'},
          ],
          size: LiveBuanService.historyPageSize,
          total: 45,
        ),
      });
      final svc = LiveBuanService(await server.client());
      final first = (await svc.transactions(filter: BuanTxFilter.all)).dataOrNull!;
      expect(server.of('GET', '/buan/gorevlerim').single.queryParameters, {'sayfa': 1, 'boyut': LiveBuanService.historyPageSize});
      expect(first.items.map((t) => t.status), [BuanTxStatus.pending, BuanTxStatus.rejected, BuanTxStatus.done]);
      expect(first.items[1].note, 'Kanıt eksik');
      expect(first.items.first.amount, 50);
      expect(first.nextCursor, '2');

      await svc.transactions(filter: BuanTxFilter.all, cursor: '2');
      expect(server.of('GET', '/buan/gorevlerim').last.queryParameters['sayfa'], 2);

      expect((await svc.transactions(filter: BuanTxFilter.spend)).dataOrNull!.items, isEmpty);
      expect(server.of('GET', '/buan/gorevlerim'), hasLength(2));
    });

    test('bakiye, seviye, pazar, lig ve rozet bu API\'de yok → UnavailableException', () async {
      final svc = LiveBuanService(await _FakeServer({}).client());
      expect((await svc.wallet()).errorOrNull, isA<UnavailableException>());
      expect((await svc.level()).errorOrNull, isA<UnavailableException>());
      expect((await svc.market()).errorOrNull, isA<UnavailableException>());
      expect((await svc.badges()).errorOrNull, isA<UnavailableException>());
    });
  });

  group('LiveBuanTasksService', () {
    test('Günlük Şans: SANS görevinin dilimleri; çevirme aynı görevi tamamlar, liste yeniden istenmez', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => tasks(),
        'POST /buan/gorevler/GUNLUK_SANS/tamamla': (_) => {
          'tamamlamaId': 'c3',
          'durum': 'YAZILDI',
          'tutar': 50,
          'dilimSirasi': 2,
          'sonrakiZaman': '2026-12-04T00:00:00+03:00',
        },
      });
      final svc = LiveBuanTasksService(await server.client());
      final status = (await svc.spinStatus()).dataOrNull!;
      expect(status.available, isTrue);
      expect(status.slices.map((s) => s.amount), [10, 20, 50, 200]);

      final r = (await svc.spin('k-1')).dataOrNull!;
      expect(r.sliceIndex, 2);
      expect(r.amount, 50);
      expect(r.nextSpinAt, DateTime.parse('2026-12-04T00:00:00+03:00'));
      expect(server.of('GET', '/buan/gorevler'), hasLength(1));
    });

    test('şans görevi yoksa NotFound; izle / adım / soru akışlarının ucu yok', () async {
      final svc = LiveBuanTasksService(await _FakeServer({'GET /buan/gorevler': (_) => <Object>[]}).client());
      expect((await svc.spinStatus()).errorOrNull, isA<NotFoundException>());
      expect((await svc.steps()).errorOrNull, isA<UnavailableException>());
      expect((await svc.currentVideo()).errorOrNull, isA<UnavailableException>());
    });
  });

  group('canlı modda Fırsatlar ve BU\'AN', () {
    late ApiBackend backend;
    setUp(() => backend = ApiConfig.backend);
    tearDown(() => ApiConfig.backend = backend);

    test('Keşfet: yapılabilir görevler (günlük önce) ve önerilen fırsatlar dolar; "yakında" listesinde yoklar', () async {
      ApiConfig.backend = ApiBackend.live;
      final soon = DateTime.now().add(const Duration(days: 3)).toUtc().toIso8601String();
      final server = _FakeServer({
        'GET /tesisler': (_) => page(<Object>[]),
        'GET /buan/gorevler': (_) => tasks(),
        'GET /firsatlar': (_) => page([deal(endsAt: soon), deal(id: 'o2')]),
      });
      final feed = ((await LiveHomeService(await server.client()).home()) as Success<HomeFeed>).data;
      expect(feed.tasks.map((t) => t.id), ['GUNLUK_SANS', 'HAFTALIK_KITAP']);
      expect(feed.tasks.first.link.type, 'dailySpin');
      expect(feed.tasks[1].link.type, 'task');
      expect(feed.tasks[1].link.id, 'HAFTALIK_KITAP');
      expect(feed.deals.map((d) => d.id), ['o1', 'o2']);
      expect(feed.deals.first.badge, '%20');
      expect(feed.deals.first.daysLeft, isNotNull);
      expect(feed.deals[1].daysLeft, isNull, reason: 'süresiz');
      expect(server.of('GET', '/firsatlar').single.queryParameters, {'siralama': 'ONERILEN', 'sayfa': 1, 'boyut': LiveHomeService.dealCount});
      expect(LiveHomeService.soonBlocks, isNot(contains('tasks')));
      expect(LiveHomeService.soonBlocks, isNot(contains('deals')));
    });

    test('sekmeler açık; yalnız ucu olmayan BU\'AN alt ekranları "yakında"', () {
      ApiConfig.backend = ApiBackend.live;
      expect(Routes.liveUnavailableTabs, isEmpty);
      for (final ok in [Routes.opportunities, Routes.opportunity('o1'), Routes.buan, Routes.dailySpin, Routes.history, Routes.task('x')]) {
        expect(Routes.isLiveUnavailable(ok), isFalse, reason: ok);
      }
      for (final soon in [Routes.market, Routes.reward('r1'), Routes.league, Routes.badges, Routes.watchEarn, Routes.steps, Routes.quiz]) {
        expect(Routes.isLiveUnavailable(soon), isTrue, reason: soon);
      }
      expect(Routes.isProtected(Routes.history), isTrue, reason: 'görev geçmişi oturum ister');
    });
  });
}

/// Hata yanıtı (ProblemDetails gövdesiyle).
class _Status {
  const _Status(this.code, this.body);

  final int code;
  final Object body;
}

/// Yol → yanıt eşlemeli sahte canlı sunucu (zarfsız). Eşleşme yoksa 404 ProblemDetails; [_Status] dönerse o hata.
class _FakeServer {
  _FakeServer(this.routes);

  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];
  late CacheStore cache;

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final handler = routes['${o.method} ${o.path}'];
          final data = handler == null ? const _Status(404, {'title': 'yok', 'status': 404, 'kod': 'yok'}) : handler(o);
          if (data is _Status) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: data.code, data: data.body),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
          }
          h.resolve(Response(requestOptions: o, statusCode: 200, data: data));
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}
