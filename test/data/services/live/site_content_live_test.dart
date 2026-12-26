import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/page_slider.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_content_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_support_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/site_content_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<LiveContentService> service(_FakeServer s, {String lang = 'tr'}) async => LiveContentService(await s.client(), language: () => lang);

  group('LiveContentService', () {
    test('sss: kategori sorguda; soru ya da cevabı boş satır düşer', () async {
      final server = _FakeServer({
        'GET /icerik/sss': (_) => [
              {'id': 's1', 'soru': 'Havuza bone gerekir mi?', 'cevap': '<p>Evet, <strong>zorunlu</strong>.</p>', 'kategori': 'HAVUZ'},
              {'id': 's2', 'soru': '', 'cevap': 'x', 'kategori': 'HAVUZ'},
            ],
      });
      final r = (await (await service(server)).faq(category: FaqCategory.pool)).dataOrNull!;
      expect(r.map((f) => (f.id, f.question)), [('s1', 'Havuza bone gerekir mi?')]);
      expect(r.single.answer, contains('<strong>'));
      expect(server.of('GET', '/icerik/sss').single.queryParameters, {'kategori': 'HAVUZ'});
      expect(r.single.category, 'HAVUZ', reason: 'kategori kodu soruyla taşınır (SSS sayfasında başlık)');
    });

    test('sss kategorileri: bilinmeyen kod listelenir, adı boş/kodu boş/tekrar eden düşer, sira ile dizilir', () async {
      final server = _FakeServer({
        'GET /icerik/sss/kategoriler': (_) => [
              {'kod': 'HAVUZ', 'ad': 'Havuz', 'sira': 3},
              {'kod': 'KAMP', 'ad': 'Yaz kampı', 'sira': 1},
              {'kod': 'TENIS', 'ad': '  ', 'sira': 0},
              {'kod': '', 'ad': 'Kodsuz', 'sira': 0},
              {'kod': 'GENEL', 'ad': 'Genel', 'sira': 3},
              {'kod': 'HAVUZ', 'ad': 'Havuz 2', 'sira': 9},
              {'kod': 'ODEME', 'ad': 'Ödeme'},
            ],
      });
      final r = (await (await service(server)).faqCategories()).dataOrNull!;
      expect(r.map((c) => (c.code, c.name, c.order)), [
        ('ODEME', 'Ödeme', 0),
        ('KAMP', 'Yaz kampı', 1),
        ('HAVUZ', 'Havuz', 3),
        ('GENEL', 'Genel', 3),
      ], reason: 'sira eşitse gelen sıra korunur; sirasız 0');
      expect(server.of('GET', '/icerik/sss/kategoriler').single.queryParameters, isEmpty, reason: 'dil Accept-Language + önbellek anahtarında');
    });

    test('sss kategorileri: uç yoksa (404) Failure; depo boş listeye döner (düz liste, hata yok)', () async {
      final server = _FakeServer({});
      final live = await service(server);
      expect(await live.faqCategories(), isA<Failure<List<FaqCategoryInfo>>>());
      SharedPreferences.setMockInitialValues({});
      final repo = ContentRepositoryImpl(live, await CacheStore.create());
      expect(await repo.faqCategories(), isEmpty);
    });

    test('sss kategorileri: mapper düz dizi ve zarflı dizi okur, bozuk sira 0', () {
      expect(SiteContentMappers.faqCategories(const <Object>[]), isEmpty);
      expect(SiteContentMappers.faqCategories({
        'items': [
          {'kod': 'X', 'ad': 'İkinci', 'sira': 'b'},
          {'kod': 'Y', 'ad': 'Birinci', 'sira': -1},
        ],
      }).map((c) => c.code), ['Y', 'X']);
    });

    test('popup: ekran key\'i + platform MOBIL; alanlar eşlenir, mobil görsel tercih edilir', () async {
      final server = _FakeServer({
        'GET /icerik/popuplar': (_) => [
              {
                'id': 'p1',
                'baslik': 'Kış kayıtları',
                'metin': '<p>Açıldı</p>',
                'gorsel': '/api/v1/medya/m1/icerik?boy=1600',
                'gorselMobil': '/api/v1/medya/m1/icerik?boy=800',
                'alt': 'Afiş',
                'dugmeMetni': 'İncele',
                'baglanti': '/etkinlikler',
                'ikinciDugmeMetni': 'Sonra',
                'ikinciBaglanti': 'javascript:alert(1)',
                'bicim': 'ALT_KART',
                'kitle': 'UYE',
                'tetikleyici': 'GECIKME',
                'tetikDegeri': 5,
                'siklik': 'KAPATINCA_N_GUN',
                'siklikGun': 7,
              },
            ],
      });
      final p = (await (await service(server)).popups('anasayfa')).dataOrNull!.single;
      expect(server.of('GET', '/icerik/popuplar').single.queryParameters, {'yol': 'ekran:anasayfa', 'platform': 'MOBIL'});
      expect((p.format, p.audience, p.trigger, p.triggerValue, p.frequency, p.frequencyDays),
          (PopupFormat.bottomCard, PopupAudience.member, PopupTrigger.delay, 5, PopupFrequency.hideDaysAfterClose, 7));
      expect(p.imageUrl, endsWith('boy=800'));
      expect(p.primaryLink, const AppLink(type: 'events'));
      expect(p.secondaryLink, isNull, reason: 'güvensiz bağlantı düşer');
    });

    test('banner: yol=/; metinsiz şerit ve görselsiz görsel banner düşer', () async {
      final server = _FakeServer({
        'GET /icerik/bannerlar': (_) => [
              {'bannerId': 'b1', 'tur': 'UST_SERIT', 'metin': 'Bakım duyurusu', 'baglanti': '/duyurular/bakim', 'kapatilabilirMi': true, 'siraNo': 1},
              {'bannerId': 'b2', 'tur': 'UST_SERIT', 'metin': ' ', 'siraNo': 2},
              {'bannerId': 'b3', 'tur': 'GORSEL', 'gorsel': '/api/v1/medya/g/icerik', 'alt': 'Kamp', 'kapatilabilirMi': false, 'siraNo': 3},
              {'bannerId': 'b4', 'tur': 'GORSEL', 'siraNo': 4},
            ],
      });
      final r = (await (await service(server)).banners()).dataOrNull!;
      expect(r.map((b) => (b.id, b.kind)), [('b1', SiteBannerKind.strip), ('b3', SiteBannerKind.image)]);
      expect(r.first.link, const AppLink(type: 'content', id: 'bakim'));
      expect(r.first.dismissible, isTrue);
      expect(server.of('GET', '/icerik/bannerlar').single.queryParameters, {'yol': '/'});
    });

    test('banner kaydirma/kayanYazi: KAYAR · SABIT · GIZLENIR; bilinmeyen/eksik KAYAR; görsel bannerda hep KAYAR, kaymaz', () async {
      final server = _FakeServer({
        'GET /icerik/bannerlar': (_) => [
              {'bannerId': 's1', 'tur': 'UST_SERIT', 'metin': 'Bir', 'kaydirma': 'SABIT', 'kayanYazi': true},
              {'bannerId': 's2', 'tur': 'UST_SERIT', 'metin': 'İki', 'kaydirma': 'gizlenir'},
              {'bannerId': 's3', 'tur': 'UST_SERIT', 'metin': 'Üç', 'kaydirma': 'YENI_DEGER', 'kayanYazi': 'true'},
              {'bannerId': 's4', 'tur': 'UST_SERIT', 'metin': 'Dört'},
              {'bannerId': 'g1', 'tur': 'GORSEL', 'gorsel': '/api/v1/medya/g/icerik', 'alt': 'Kamp', 'kaydirma': 'SABIT', 'kayanYazi': true},
            ],
      });
      final r = (await (await service(server)).banners()).dataOrNull!;
      expect(r.map((b) => (b.id, b.scroll, b.marquee)), [
        ('s1', SiteBannerScroll.fixed, true),
        ('s2', SiteBannerScroll.hides, false),
        ('s3', SiteBannerScroll.scrolls, false),
        ('s4', SiteBannerScroll.scrolls, false),
        ('g1', SiteBannerScroll.scrolls, false),
      ]);
    });

    test('haberler / duyurular sayfalı, kategori süzgeci; kategoriler türe göre', () async {
      final server = _FakeServer({
        'GET /icerik/haberler': (_) => [
              {'id': 'h1', 'baslik': 'Kamp açıldı', 'slug': 'kamp-acildi', 'ozet': 'Özet', 'yayinTarihi': '2026-12-01T09:00:00Z', 'oneCikan': true},
              {'id': 'h2', 'baslik': 'Slugsız', 'slug': ''},
            ],
        'GET /icerik/duyurular': (_) => <Object>[],
        'GET /icerik/kategoriler': (_) => [
              {'kategoriId': 'k1', 'ad': 'Spor', 'slug': 'spor', 'tip': 'HABER'},
              {'kategoriId': 'k2', 'ad': 'Genel', 'slug': 'genel', 'tip': null},
              {'kategoriId': 'k3', 'ad': 'Bakım', 'slug': 'bakim', 'tip': 'DUYURU'},
            ],
      });
      final s = await service(server);
      final news = (await s.news(category: 'spor', offset: 20)).dataOrNull!;
      expect(news.single.slug, 'kamp-acildi');
      expect(news.single.featured, isTrue);
      expect(server.of('GET', '/icerik/haberler').single.queryParameters, {'limit': 20, 'atla': 20, 'kategori': 'spor'});
      expect((await s.news(kind: NewsKind.announcement)).dataOrNull, isEmpty);
      final cats = (await s.newsCategories(NewsKind.news)).dataOrNull!;
      expect(cats.map((c) => c.slug), ['spor', 'genel']);
      expect(server.of('GET', '/icerik/kategoriler').single.queryParameters, {'tip': 'HABER'});
    });

    test('yazısız slayt: boş ya da eksik alanlar; gorselHedef yalnız yazısızda; ne başlık ne görsel varsa düşer', () {
      PageSlide? slide(Map<String, dynamic> j) => SiteContentMappers.slide(j);
      const target = {'tur': 'LISTE', 'deger': '/havuzlar'};
      for (final empty in [<String, dynamic>{}, {'baslik': null, 'ustBaslik': '', 'metin': ' ', 'sekme': null, 'alt': null}]) {
        final s = slide({...empty, 'gorsel': 'm1', 'gorselHedef': target})!;
        expect((s.imageOnly, s.title, s.name, s.imageAlt), (true, '', '', null));
        expect(s.imageTarget, (address: '/havuzlar', link: const AppLink(type: 'pools')));
      }
      expect(slide({'gorsel': 'm1', 'gorselHedef': null})!.imageTarget, isNull);
      expect(slide({'gorsel': 'm1', 'gorselHedef': {'tur': 'DIS', 'deger': 'http://x.example'}})!.imageTarget, isNull);
      expect(slide({'gorsel': 'm1', 'gorselHedef': {'tur': 'UYELIK'}})!.imageTarget, (address: '/kayit', link: const AppLink(type: 'register')));
      expect(slide({'gorsel': 'm1', 'gorselHedef': {'tur': 'LISTE', 'deger': '/'}})!.imageTarget!.link, const AppLink(type: 'home'));
      final titled = slide({'baslik': 'Yazılı', 'gorsel': 'm1', 'gorselHedef': target})!;
      expect((titled.imageOnly, titled.imageTarget), (false, null));
      expect(slide({'gorsel': 'm1', 'metin': 'Metin'})!.imageOnly, isFalse);
      expect(slide({'metin': 'başlıksız ve görselsiz'}), isNull);
      expect(slide({'gorsel': 'm1', 'aktif': false}), isNull);
    });

    test('popup ve banner: yalnız görsel; bağlantının adresi taşınır', () {
      final p = SiteContentMappers.popup({'id': 'p', 'baslik': null, 'metin': '<p></p>', 'alt': null, 'gorsel': '/api/v1/medya/g/icerik', 'baglanti': '/havuzlar', 'bicim': 'GORSEL'});
      expect((p.title, p.html, p.imageAlt, p.primaryAddress), (null, null, null, '/havuzlar'));
      final b = SiteContentMappers.banner({'bannerId': 'b', 'tur': 'GORSEL', 'gorsel': '/api/v1/medya/g/icerik', 'baglanti': '/havuzlar'})!;
      expect((b.imageAlt, b.text, b.linkAddress), (null, null, '/havuzlar'));
      expect(SiteContentMappers.popup({'id': 'p', 'baglanti': 'javascript:alert(1)'}).primaryAddress, isNull);
    });

    test('sayfa üstü slider: yol + platform MOBIL; slayt alanları; 204, slaytsız ve hata', () async {
      final server = _FakeServer({
        'GET /icerik/slider': (_) => {
              'slaytlar': [
                {
                  'sekme': 'Havuzlar',
                  'ustBaslik': 'Yaz dönemi',
                  'baslik': 'Kayıtlar açık',
                  'metin': 'Seansını seç, **yerini ayırt**.',
                  'gorsel': 'm1',
                  'gorselMobil': null,
                  'alt': 'Havuz',
                  'ton': 2,
                  'butonlar': [
                    {'metin': 'Havuzları gör', 'hedef': {'tur': 'LISTE', 'deger': '/havuzlar'}},
                    {'metin': '', 'hedef': {'tur': 'LISTE', 'deger': '/tesisler'}},
                  ],
                },
                {'baslik': ''},
                {'baslik': 'Görselsiz', 'ton': 9, 'gorsel': 'm1', 'gorselMobil': 'm2'},
              ],
              'otomatikGecisSn': 9,
              'gorunum': 'yeni-gorunum',
            },
      });
      final r = (await (await service(server)).pageSlider('/havuzlar')).dataOrNull!;
      expect(server.of('GET', '/icerik/slider').single.queryParameters, {'yol': '/havuzlar', 'platform': 'MOBIL'});
      expect((r.slides.length, r.interval, r.campaign), (2, const Duration(seconds: 9), false));
      final s = r.slides.first;
      expect((s.title, s.kicker, s.tone, s.imageAlt), ('Kayıtlar açık', 'Yaz dönemi', 2, 'Havuz'));
      expect(s.imageUrl, endsWith('/medya/m1/icerik?boy=800'));
      expect(s.body, [(text: 'Seansını seç, ', strong: false), (text: 'yerini ayırt', strong: true), (text: '.', strong: false)]);
      expect(s.actions.single.link.type, 'pools');
      expect(r.slides.last.tone, 1, reason: 'bilinmeyen ton');
      expect(r.slides.last.imageUrl, endsWith('/medya/m2/icerik?boy=800'), reason: 'mobil görsel önce');

      expect((s.tab, s.imageOnly, s.ownMobileImage), ('Havuzlar', false, false));
      expect(r.slides.last.ownMobileImage, isTrue);

      expect(SiteContentMappers.pageSlider(null), isNull, reason: '204');
      expect(SiteContentMappers.pageSlider({'slaytlar': <Object>[]}), isNull);
      expect((await (await service(_FakeServer({}))).pageSlider('/havuzlar')).dataOrNull, isNull);
    });

    test('içerik sayfası: gövde, kapak, galeri medya adresleri', () async {
      final server = _FakeServer({
        'GET /icerik/sayfa/kamp-acildi': (_) => {
              'baslik': 'Kamp açıldı',
              'ozet': 'Özet',
              'icerik': '<p>Gövde</p>',
              'kapakGorsel': '/api/v1/medya/c/icerik',
              'kapakAlt': 'Kapak',
              'gorseller': [
                {'medyaId': 'g1', 'alt': 'Bir'},
                {'medyaId': '', 'alt': 'Boş'},
              ],
            },
      });
      final page = (await (await service(server)).page('kamp-acildi')).dataOrNull!;
      expect((page.title, page.html, page.coverAlt), ('Kamp açıldı', '<p>Gövde</p>', 'Kapak'));
      expect(page.gallery.single, endsWith('/medya/g1/icerik'));
    });

    test('diller: etkin kodlar küçük harf; uç düşerse boş küme (seçici varsayılanda kalır)', () async {
      final server = _FakeServer({
        'GET /diller': (_) => [
              {'kod': 'TR', 'ad': 'Türkçe'},
              {'kod': 'en', 'ad': 'English'},
            ],
      });
      expect((await (await service(server)).activeLanguages()).dataOrNull, {'tr', 'en'});
      expect(server.of('GET', '/diller').single.queryParameters, {'aktifMi': true});
      final r = await (await service(_FakeServer({}))).activeLanguages();
      expect(r, isA<Success<Set<String>>>());
      expect(r.dataOrNull, isEmpty);
    });
  });

  test('LiveSupportService.faq: icerik/sss?kategori=GENEL (boş da olsa eski CMS bloğuna düşmez)', () async {
    final server = _FakeServer({
      'GET /icerik/sss': (_) => [
            {'id': 'g1', 'soru': 'Üyelik ücretli mi?', 'cevap': '<p>Hayır.</p>', 'kategori': 'GENEL'},
          ],
    });
    final faq = (await LiveSupportService(await server.client()).faq()).dataOrNull!;
    expect(faq.single.question, 'Üyelik ücretli mi?');
    expect(server.of('GET', '/icerik/sss').single.queryParameters, {'kategori': 'GENEL'});
    final empty = _FakeServer({'GET /icerik/sss': (_) => <Object>[]});
    expect((await LiveSupportService(await empty.client()).faq()).dataOrNull, isEmpty);
    expect(empty.calls.map((c) => c.path), ['/icerik/sss']);
  });
}

/// Yol → yanıt eşlemeli sahte canlı sunucu (zarfsız). Eşleşme yoksa 404 ProblemDetails.
class _FakeServer {
  _FakeServer(this.routes);

  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final handler = routes['${o.method} ${o.path}'];
          if (handler == null) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'}),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
          }
          h.resolve(Response(requestOptions: o, statusCode: 200, data: handler(o)));
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}
