import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/gift_market_flag.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_icons.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_opportunity_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/gift_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_icons.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_icons.dart';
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
      'ad': 'Profilini tamamla',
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
      expect(first.stockTotal, isNull, reason: 'stok boş = sınırsız ya da gizli');
      expect(first.daysLeft(DateTime.now()), isNull, reason: 'bitiş yok = süresiz');
      expect(list[1].stockTotal, 10);
      expect(list[1].stockRemaining, 9);
      expect(list[1].endsAt, DateTime.utc(2026, 12, 10, 21).toLocal());
    });

    test('arama ve Popüler: ara=, siralama=POPULER; populerMi rozeti', () async {
      final server = _FakeServer({
        'GET /firsatlar': (_) => page([{...deal(), 'populerMi': true}, deal(id: 'o2')]),
      });
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      final list = (await svc.list(filter: OpportunityFilter.popular, search: 'kafe')).dataOrNull!;
      expect(list.map((o) => o.isPopular), [true, false]);
      expect(server.of('GET', '/firsatlar').single.queryParameters, {'siralama': 'POPULER', 'sayfa': 1, 'boyut': 20, 'ara': 'kafe'});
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
      expect(c.expiresAt, DateTime.utc(2026, 12, 4, 12).toLocal());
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

    test('favori hesapta: durum favorideMi’den, favoriler=true süzgeci sunucuda, aç/kapa POST favori FIRSAT', () async {
      final server = _FakeServer({
        'GET /firsatlar': (o) => o.queryParameters['favoriler'] == true
            ? page([{...deal(id: 'o2'), 'favorideMi': true}])
            : page([{...deal(), 'favorideMi': false}, {...deal(id: 'o2'), 'favorideMi': true}, {...deal(id: 'o3'), 'favorideMi': null}]),
        'POST /favori': (_) => {'basarili': true, 'favoride': true},
      });
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      final all = (await svc.list()).dataOrNull!;
      expect({for (final o in all) o.id: o.isFavorite}, {'o1': false, 'o2': true, 'o3': false});
      expect(server.of('GET', '/firsatlar').single.queryParameters.containsKey('favoriler'), isFalse);
      final favs = (await svc.list(filter: OpportunityFilter.favorites)).dataOrNull!;
      expect(favs.map((o) => o.id), ['o2']);
      expect(server.of('GET', '/firsatlar').last.queryParameters, containsPair('favoriler', true));
      expect((await svc.setFavorite('o1', value: true)).errorOrNull, isNull);
      expect(server.of('POST', '/favori').single.data, {'hedefTipi': 'FIRSAT', 'hedefId': 'o1'});
      expect(server.cache.readList(LiveOpportunityService.favoritesKey), isEmpty, reason: 'cihaza yazılmaz');
    });

    test('aç/kapa ters yöne gittiyse (başka cihazda değişmiş) bir kez daha çevrilir; 404 hedef yok hata döner', () async {
      var favoride = true; // sunucuda zaten favoride, uygulama değil sanıyor
      final server = _FakeServer({
        'POST /favori': (o) => (o.data as Map)['hedefId'] == 'yok'
            ? const _Status(404, {'title': 'Favoriye eklenecek kayıt bulunamadı.', 'status': 404, 'kod': 'favori.hedef_bulunamadi'})
            : {'basarili': true, 'favoride': favoride = !favoride},
      });
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      expect((await svc.setFavorite('o1', value: true)).errorOrNull, isNull);
      expect(server.of('POST', '/favori'), hasLength(2));
      expect(favoride, isTrue);
      final e = (await svc.setFavorite('yok', value: true)).errorOrNull;
      expect(e, isA<NotFoundException>());
      expect(e?.code, 'favori.hedef_bulunamadi');
    });

    test('detay: slug, favorideMi, iş ortağının diğerleri ve benzerler (liste kartı, en çok 4); slug ucu', () async {
      Map<String, dynamic> detail() => {
        ...deal(),
        'slug': 'kahve-20-indirim',
        'favorideMi': true,
        'subeler': <Object>[],
        'isOrtagininDigerleri': [for (var i = 0; i < 5; i++) {...deal(id: 'p$i'), 'slug': 'p-$i', 'favorideMi': i == 0}],
        'benzerler': [deal(id: 's1'), {'baslik': 'kimliksiz'}],
      };
      final server = _FakeServer({'GET /firsatlar/o1': (_) => detail(), 'GET /firsatlar/slug/kahve-20-indirim': (_) => detail()});
      final svc = LiveOpportunityService(await server.client(), cache: server.cache);
      final d = (await svc.detail('o1')).dataOrNull!;
      expect(d.summary.slug, 'kahve-20-indirim');
      expect(d.summary.isFavorite, isTrue);
      expect(d.partnerOthers.map((o) => o.id), ['p0', 'p1', 'p2', 'p3']);
      expect(d.partnerOthers.first.isFavorite, isTrue);
      expect(d.partnerOthers.first.brand, 'Kafe Gençlik');
      expect(d.similar.map((o) => o.id), ['s1']);
      final bySlug = (await svc.detailBySlug('kahve-20-indirim')).dataOrNull!;
      expect(bySlug.summary.id, 'o1');
      expect(server.of('GET', '/firsatlar/slug/kahve-20-indirim'), hasLength(1));
    });

    test('paylaşım bağlantısı sitedeki slug adresi; GUID paylaşılmaz', () {
      const guid = '0193a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';
      expect(ApiEndpoints.opportunityShareLink(id: guid, slug: 'kahve-20-indirim'), '${ApiConfig.liveSiteUrl}/firsatlar/kahve-20-indirim');
      expect(ApiEndpoints.opportunityShareLink(id: guid, slug: 'kahve-20-indirim'), isNot(contains(guid)));
      ApiConfig.backend = ApiBackend.live;
      addTearDown(() => ApiConfig.backend = ApiBackend.mock);
      expect(ApiEndpoints.opportunityShareLink(id: guid, slug: ''), '${ApiConfig.liveSiteUrl}/firsatlar');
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
      expect(daily[1].availableAt, DateTime.parse('2026-12-04T00:00:00+03:00').toLocal());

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

    test('otomatik görevler: tür, görsel (göreli → tam adres), tavanlar, adım eşiği ve aylık sıklık', () async {
      Map<String, dynamic> auto(String kod, String tur, [Map<String, dynamic> extra = const {}]) => {
        'kod': kod,
        'tur': tur,
        'ad': kod,
        'grup': 'GUNLUK',
        'tutar': 25,
        'siklikTuru': 'N_GUNDE_BIR',
        'siklikDegeri': 1,
        'otomatik': true,
        'kisiDurumu': 'YAPILABILIR',
        ...extra,
      };
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [
          auto('ANKET_1', 'ANKET', {
            'gorselUrl': '/api/v1/medya/m9/icerik?boy=800',
            'gunlukTavan': 2,
            'haftalikTavan': 0,
            'aylikTavan': 10,
            'siklikTuru': 'AYDA_N',
            'siklikDegeri': 4,
          }),
          auto('GELIS', 'TESIS_GELIS'),
          auto('DERS', 'ETKINLIK_KATILIM'),
          auto('DAVET_1', 'DAVET'),
          auto('ADIM_8K', 'ADIM', {'adimEsigi': 8000}),
          auto('GIRIS', 'UYGULAMA_GIRIS'),
          auto('YENI', 'GELECEKTEKI_TUR'),
        ],
        'GET /buan/mobil-durumu': (_) => {'etkin': true},
      });
      final tasks = (await LiveBuanService(await server.client()).tasks()).dataOrNull!.single.tasks;
      expect(tasks.map((t) => t.type), [
        BuanTaskType.survey,
        BuanTaskType.qr,
        BuanTaskType.attend,
        BuanTaskType.invite,
        BuanTaskType.steps,
        BuanTaskType.appLogin,
        BuanTaskType.unknown,
      ]);
      expect(tasks.every((t) => t.automatic), isTrue);
      final survey = tasks.first;
      expect(survey.imageUrl, startsWith('https://'));
      expect(survey.imageUrl, endsWith('/api/v1/medya/m9/icerik?boy=800'));
      expect(survey.dailyCap, 2);
      expect(survey.weeklyCap, isNull, reason: '0 = tavan yok');
      expect(survey.monthlyCap, 10);
      expect(survey.frequency, 'Ayda 4');
      expect(tasks[4].stepGoal, 8000);
      expect(tasks[1].imageUrl, isNull);
    });

    test('Puanlarım: BU\'AN ve program satırları, çocuk satırı, toplamlar ve sonraki sayfa', () async {
      final server = _FakeServer({
        'GET /puanlarim': (_) => {
          'kayitlar': [
            {'id': 'p1', 'kaynak': 'BUAN', 'aciklama': 'Günlük Şans', 'tutar': 20, 'durum': 'YAZILDI', 'tarih': '2026-12-02T10:00:00Z'},
            {'id': 'p2', 'kaynak': 'PROGRAM', 'aciklama': 'Yüzme Kursu', 'tutar': 500, 'durum': 'YAZILDI', 'tarih': '2026-12-01T10:00:00Z', 'cocukId': 'c1'},
            {'id': 'p4', 'kaynak': 'BONUS', 'bonusTuru': 'LIG', 'aciklama': 'Gümüş lig 1.', 'tutar': 0, 'durum': 'YAZILDI', 'tarih': '2026-11-30T11:00:00Z'},
            {'id': 'p3', 'kaynak': 'BUAN', 'aciklama': 'Kitap oku', 'tutar': 50, 'durum': 'ONAY_BEKLIYOR', 'tarih': '2026-11-30T10:00:00Z'},
          ],
          'sayfa': 1,
          'boyut': LiveBuanService.historyPageSize,
          'toplamKayit': 45,
          'kazanilanToplam': 1250,
          'bekleyenToplam': 50,
        },
      });
      final svc = LiveBuanService(await server.client());
      final first = (await svc.points()).dataOrNull!;
      expect(server.of('GET', '/puanlarim').single.queryParameters, {'sayfa': 1, 'boyut': LiveBuanService.historyPageSize});
      expect(first.earned, 1250);
      expect(first.pending, 50);
      expect(first.nextPage, 2);
      expect(first.items.map((t) => t.source), [BuanTxSource.buan, BuanTxSource.program, BuanTxSource.bonus, BuanTxSource.buan]);
      expect(first.items.map((t) => t.bonusKind), [null, null, BuanBonusKind.league, null]);
      expect(first.items.map((t) => t.forChild), [false, true, false, false]);
      expect(first.items.map((t) => t.status), [BuanTxStatus.done, BuanTxStatus.done, BuanTxStatus.done, BuanTxStatus.pending]);
      expect(first.items[1].title, 'Yüzme Kursu');

      await svc.points(page: 3);
      expect(server.of('GET', '/puanlarim').last.queryParameters['sayfa'], 3);
    });

    test('bakiye, seviye, lig ve rozet bu API\'de yok → UnavailableException', () async {
      final svc = LiveBuanService(await _FakeServer({}).client());
      expect((await svc.wallet()).errorOrNull, isA<UnavailableException>());
      expect((await svc.level()).errorOrNull, isA<UnavailableException>());
      expect((await svc.badges()).errorOrNull, isA<UnavailableException>());
    });
  });

  group('Hediye pazarı (canlı)', () {
    Map<String, dynamic> card({String id = 'h1', String teslim = 'Kargo', Map<String, dynamic>? uygunluk}) => {
      'id': id,
      'ad': 'Termos',
      'aciklama': 'Çelik termos',
      'puanMaliyeti': 400,
      'kategori': 'Ev',
      'gorselUrl': 'https://cdn.example/t.png',
      'teslimTuru': teslim,
      'ortak': false,
      'kalanStok': 5,
      'limitler': {'gunlukEnCok': 1},
      'uygunluk': uygunluk ?? {'uygun': true},
    };

    test('katalog: kart, teslim türü, sınır ve uygunluk nedeni eşlenir', () async {
      final server = _FakeServer({
        'GET /hediyeler': (_) => [card(), card(id: 'h2', teslim: 'Kod', uygunluk: {'uygun': false, 'neden': 'limit_doldu'})],
      });
      final market = (await LiveBuanService(await server.client()).market()).dataOrNull!;
      expect(market.categories.single.label, 'Ev');
      final first = market.items.first;
      expect((first.price, first.stock, first.delivery, first.perPersonLimit), (400, 5, GiftDelivery.cargo, 1));
      expect(first.perPersonPeriod, BuanLimitPeriod.day);
      expect(first.imageUrl, 'https://cdn.example/t.png');
      expect(first.limitReached, isFalse);
      expect(market.items[1].delivery, GiftDelivery.code);
      expect(market.items[1].limitReached, isTrue);
      // İkon yoksa addan / kategoriden: "Termos" → termos çizimi.
      expect(first.icon, 'thermos');
    });

    test('açıklama: panelin biçimli metni taşınır; görünür metni yoksa boş', () {
      expect(GiftMappers.reward({...card(), 'aciklama': '<p>Çelik <strong>termos</strong></p>'}).description, '<p>Çelik <strong>termos</strong></p>');
      for (final empty in [null, '<p></p>', '<p>&nbsp;</p>']) {
        expect(GiftMappers.reward({...card(), 'aciklama': empty}).description, isEmpty, reason: '$empty');
      }
    });

    test('ikon: addan, sonra kategoriden tasarımdaki ödül ikonu (ilk eşleşen kazanır)', () {
      expect(GiftMappers.icon('Teleferik bileti', 'Deneyim'), 'cable');
      expect(GiftMappers.icon('Bursaspor maç bileti', 'Deneyim'), 'trophy');
      expect(GiftMappers.icon('Sinema bileti', 'Deneyim'), 'star');
      expect(GiftMappers.icon('Kitap çeki 200 ₺', 'Alışveriş'), 'book');
      expect(GiftMappers.icon('Market hediye çeki', 'ALIŞVERİŞ'), 'bag');
      expect(GiftMappers.icon('Yüzme kursu', 'Eğitim'), 'waves');
      expect(GiftMappers.icon('İngilizce kursu', 'Eğitim'), 'lang');
      expect(GiftMappers.icon('Satranç turnuvası', 'Etkinlik'), 'trophy');
      expect(GiftMappers.icon('Kapadokya kültür turu', 'Seyahat'), 'mountain');
      expect(GiftMappers.icon('Steam kodu', 'Dijital Kod'), 'game');
      expect(GiftMappers.icon('Termos', 'Diğer'), 'thermos');
      expect(GiftMappers.icon('Hediye paketi', 'Diğer'), 'gift');
      // Canlı katalogdaki eşya hediyeleri (18 Ara 2026): ilk eşleşen kazanır.
      expect(GiftMappers.icon('Oyuncu Mouse Klavye Seti', ''), 'keyboard');
      expect(GiftMappers.icon('Fotoğraf Makinesi', ''), 'camera');
      expect(GiftMappers.icon('Kahve Makinesi', ''), 'coffee');
      expect(GiftMappers.icon('B Kafe Kahve ve Pasta', ''), 'cup');
      expect(GiftMappers.icon('Akıllı Saat', ''), 'watch');
      expect(GiftMappers.icon('Bluetooth Hoparlör', ''), 'speaker');
      expect(GiftMappers.icon('Kabin Boy Valiz', ''), 'suitcase');
      expect(GiftMappers.icon('Bursa Hayvanat Bahçesi Girişi', ''), 'paw');
      expect(GiftMappers.icon('BUDO Seferi', ''), 'boat');
      expect(GiftMappers.icon('Saç Şekillendirici', ''), 'dryer');
    });

    test('al: Idempotency-Key başlıkta, adres gövdede; kodsuz talepte kod boş', () async {
      final server = _FakeServer({
        'POST /hediyeler/h1/al': (_) => {
          'talep': {'id': 't1', 'hediyeAdi': 'Termos', 'teslimTuru': 'Kargo', 'puan': 400, 'durum': 'Alindi'},
          'kalanBakiye': 600,
          'tekrar': false,
        },
      });
      const address = GiftAddress(fullName: 'Ad Soyad', phone: '05550000000', address: 'Cad. 1', city: 'Bursa', district: 'Nilüfer');
      final r = (await LiveBuanService(await server.client()).redeem('h1', idempotencyKey: 'anahtar-123', address: address)).dataOrNull!;
      expect((r.code, r.balance, r.delivery), ('', 600, GiftDelivery.cargo));
      final call = server.of('POST', '/hediyeler/h1/al').single;
      expect(call.headers['Idempotency-Key'], 'anahtar-123');
      expect((call.data as Map)['teslimAdresi'], {'adSoyad': 'Ad Soyad', 'telefon': '05550000000', 'acikAdres': 'Cad. 1', 'il': 'Bursa', 'ilce': 'Nilüfer'});
    });

    test('hediyelerim sayfalı; bakiye harcanabilir; pazar durumu etkin', () async {
      final server = _FakeServer({
        'GET /hediyelerim': (_) => page([
          {'id': 't1', 'hediyeAdi': 'Bilet', 'teslimTuru': 'Kod', 'puan': 250, 'durum': 'TeslimEdildi', 'kod': 'SNM-1', 'olusmaZamani': '2026-12-01T10:00:00Z'},
          {'id': 't2', 'hediyeAdi': 'Termos', 'teslimTuru': 'Kargo', 'puan': 400, 'durum': 'KargoyaVerildi', 'kargoFirmasi': 'PTT', 'kargoTakipNo': 'KP1'},
        ], total: 45),
        'GET /hediye-bakiyem': (_) => {'bakiye': 1000, 'rezerve': 200, 'harcanabilir': 800},
        'GET /hediye-pazari': (_) => {'etkin': true},
      });
      final service = LiveBuanService(await server.client());
      final gifts = (await service.myGifts()).dataOrNull!;
      expect(gifts.items.map((g) => g.status), [GiftStatus.delivered, GiftStatus.shipped]);
      expect(gifts.items.first.code, 'SNM-1');
      expect((gifts.items[1].carrier, gifts.items[1].trackingNo), ('PTT', 'KP1'));
      expect(gifts.nextPage, 2);
      expect((await service.giftBalance()).dataOrNull, 800);
      expect(await service.giftMarketEnabled(), isTrue);
    });

    test('pazar kapalı (503 hediye.kapali) ya da ulaşılamaz → kapalı', () async {
      final server = _FakeServer({
        'GET /hediye-pazari': (_) => const _Status(503, {'title': 'kapalı', 'status': 503, 'kod': 'hediye.kapali'}),
        'GET /hediyeler': (_) => const _Status(503, {'title': 'kapalı', 'status': 503, 'kod': 'hediye.kapali'}),
      });
      final service = LiveBuanService(await server.client());
      expect(await service.giftMarketEnabled(), isFalse);
      expect((await service.market() as Failure).error, isA<MaintenanceException>());
    });

    test('rota: pazar ve Hediyelerim yalnız pazar açıkken', () {
      final backend = ApiConfig.backend;
      addTearDown(() {
        ApiConfig.backend = backend;
        GiftMarketFlag.enabled.value = false;
      });
      ApiConfig.backend = ApiBackend.live;
      GiftMarketFlag.enabled.value = false;
      expect(Routes.isLiveUnavailable(Routes.market), isTrue);
      expect(Routes.isLiveUnavailable(Routes.myGifts), isTrue);
      GiftMarketFlag.enabled.value = true;
      expect(Routes.isLiveUnavailable(Routes.reward('h1')), isFalse);
      expect(Routes.isLiveUnavailable(Routes.myGifts), isFalse);
      expect(Routes.isLiveUnavailable(Routes.league), isFalse, reason: 'lig buan/lig ile canlı');
    });
  });

  group('LiveBuanTasksService', () {
    test('davet: kod, sunucunun bağlantısı ve sayılar; ödül DAVET görevlerinin en yükseği', () async {
      final server = _FakeServer({
        'GET /buan/davet-baglantim': (_) => {
          'kod': 'AYS3K',
          'baglanti': 'https://genclik.bursa.bel.tr/davet/AYS3K',
          'eslesen': 3,
          'tamamlanan': 1,
          'kazanilanPuan': 100,
        },
        'GET /buan/gorevler': (_) => [
          {'kod': 'D1', 'tur': 'DAVET', 'ad': 'Davet', 'grup': 'KAMPANYA', 'tutar': 100},
          {'kod': 'D2', 'tur': 'DAVET', 'ad': 'Hoş geldin', 'grup': 'KAMPANYA', 'tutar': 30},
        ],
      });
      final r = (await LiveBuanTasksService(await server.client()).referral()).dataOrNull!;
      expect(r.code, 'AYS3K');
      expect(r.link, 'https://genclik.bursa.bel.tr/davet/AYS3K');
      expect((r.matched, r.completed, r.earned), (3, 1, 100));
      expect(r.inviterReward, 100);
    });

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
      expect(r.nextSpinAt, DateTime.parse('2026-12-04T00:00:00+03:00').toLocal());
      expect(server.of('GET', '/buan/gorevler'), hasLength(1));
      // Yeniden denemede aynı anahtar: sunucu çevirmeyi ikinci kez yazmaz.
      expect(server.of('POST', '/buan/gorevler/GUNLUK_SANS/tamamla').single.headers['Idempotency-Key'], 'k-1');
    });

    test('şans görevi yoksa NotFound; izle / soru akışlarının ucu yok; mobil kapalıyken adım yok', () async {
      final svc = LiveBuanTasksService(
        await _FakeServer({'GET /buan/gorevler': (_) => <Object>[], 'GET /buan/mobil-durumu': (_) => {'etkin': false}}).client(),
      );
      expect((await svc.spinStatus()).errorOrNull, isA<NotFoundException>());
      expect((await svc.steps()).errorOrNull, isA<UnavailableException>());
      expect((await svc.currentVideo()).errorOrNull, isA<UnavailableException>());
    });
  });

  group('uygulamada tamamlanabilen görevler', () {
    Map<String, dynamic> row(String kod, String tur, String ad, [Map<String, dynamic> extra = const {}]) => {
      'kod': kod,
      'tur': tur,
      'ad': ad,
      'grup': 'GUNLUK',
      'tutar': 100,
      'siklikTuru': 'N_GUNDE_BIR',
      'siklikDegeri': 1,
      ...extra,
    };
    List<Map<String, dynamic>> rows() => [
      // Canlıdaki kurulum: izlenen işler genel beyan olarak açılmış.
      row('01', 'BEYAN', 'Adım At Kazan'),
      row('02', 'BEYAN', 'Uygulama Giriş Yap Buan Kazan'),
      row('03', 'BEYAN', 'Ankete katılarak puan kazanma'),
      row('ADIM_8K', 'ADIM', '8.000 adım', {'otomatik': true, 'adimEsigi': 8000}),
      row('ADIM_ESIKSIZ', 'ADIM', 'Yürü', {'otomatik': true}),
      row('GIRIS', 'UYGULAMA_GIRIS', 'Uygulamaya gir', {'otomatik': true}),
      row('ANKET_1', 'ANKET', 'Anket', {'otomatik': true}),
      row('oyun-adim-oyunu', 'BEYAN', 'Adım oyunu'),
      row('KITAP', 'BEYAN', 'Kütüphanede kitap oku'),
    ];
    Future<List<String>> listed({required Object? mobile}) async {
      final server = _FakeServer({'GET /buan/gorevler': (_) => rows(), if (mobile != null) 'GET /buan/mobil-durumu': (_) => mobile});
      final groups = (await LiveBuanService(await server.client()).tasks()).dataOrNull!;
      return [for (final g in groups) ...g.tasks.map((t) => t.id)];
    }

    test('izlenen işi "Yaptım, bildir" ile beyan ettiren görev listelenmez; mobil açıkken adım ve giriş görünür', () async {
      expect(await listed(mobile: {'etkin': true}), ['ADIM_8K', 'GIRIS', 'ANKET_1', 'oyun-adim-oyunu', 'KITAP']);
    });

    test('beyan görevi yalnız başlığı izlenen işi açıkça anlatıyorsa gizlenir; tek sözcük ("adım", "giriş yap") yetmez', () {
      bool listable(String title) =>
          BuanMappers.listable(BuanTask(id: title, type: BuanTaskType.declare, title: title, points: 10), mobile: true);
      for (final title in [
        'Kariyerde ilk adım: CV atölyesi',
        'Adım Adım Bursa gezisi',
        'Kütüphaneye giriş yap',
        'İlk adım atölyesi',
        'Kariyer yolculuğunda 1. adım',
        '3 adımda CV hazırla',
        'Her adım sayılır: gönüllülük',
        'Tanışma anketi',
        'Uygulama geliştirme kampı',
      ]) {
        expect(listable(title), isTrue, reason: title);
      }
      for (final title in [
        'Adım At Kazan',
        'ADIM AT',
        'Günde 5000 adım',
        '5.000 adım yürü',
        '10 bin adım',
        'Adım sayar ile yürü',
        'Günlük adım hedefini tamamla',
        'Uygulama Giriş Yap Buan Kazan',
        'Uygulamaya giriş yap',
        'Uygulamaya gir, kazan',
        'Uygulamayı aç',
        'Ankete katılarak puan kazanma',
        'Anketi doldur',
        'Memnuniyet anket doldur',
        'Adim at kazan',
      ]) {
        expect(listable(title), isFalse, reason: title);
      }
    });

    test('mobil kapalıyken (ya da durum okunamazsa) adım ve uygulama girişi görevleri gizli', () async {
      expect(await listed(mobile: {'etkin': false}), ['ANKET_1', 'oyun-adim-oyunu', 'KITAP']);
      expect(await listed(mobile: null), ['ANKET_1', 'oyun-adim-oyunu', 'KITAP']);
    });

    test('Keşfet: adım görevi adım ekranına açılır; yalnız beyanla tamamlanan izlenen işler varsa görev bloğu boş', () async {
      final backend = ApiConfig.backend;
      addTearDown(() => ApiConfig.backend = backend);
      ApiConfig.backend = ApiBackend.live;
      Future<HomeFeed> feed(List<Map<String, dynamic>> data, bool mobile) async {
        final server = _FakeServer({
          'GET /tesisler': (_) => page(<Object>[]),
          'GET /buan/gorevler': (_) => data,
          'GET /buan/mobil-durumu': (_) => {'etkin': mobile},
        });
        return ((await LiveHomeService(await server.client()).home()) as Success<HomeFeed>).data;
      }

      final open = await feed(rows(), true);
      expect(open.tasks.map((t) => (t.id, t.link.type)), [('ADIM_8K', 'steps'), ('GIRIS', 'task'), ('ANKET_1', 'task'), ('oyun-adim-oyunu', 'task')]);

      final closed = await feed(rows().take(3).toList(), false);
      expect(closed.tasks, isEmpty);
    });
  });

  group('canlı modda Fırsatlar ve BU\'AN', () {
    late ApiBackend backend;
    setUp(() => backend = ApiConfig.backend);
    tearDown(() => ApiConfig.backend = backend);

    test('Keşfet: yapılabilir görevler (günlük önce) ve önerilen fırsatlar dolar', () async {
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
      expect(feed.tasks.map((t) => (t.icon, t.accent)), [('gift', 'purple'), ('book', 'purple')]);
      expect(feed.deals.map((d) => d.id), ['o1', 'o2']);
      expect(feed.deals.first.badge, '%20');
      expect(feed.deals.first.daysLeft, isNotNull);
      expect(feed.deals[1].daysLeft, isNull, reason: 'süresiz');
      expect(server.of('GET', '/firsatlar').single.queryParameters, {'siralama': 'ONERILEN', 'sayfa': 1, 'boyut': LiveHomeService.dealCount});
      expect(LiveHomeService.liveBlocks, containsAll(['tasks', 'deals']));
    });

    test('sekmeler açık; yalnız ucu olmayan BU\'AN alt ekranları "yakında"', () {
      ApiConfig.backend = ApiBackend.live;
      expect(Routes.liveUnavailableTabs, isEmpty);
      for (final ok in [
        Routes.opportunities,
        Routes.opportunity('o1'),
        Routes.buan,
        Routes.dailySpin,
        Routes.history,
        Routes.task('x'),
        Routes.invite,
        Routes.qrScan,
        Routes.steps,
        Routes.league,
        Routes.badges,
        Routes.watchEarn,
        Routes.quiz,
        Routes.quizFor('bilgi-yarismasi'),
        Routes.photoReport,
        Routes.photoReportFor('cek-kazan'),
        '${Routes.photoReport}?tur=idea',
      ]) {
        expect(Routes.isLiveUnavailable(ok), isFalse, reason: ok);
      }
      // Pazar `hediye-pazari` kapalıyken (GiftMarketFlag, varsayılan) "yakında".
      for (final soon in [Routes.market, Routes.reward('r1')]) {
        expect(Routes.isLiveUnavailable(soon), isTrue, reason: soon);
      }
      expect(Routes.isProtected(Routes.history), isTrue, reason: 'görev geçmişi oturum ister');
      // Hediye pazarı uçları (hediyeler, hediye-bakiyem, hediyelerim) oturum ister: misafir karşılamaya yönlenir.
      for (final gift in [Routes.market, Routes.reward('r1'), Routes.myGifts]) {
        expect(Routes.isProtected(gift), isTrue, reason: gift);
      }
    });
  });

  group('Keşfet görev kartı ikonu ve rengi (BuanMappers.homeLook)', () {
    BuanTask task(String title, [BuanTaskType type = BuanTaskType.declare]) =>
        BuanTask(id: title, type: type, title: title, points: 10);

    test('genel beyan görevinde başlıktan: canlıdaki üç görev tasarımdaki gibi ayrı ikon ve renkte', () {
      expect(BuanMappers.homeLook(task('Adım At Kazan')), ('steps', 'green'));
      expect(BuanMappers.homeLook(task('Ankete katılarak puan kazanma')), ('poll', 'pink'));
      expect(BuanMappers.homeLook(task('Uygulama Giriş Yap Buan Kazan')), ('phone', 'teal'));
      expect(BuanMappers.homeLook(task('İZLE KAZAN')), ('play', 'teal'), reason: 'Türkçe büyük İ');
      expect(BuanMappers.homeLook(task('Cevapla Kazan')), ('question', 'pink'));
      expect(BuanMappers.homeLook(task('Etkinliğe katıl')), ('calendar', 'yellow'));
      expect(BuanMappers.homeLook(task('Gece koşusu')), ('sparkle', 'teal'), reason: 'tanınmayan görev');
    });

    test('türü belli görevde türden, başlıktan değil', () {
      expect(BuanMappers.homeLook(task('Günlük hedef', BuanTaskType.steps)), ('steps', 'green'));
      expect(BuanMappers.homeLook(task('Günlük Şans', BuanTaskType.spin)), ('gift', 'purple'));
      expect(BuanMappers.homeLook(task('Kazan', BuanTaskType.survey)), ('poll', 'pink'));
      expect(BuanMappers.homeLook(task('Kazan', BuanTaskType.invite)), ('invite', 'yellow'));
      expect(BuanMappers.homeLook(task('Adım at', BuanTaskType.attend)), ('calendar', 'yellow'));
    });

    test('her ikon Keşfet ikonlarında çizilir, her renk kartın tanıdığı renklerden', () {
      final titles = ['Adım', 'İzle', 'Anket', 'Cevapla', 'Giriş yap', 'Davet', 'Şans', 'Gönüllü', 'QR', 'Fotoğraf', 'Kitap',
        'Etkinlik', 'Gece koşusu'];
      final looks = {
        for (final type in BuanTaskType.values) BuanMappers.homeLook(task('', type)),
        for (final title in titles) BuanMappers.homeLook(task(title)),
      };
      for (final (icon, accent) in looks) {
        expect(icon == 'sparkle' || HomeIcons.of(icon) != AppIcons.sparkle, isTrue, reason: icon);
        expect(['green', 'teal', 'pink', 'purple', 'yellow'], contains(accent), reason: icon);
      }
      expect(looks.map((l) => l.$1).toSet(), hasLength(greaterThanOrEqualTo(12)), reason: 'görevler ayırt edilir');
    });

    test('BU\'AN Kazan karosu: beyan görevinde başlıktan, tanınmazsa ✓; türü belli görevde tür ikonu', () {
      expect(BuanIcons.of(task('Adım At Kazan')), BuanIcons.step);
      expect(BuanIcons.of(task('Ankete katılarak puan kazanma')), AppIcons.poll);
      expect(BuanIcons.of(task('Uygulama Giriş Yap Buan Kazan')), AppIcons.phone);
      expect(BuanIcons.of(task('Günlük Şans')), BuanIcons.wheel);
      expect(BuanIcons.of(task('Gece koşusu')), AppIcons.check);
      const quiz = BuanTask(id: 'oyun-bursa-bilgi', type: BuanTaskType.declare, title: 'Adım adım Bursa', points: 20);
      expect(BuanMappers.homeLook(quiz), ('game', 'yellow'), reason: 'oyun puanı görevi, başlıktan önce');
      expect(BuanIcons.of(quiz), BuanIcons.game);
      expect(BuanIcons.of(task('Adım', BuanTaskType.invite)), BuanIcons.invite);
      for (final type in BuanTaskType.values) {
        if (type != BuanTaskType.declare && type != BuanTaskType.unknown) {
          expect(BuanIcons.of(task('Adım At', type)), BuanIcons.task(type), reason: '$type');
        }
      }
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
