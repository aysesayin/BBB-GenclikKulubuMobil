import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/map/map_pin.dart';
import 'package:bbb_genclik_kulubu_app/data/models/places/place.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart' show Gender;
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_map_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_place_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Object? fixture(String name) => jsonDecode(File('assets/live_fixtures/content/$name.json').readAsStringSync());
Map<String, dynamic> fixtureMap(String name) => (fixture(name) as Map).cast<String, dynamic>();
List<Map<String, dynamic>> fixtureList(String name) => [for (final e in fixture(name) as List) (e as Map).cast<String, dynamic>()];
List<Map<String, dynamic>> programs() => [for (final e in fixtureMap('programlar')['kayitlar'] as List) (e as Map).cast<String, dynamic>()];

/// Sahte canlı sunucu: yol → gövde. İstekleri kaydeder (path + query + header doğrulaması için).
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
          final route = routes['${o.method} ${o.path}'];
          if (route == null) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'}),
              ),
            );
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: route(o)), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  RequestOptions call(String path) => calls.firstWhere((c) => c.path == path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ContentMappers', () {
    test('ProgramOzetDto → EventItem (tarih+saat, kategori id, kontenjan, bekleme)', () {
      final list = programs();
      final cats = {for (final c in fixtureList('kategoriler').where(ContentMappers.isEventCategory)) c['ad'] as String: c['id'] as String};
      final hike = ContentMappers.eventItem(list[0], categoryIds: cats);
      expect(hike.id, '0193a000-0000-7000-8000-000000000001');
      expect(hike.categoryId, '01a216ae-dbbf-7d49-801f-c91bffac4049');
      expect(hike.categoryLabel, 'Doğa Yürüyüşü');
      expect(hike.startsAt, DateTime(2026, 10, 18, 8, 30));
      expect(hike.endsAt, DateTime(2026, 10, 18, 14));
      expect(hike.placeName, 'Sarıalan Buluşma Noktası');
      expect((hike.capacity, hike.attendeeCount), (50, 34));
      expect(hike.checkInBuan, 300);
      expect(hike.icon, 'mountain');
      expect(hike.tags, ['Ücretsiz']);
      expect(hike.isFree, isTrue);
      expect(hike.waitlistOpen, isFalse);

      final robot = ContentMappers.eventItem(list[1], categoryIds: cats);
      expect(robot.isFull, isTrue);
      expect(robot.waitlistOpen, isTrue);
      expect(robot.tags, ['DOLU']);
      expect(robot.isFree, isFalse);
      expect(robot.checkInBuan, isNull);
    });

    test('ProgramDetayDto → EventDetail', () {
      final d = ContentMappers.eventDetail(fixtureMap('program_detay'));
      expect(d.title, 'Uludağ Doğa Yürüyüşü');
      expect(d.price, 120.5);
      expect(d.priceNote, contains('50'));
      expect((d.ageMin, d.ageMax), (16, 30));
      expect(d.placeNote, 'Teleferik Sarıalan istasyonu çıkışı');
      expect(d.placeId, 'sarialan');
      expect(d.program, 'Sarıalan–Kirazlıyayla parkuru, 12 km.');
      expect(d.waitlistOpen, isTrue);
      expect(d.applicationStatus, 'none');
      expect(d.attendees, isEmpty);
      expect(d.quota, isNull);
      expect(d.coverUrl, isNull);
      expect(d.applyDeadline, isNull, reason: 'DTO\'da son başvuru tarihi yok');
      expect(d.sessionSale, isFalse);
    });

    test('kayitModeli: SEANS (kort kiralama) → sessionSale; adres adı yanıtının detay sarmalı açılır', () {
      final base = fixtureMap('program_detay');
      expect(ContentMappers.eventDetail({...base, 'kayitModeli': 'SEANS'}).sessionSale, isTrue);
      expect(ContentMappers.eventDetail({...base, 'kayitModeli': 'DONEMLIK'}).sessionSale, isFalse);
      expect(ContentMappers.eventDetail({...base, 'satisUfkuGun': 30}).saleHorizonDays, 30);
      expect(ContentMappers.eventDetail({...base, 'satisUfkuGun': null}).saleHorizonDays, isNull);
      final bySlug = ContentMappers.programBySlug({'guncelSlug': 'x', 'redirectMi': false, 'detay': base});
      expect(ContentMappers.eventDetail(bySlug).title, 'Uludağ Doğa Yürüyüşü');
      expect(ContentMappers.programBySlug(base), same(base), reason: 'düz detay dönen eski sunucu');
    });

    test('seansDuzeni (SeansDuzeniOzetiDto) → sessionPattern: TimeOnly kısalır, BAY / BAYAN / KARMA; yoksa boş', () {
      final base = fixtureMap('program_detay');
      final d = ContentMappers.eventDetail({
        ...base,
        'kayitModeli': 'SEANS',
        'seansDuzeni': [
          {'gunler': [6, 7], 'baslangicSaati': '10:00:00', 'bitisSaati': '11:00:00', 'cinsiyet': 'BAYAN'},
          {'gunler': [1], 'baslangicSaati': '08:00:00', 'bitisSaati': '09:00:00', 'cinsiyet': 'BAY'},
          {'gunler': [2], 'baslangicSaati': '12:00', 'bitisSaati': '13:00', 'cinsiyet': 'KARMA'},
        ],
      });
      expect(d.sessionPattern.map((s) => (s.days.join(','), s.start, s.end, s.gender)), [
        ('6,7', '10:00', '11:00', Gender.female),
        ('1', '08:00', '09:00', Gender.male),
        ('2', '12:00', '13:00', Gender.mixed),
      ]);
      expect(ContentMappers.eventDetail(base).sessionPattern, isEmpty);
    });

    test('kayitAlinabilirMi: false → closed (uydurma son başvuru tarihi yok); başvurulmuşsa / bayrak yoksa korunur', () {
      final base = fixtureMap('program_detay');
      final closed = ContentMappers.eventDetail({...base, 'kayitAlinabilirMi': false});
      expect(closed.applicationStatus, 'closed');
      expect(closed.applyDeadline, isNull, reason: '"son başvuru" satırı uydurma tarihle görünmez');
      expect(closed.hasApplied || closed.isWaitlisted, isFalse);
      final applied = ContentMappers.eventDetail({...base, 'kayitAlinabilirMi': false, 'basvuruDurumu': 'ONAYLANDI'});
      expect(applied.applicationStatus, 'applied');
      final noFlag = ContentMappers.eventDetail({...base}..remove('kayitAlinabilirMi'));
      expect(noFlag.applicationStatus, 'none');
      expect(noFlag.applyDeadline, isNull);
    });

    test('başlangıç tarihi yoksa bugün, saatsiz (hemen "bitti" sayılmaz)', () {
      final d = ContentMappers.eventDetail({...fixtureMap('program_detay')}..remove('baslangicTarihi'));
      final n = DateTime.now();
      expect(d.startsAt, DateTime(n.year, n.month, n.day));
    });

    test('kapak: kapakMedyaId, yoksa vitrindeki ilk kullanılabilir görsel (YouTube hariç) → herkese açık medya adresi', () {
      final base = fixtureMap('program_detay');
      expect(
        ContentMappers.eventDetail({...base, 'kapakMedyaId': 'm-kapak'}).coverUrl,
        '${ApiConfig.liveBaseUrl}/medya/m-kapak/icerik',
      );
      final vitrin = {
        ...base,
        'medya': [
          {'tip': 'YOUTUBE', 'medyaId': null, 'youtubeVideoKimligi': 'abc', 'kullanilabilirMi': true},
          {'tip': 'GORSEL', 'medyaId': 'm-gizli', 'kullanilabilirMi': false},
          {'tip': 'GORSEL', 'medyaId': 'm-2', 'kullanilabilirMi': true},
        ],
      };
      expect(ContentMappers.eventDetail(vitrin).coverUrl, '${ApiConfig.liveBaseUrl}/medya/m-2/icerik');
    });

    test('overlaps: tarih aralığı süzgeci', () {
      final p = programs()[2]; // 24–26 Kasım
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 26), DateTime(2026, 11, 30)), isTrue);
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 27), DateTime(2026, 11, 30)), isFalse);
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 1), DateTime(2026, 11, 24)), isTrue);
    });
  });

  group('PlaceMappers / HomeContentMappers', () {
    test('TesisDetayDto → PlaceDetail (slug kimlik, hizmetler → amenities, galeri)', () {
      final p = PlaceMappers.detail(fixtureMap('tesis_detay'));
      expect(p.id, 'fethiye-spor-kompleksi');
      expect(p.kind, 'facility');
      expect(p.categoryLabel, 'Yüzme · Tenis');
      expect(p.amenities, ['Kapalı Havuz', 'Tenis Kortu']);
      expect(p.gallery.length, 2);
      expect(p.gallery.first.url, startsWith('https://'));
      // Web `guvenliGorsel`: https ya da site içi göreli yol (site adresine tamamlanır); diğerleri gösterilmez.
      final mixed = PlaceMappers.detail({
        ...fixtureMap('tesis_detay'),
        'gorseller': ['/api/v1/medya/m1/icerik', 'http://eski.example/x.jpg', '//cdn.example/y.jpg', 'javascript:alert(1)'],
      });
      expect(mixed.gallery.map((g) => g.url), ['${ApiConfig.liveSiteUrl}/api/v1/medya/m1/icerik']);
      expect((p.lat, p.lng), (40.2129, 28.9861));
      expect(p.checkInEnabled, isTrue);
      expect(p.hours, isEmpty);
    });

    test('anasayfa blokları → banner (slider/duyuru/haber/öne çıkan tesis/cta; HTML ve aktif kurslar atlanır)', () {
      final b = HomeContentMappers.bannersFromPage(fixtureMap('anasayfa'));
      expect(b.length, 1, reason: 'AKTIF_KURSLAR karusele girmez; kurslar hikâyelerde');
      expect(b[0].kicker, 'DUYURU');
      expect(b[0].title, 'Gençlik Kampı kayıtları açıldı');
      expect(b[0].ctaLabel, 'Yerini ayırt');
      // `/sayfa/genclik-kampi`: CMS sayfası uygulama içi içerik sayfasında (`icerik/sayfa/{slug}`)
      expect(b[0].link, const AppLink(type: 'content', id: 'genclik-kampi'));

      // Canlı `ONE_CIKAN_TESISLER` öğesi (15 Ara 2026): `ozet` adres, `gorsel` site içi medya yolu.
      final tesis = HomeContentMappers.bannersFromPage({
        'bloklar': [
          {
            'tip': 'ONE_CIKAN_TESISLER',
            'baslik': 'Öne çıkan tesis',
            'ogeler': [
              {
                'id': 't1',
                'baslik': 'Görükle Gençlik Merkezi',
                'ozet': 'Görükle, Üçoluk Cd., 16285 Ni\u0307lüfer/Bursa',
                'gorsel': '/api/v1/medya/m1/icerik?boy=800',
                'baglanti': '/tesisler/gorukle-genclik-merkezi',
              },
              {
                'id': 't2',
                'baslik': 'Atıcılar Okçuluk Tesisi',
                'ozet': 'Veysel Karani, sevgi caddesi No:1, 16270 Osmangazi\u0307/Bursa',
                'gorsel': 'http://eski.example/x.jpg',
                'baglanti': '/tesisler/aticilar-okculuk-tesisi',
              },
            ],
          },
        ],
      });
      final (merkez, okculuk) = (tesis[0], tesis[1]);
      expect(merkez.link, const AppLink(type: 'place', id: 'gorukle-genclik-merkezi'));
      expect((merkez.kicker, merkez.tone, merkez.icon), ('Gençlik Merkezi', 'opportunity', 'building'),
          reason: 'blok başlığı değil tesisin türü; gençlik merkezi sitedeki kulüp zemininde');
      expect((okculuk.kicker, okculuk.tone, okculuk.icon), ('Spor Tesisi', 'spin', 'target'));
      expect(tesis.map((b) => b.scene), everyElement(isNull), reason: 'tesis kartı sahne değil fotoğraf gösterir');
      final havuz = HomeContentMappers.facility(const {'id': 't3', 'baslik': 'Atatürk Kapalı Yüzme Havuzu'});
      expect((havuz.kicker, havuz.tone, havuz.icon), ('Spor Tesisi', 'event', 'pool'), reason: 'havuz sitedeki havuz zemininde');
      expect(tesis.map((b) => b.ctaLabel), everyElement(HomeContentMappers.facilityCta), reason: 'adres CTA olmaz');
      expect(tesis.map((b) => b.place), ['Nilüfer', 'Osmangazi'], reason: 'adresten ilçe; U+0307 temizlenir');
      expect(merkez.image, '${ApiConfig.liveSiteUrl}/api/v1/medya/m1/icerik?boy=800');
      expect(okculuk.image, isNull, reason: 'https olmayan görsel gösterilmez; kart çizimle düşer');
    });

    test('tesis adresinden ilçe ve adından rozet ikonu', () {
      expect(HomeContentMappers.district('75. Yıl Mh. Ermantaş Cd. No:23 Yıldırım / Bursa'), 'Yıldırım');
      expect(HomeContentMappers.district('Fethiye, Fuar Sk No:172, 16140 Nilüfer/Bursa'), 'Nilüfer',
          reason: 'mahalle adı ilçe sayılmaz');
      expect(HomeContentMappers.district('Nilüfer Cd. No:5, 16400 İnegöl/Bursa'), 'İnegöl', reason: 'sondaki ilçe');
      expect(HomeContentMappers.district('GEMLİK / BURSA'), 'Gemlik');
      expect(HomeContentMappers.district('Ankara'), isNull);
      expect(HomeContentMappers.district(''), isNull);
      expect(HomeContentMappers.facilityIcon('Fethiye Spor Tesisleri'), 'ball');
      expect(HomeContentMappers.facilityIcon('Atatürk Yüzme Havuzu'), 'pool');
      expect(HomeContentMappers.facilityIcon('Acemler Tenis Kortları'), 'tennis');
    });

    test('Yakınındaki Yerler çizimi: adından, sonra kategorisinden (Gençlik + Spor ayrı), sonra branşından', () {
      Map<String, Object?> tesis(String ad, List<String> cats, [List<String> branslar = const []]) => {
        'ad': ad,
        'kategoriler': [for (final c in cats) {'slug': c, 'ad': c}],
        'branslar': branslar,
      };
      expect(PlaceMappers.homeKind({'ad': 'Atıcılar Okçuluk Tesisi'}), 'target');
      expect(PlaceMappers.homeKind({'ad': 'Aşık Veysel Gençlik Merkezi'}), 'building');
      expect(PlaceMappers.homeKind(tesis('Millet Gençlik ve Spor Merkezi', ['genclik', 'spor'], ['Güreş'])), 'complex');
      expect(PlaceMappers.homeKind(tesis('Yenibağlar Gençlik Ve Spor Merkezi', ['genclik'])), 'complex');
      expect(PlaceMappers.homeKind(tesis('Orhaneli Göynükbelen Kampı', ['genclik'], ['Kamp'])), 'camp');
      expect(PlaceMappers.homeKind(tesis('Hüdavendigar Spor Tesisleri', ['spor'], ['Kort Tenisi', 'Tenis'])), 'tennis');
      expect(PlaceMappers.homeKind(tesis('Şahin Başol Spor Kompleksi', ['spor'], ['Basketbol', 'Yüzme'])), 'pool');
      expect(PlaceMappers.homeKind(tesis('Vakıf Bera Spor Tesisleri', ['spor'], ['Güreş', 'Kamp'])), 'ball');
      expect(PlaceMappers.homeKind(tesis('Bursa Şehir Tiyatrosu', ['tiyatro'])), 'theatre');
      expect(
        PlaceMappers.homeKind({
          'ad': 'Acemler BUSKİ Spor Tesisleri',
          'kategoriler': [
            {'slug': 'spor', 'ad': 'Spor'},
          ],
        }),
        'ball',
      );
    });

    test('SLIDER slaytları (sitedeki hero) → etiketli, CTA\'lı, tonlu banner; üyelik butonu yalnız misafirde', () {
      Map<String, Object?> slide(String sekme, String baslik, String sahne, int ton, List<Map<String, Object?>> butonlar) => {
        'sekme': sekme,
        'ustBaslik': '${sekme.toUpperCase()} · UZUN ÜST BAŞLIK',
        'baslik': baslik,
        'metin': 'Gövde metni **vurgulu**.',
        'sahne': sahne,
        'ton': ton,
        'aktif': true,
        'butonlar': butonlar,
      };
      const uyelik = {'hedef': {'tur': 'UYELIK'}, 'metin': 'Hemen Üye Ol'};
      Map<String, Object?> liste(String deger, String metin) => {'hedef': {'tur': 'LISTE', 'deger': deger}, 'metin': metin};
      // Canlı `icerik/anasayfa` (9 Ara 2026) biçimi: slaytlar `icerik`te, `ogeler` boş; ardından aktif kurslar bloğu
      // (karusele girmez).
      final page = {
        'bloklar': [
          {
            'tip': 'SLIDER',
            'baslik': null,
            'ogeler': <Object>[],
            'icerik': {
              'otomatikGecisSn': 7,
              'slaytlar': [
                slide('Kulüp', 'ŞEHİR SENİN.', 'kulup', 1, [uyelik, liste('/spor-okullari', 'Programlara göz at')]),
                slide('Havuzlar', 'SUYA GİR.', 'havuz', 2, [liste('/havuzlar', 'Havuz seç'), uyelik]),
                slide('Spor Okulları', 'SAHAYA ÇIK.', 'spor', 3, [liste('/spor-okullari', 'Branşlara bak'), uyelik]),
                slide("BU'AN", 'BİRİKTİR, HARCA.', 'buan', 4, [liste('/buan', "BU'AN'ı keşfet"), uyelik]),
                {...slide('Pasif', 'GÖRÜNMEZ', 'kulup', 1, [uyelik]), 'aktif': false},
                slide('Başlıksız', '  ', 'kulup', 1, [uyelik]),
              ],
            },
          },
          {'tip': 'HIZMETLER', 'icerik': {'kisayollar': <Object>[]}},
          {
            'tip': 'AKTIF_KURSLAR',
            'baslik': null,
            'ogeler': [
              {'id': 'p1', 'baslik': 'Bay Günlük Giriş', 'ozet': null, 'baglanti': '/programlar/p1'},
            ],
          },
        ],
      };

      final guest = HomeContentMappers.bannersFromPage(page);
      expect(guest.map((b) => b.title), ['ŞEHİR SENİN.', 'SUYA GİR.', 'SAHAYA ÇIK.', 'BİRİKTİR, HARCA.'],
          reason: 'aktif kurs (Bay Günlük Giriş) karusele girmez');
      expect(guest.map((b) => b.kicker), ['Kulüp', 'Havuzlar', 'Spor Okulları', "BU'AN"],
          reason: 'uzun üst başlık değil, kısa sekme adı');
      expect(guest.map((b) => b.tone), ['opportunity', 'event', 'spin', 'buan'], reason: 'sitedeki dört hero zemini');
      expect(guest.map((b) => b.scene), ['kulup', 'havuz', 'spor', 'buan'], reason: 'slaytın sahnesi');
      expect(guest.map((b) => b.ctaLabel), ['Hemen Üye Ol', 'Havuz seç', 'Branşlara bak', "BU'AN'ı keşfet"]);
      expect(guest.map((b) => b.link), const [
        AppLink(type: 'register'),
        AppLink(type: 'pools'),
        AppLink(type: 'sportsSchools'),
        AppLink(type: 'buan'),
      ]);
      expect(guest.map((b) => b.id).toSet(), hasLength(4), reason: 'slayt kimlikleri ayrı');

      // Girişli kişi: üyelik butonu atlanır, sonraki buton CTA olur.
      final member = HomeContentMappers.bannersFromPage(page, signedIn: true);
      expect(member.first.ctaLabel, 'Programlara göz at');
      expect(member.first.link, const AppLink(type: 'sportsSchools'));
      expect(member.skip(1).map((b) => b.ctaLabel), guest.skip(1).map((b) => b.ctaLabel));

      // Sahnesiz (görselli) slaytta ton `ton`'dan, sekme yoksa etiket üst başlıktan. (Slaytsız eski biçim: yukarıdaki fixture testi.)
      final noSahne = HomeContentMappers.slides({
        'icerik': {
          'slaytlar': [
            {'baslik': 'Görselli slayt', 'ton': 4, 'ustBaslik': 'ÜST', 'butonlar': <Object>[]},
            {'baslik': 'Tonsuz', 'sahne': 'bilinmeyen'},
          ],
        },
      });
      expect(noSahne.map((b) => b.tone), ['buan', 'opportunity']);
      expect(noSahne.map((b) => b.scene), ['buan', 'kulup'], reason: 'sahne yoksa ya da bilinmiyorsa `ton` sırasından');
      expect(noSahne.first.kicker, 'ÜST', reason: 'sekme yoksa üst başlık');
      expect(noSahne.first.ctaLabel, isNull);
      expect(noSahne.first.link, const AppLink(type: 'announcement'), reason: 'butonsuz slayt dokununca açılmaz');
    });

    test('SLIDER bloğunda yazısız slayt atlanmaz; başlıklı slaytın çizimi aynı kalır', () {
      final b = HomeContentMappers.slides({
        'gorunum': 'B',
        'icerik': {
          'slaytlar': [
            {'gorsel': 'm1', 'gorselHedef': {'tur': 'TESIS', 'deger': 'millet-gsm'}},
            {'baslik': 'Yazılı', 'gorsel': 'm1', 'ton': 2},
            {'sekme': 'Boş'},
          ],
        },
      });
      expect(b.map((e) => (e.id, e.title, e.campaign)), [('slayt-1', '', true), ('slayt-2', 'Yazılı', false)]);
      expect(b.first.slide!.imageOnly, isTrue);
      expect(b.first.slide!.imageTarget?.link, const AppLink(type: 'place', id: 'millet-gsm'));
      expect(b.last.slide, isNull);
    });

    test('slayt butonu hedefleri sitedeki gibi çözülür; açılamayan ya da etiketsiz buton düşer', () {
      (String, AppLink)? button(Object? hedef, {String metin = 'Git', bool signedIn = false, Object? adres}) =>
          HomeContentMappers.slideButton({'metin': metin, 'hedef': hedef, 'adres': adres}, signedIn: signedIn);
      expect(button({'tur': 'LISTE', 'deger': '/firsatlar'})?.$2, const AppLink(type: 'opportunities'));
      expect(button({'tur': 'SAYFA', 'deger': 'hakkimizda'})?.$2, const AppLink(type: 'content', id: 'hakkimizda'));
      expect(button({'tur': 'TESIS', 'deger': 'millet-gsm'})?.$2, const AppLink(type: 'place', id: 'millet-gsm'));
      expect(button({'tur': 'DIS', 'deger': 'https://example.org/x'})?.$2, const AppLink(type: 'web', id: 'https://example.org/x'));
      expect(button({'tur': 'UYELIK'})?.$2, const AppLink(type: 'register'));
      expect(button({'tur': 'UYELIK'}, signedIn: true), isNull);
      expect(button({'tur': 'DIS', 'deger': 'http://guvensiz.example'}), isNull, reason: 'yalnız https');
      expect(button({'tur': 'SAYFA', 'deger': '../kotu yol'}), isNull);
      expect(button({'tur': 'LISTE', 'deger': '//baska-site.example'}), isNull);
      expect(button({'tur': 'LISTE', 'deger': '/havuzlar'}, metin: ' '), isNull);
      expect(button(null, adres: '/buan')?.$2, const AppLink(type: 'buan'), reason: 'eski düz adres');
      expect(button(null), isNull);
      expect(routeForLink(const AppLink(type: 'register')), Routes.interests);
      // Tenis kısayolu Spor Okulları'nın Tenis sekmesini açar.
      expect(routeForLink(const AppLink(type: 'tennis')), Routes.tennis);
      expect(routeForLink(const AppLink(type: 'sportsSchools')), Routes.sportsSchools);
    });

    test('CMS bağlantısı → uygulama ekranı; karşılığı olmayan site sayfası ve dış https adres tarayıcıda', () {
      const site = ApiConfig.liveSiteUrl;
      AppLink link(String? v) => HomeContentMappers.linkFor(v);
      expect(link('/programlar/uludag-doga'), const AppLink(type: 'event', id: 'uludag-doga'));
      expect(link('/tesisler/gorukle-genclik-merkezi'), const AppLink(type: 'place', id: 'gorukle-genclik-merkezi'));
      expect(link('/tesisler'), const AppLink(type: 'map'));
      expect(link('/etkinlikler'), const AppLink(type: 'events'));
      expect(link('/havuzlar/fethiye'), const AppLink(type: 'pools'));
      expect(link('/tenis'), const AppLink(type: 'tennis'));
      expect(link('/hesabim/kart'), const AppLink(type: 'card'));
      expect(link('/hesabim/basvurular'), const AppLink(type: 'applications'));
      expect(link('/firsatlar'), const AppLink(type: 'opportunities'));
      expect(link('/duyurular/havuz-bakimi'), const AppLink(type: 'content', id: 'havuz-bakimi'));
      expect(link('/haberler/kamp-acildi'), const AppLink(type: 'content', id: 'kamp-acildi'));
      expect(link('/sayfa/hakkimizda'), const AppLink(type: 'content', id: 'hakkimizda'));
      expect(link('/haberler'), const AppLink(type: 'news'));
      expect(link('/duyurular'), const AppLink(type: 'announcements'));
      expect(link('/sss#soru-42'), const AppLink(type: 'faq', id: '42'));
      expect(link('$site/sss#soru-7'), const AppLink(type: 'faq', id: '7'));
      expect(link('/sss'), const AppLink(type: 'faq'));
      expect(link('/havuzlar/fethiye/0193a000-0000-7000-8000-000000000002'), const AppLink(type: 'sessions', id: '0193a000-0000-7000-8000-000000000002'));
      expect(link('/gizlilik-politikasi'), const AppLink(type: 'web', id: '$site/gizlilik-politikasi'));
      expect(link('$site/tesisler/fethiye'), const AppLink(type: 'place', id: 'fethiye'));
      expect(link('https://www.bursa.bel.tr/x'), const AppLink(type: 'web', id: 'https://www.bursa.bel.tr/x'));
      for (final v in [null, '', '/', '//cdn.example/x', 'http://eski.example', 'javascript:alert(1)']) {
        expect(link(v), const AppLink(type: 'announcement'), reason: '$v');
      }
    });

    test('tesis galerisi: {medyaId, alt} → 1600 px medya adresi; eski adres metni de okunur', () {
      final p = PlaceMappers.detail({
        ...fixtureMap('tesis_detay'),
        'gorseller': [
          {'medyaId': 'm1', 'alt': 'Kapalı havuz'},
          {'medyaId': '', 'alt': 'boş'},
          '/api/v1/medya/m2/icerik',
        ],
      });
      expect(p.gallery.map((g) => (g.url, g.alt)), [
        ('${LiveEndpoints.mediaUrl('m1')}?boy=1600', 'Kapalı havuz'),
        ('${ApiConfig.liveSiteUrl}/api/v1/medya/m2/icerik', null),
      ]);
    });

    test('tesis iletişimi: sıralı tipli liste → PlaceContact; bağlantı sitedeki kuralla (tel / mailto / https / wa.me)', () {
      final p = PlaceMappers.detail({
        ...fixtureMap('tesis_detay'),
        'iletisim': [
          {'tur': 'TELEFON', 'etiket': 'Danışma', 'deger': '0224 716 00 00'},
          {'tur': 'CEP', 'etiket': null, 'deger': '+90 532 000 00 00'},
          {'tur': 'FAKS', 'etiket': null, 'deger': '0224 716 00 01'},
          {'tur': 'EPOSTA', 'etiket': '', 'deger': 'genclik@bursa.bel.tr'},
          {'tur': 'WEB', 'etiket': null, 'deger': 'https://genclik.bursa.bel.tr'},
          {'tur': 'WEB', 'etiket': null, 'deger': 'http://eski.example'},
          {'tur': 'WHATSAPP', 'etiket': null, 'deger': '0532 000 00 00'},
          {'tur': 'DIGER', 'etiket': 'Otobüs', 'deger': '1/A, 2/B'},
          {'tur': 'YENI_TUR', 'etiket': null, 'deger': 'x'},
          {'tur': 'TELEFON', 'etiket': null, 'deger': '  '},
        ],
      });
      expect(p.contacts.map((c) => (c.type, c.label, c.link)), [
        (PlaceContactType.phone, 'Danışma', 'tel:02247160000'),
        (PlaceContactType.mobile, null, 'tel:+905320000000'),
        (PlaceContactType.fax, null, null),
        (PlaceContactType.email, null, 'mailto:genclik@bursa.bel.tr'),
        (PlaceContactType.web, null, 'https://genclik.bursa.bel.tr'),
        (PlaceContactType.web, null, null),
        (PlaceContactType.whatsapp, null, 'https://wa.me/905320000000'),
        (PlaceContactType.other, 'Otobüs', null),
        (PlaceContactType.other, null, null),
      ]);
      expect(p.contacts.first.value, '0224 716 00 00');
      expect(PlaceMappers.contactLink(PlaceContactType.whatsapp, '532 000 00 00'), 'https://wa.me/905320000000');
      expect(PlaceMappers.contactLink(PlaceContactType.whatsapp, '0090 532 000 00 00'), 'https://wa.me/905320000000');
      expect(PlaceMappers.detail(fixtureMap('tesis_detay')).contacts, isEmpty, reason: 'eski düz metin biçimi yok sayılır');
    });

    test('haversine', () {
      expect(PlaceMappers.distanceMeters(40.2129, 28.9861, 40.2129, 28.9861), 0);
      expect(PlaceMappers.distanceMeters(40.2129, 28.9861, 40.2238, 29.0052), inInclusiveRange(1900, 2100));
    });
  });

  group('LiveEventService', () {
    test('feed: kategoriler + programlar?tip=ETKINLIK&kategoriId, tarihe göre süzer ve sıralar', () async {
      final server = _FakeServer({'GET /kategoriler': (_) => fixture('kategoriler'), 'GET /programlar': (_) => fixture('programlar')});
      final svc = LiveEventService(await server.client());
      final r = await svc.feed(from: DateTime(2026, 10, 1), to: DateTime(2026, 10, 31), categoryId: 'kat-1');
      final q = server.call('/programlar').queryParameters;
      expect(q['tip'], 'ETKINLIK');
      expect(q['kategoriId'], 'kat-1');
      expect(q['boyut'], LiveEventService.pageSize);
      final feed = (r as Success).data;
      expect(feed.categories.map((c) => c.label), ['Doğa Yürüyüşü', 'Gençlik Kampı', 'Kariyer Atölyeleri']);
      expect(feed.items.map((e) => e.title), ['Uludağ Doğa Yürüyüşü', 'Arduino ile ilk robotun']);
    });

    test('apply: sepeti boşalt → POST rezervasyon (grup, form, onay, beyan) → onayla (Idempotency-Key) → applied', () async {
      final server = _FakeServer({
        'GET /rezervasyon': (_) => {
          'kalemler': [
            {'id': 'eski-kalem'},
          ],
        },
        'DELETE /rezervasyon/kalem/eski-kalem': (_) => null,
        'GET /profil': (_) => {'id': 'ben'},
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => fixture('rezervasyon_onayla'),
      });
      final svc = LiveEventService(await server.client());
      final r = await svc.apply(
        const ApplicationSubmission(
          programId: '0193a000-0000-7000-8000-000000000001',
          participantId: 'cocuk-1',
          groupId: 'grp-1',
          answers: {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
          consents: {'mad-1': 'hash-1'},
          health: true,
          parentConsent: true,
        ),
        idempotencyKey: 'idem-1',
      );
      final order = server.calls.map((c) => '${c.method} ${c.path}').toList();
      expect(order.indexOf('DELETE /rezervasyon/kalem/eski-kalem'), lessThan(order.indexOf('POST /rezervasyon')));
      expect(server.call('/rezervasyon').method, 'GET');
      final hold = server.calls.firstWhere((c) => c.method == 'POST' && c.path == '/rezervasyon');
      expect(hold.data, {
        'programId': '0193a000-0000-7000-8000-000000000001',
        'cocukId': 'cocuk-1',
        'grupId': 'grp-1',
        'beyanlar': {'SAGLIK_BEYANI': 'true', 'VELI_IZNI': 'true'},
        'basvuruYanitlari': {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
        'onayKabulleri': {'mad-1': 'hash-1'},
      });
      final confirm = server.call('/rezervasyon/onayla');
      expect(confirm.headers['Idempotency-Key'], 'idem-1');
      expect(confirm.data, {'beklemeyeDus': false, 'bakiyeKullan': false});
      expect((r as Success).data.status, 'applied');
    });

    test('apply: bekleme onayıyla KONTENJAN_DOLDU + beklemeSirasi → waitlisted; yer tut hatası olduğu gibi döner', () async {
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => fixture('rezervasyon_onayla_bekleme'),
      });
      const sub = ApplicationSubmission(programId: '0193a000-0000-7000-8000-000000000002', participantId: 'ben', waitlistConsent: true);
      final r = await LiveEventService(await server.client()).apply(sub, idempotencyKey: 'k');
      expect(server.call('/rezervasyon/onayla').data, {'beklemeyeDus': true, 'bakiyeKullan': false});
      expect((r as Success).data.status, 'waitlisted');

      final fail = await LiveEventService(await _FakeServer({}).client()).apply(sub.copyWith(programId: 'x'), idempotencyKey: 'k');
      expect((fail as Failure).error, isA<NotFoundException>());
    });

    test('apply: ücretli etkinlik (TAMAMLANDI + odemeBekliyor) → paymentPending + kayıt kimliği', () async {
      final paid = Map<String, dynamic>.from(fixtureMap('rezervasyon_onayla'));
      final kalem = Map<String, dynamic>.from((paid['kalemler'] as List).single as Map)
        ..['odemeBekliyor'] = true
        ..['tutar'] = 120.5
        ..['rezervasyonBitis'] = '2026-10-16T15:05:00Z';
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => {...paid, 'kalemler': [kalem]},
      });
      final r = await LiveEventService(await server.client()).apply(
        const ApplicationSubmission(programId: '0193a000-0000-7000-8000-000000000001', participantId: 'ben'),
        idempotencyKey: 'k',
      );
      final data = (r as Success<EventApplyResult>).data;
      expect(data.status, 'paymentPending');
      expect(data.registrationId, '01943000-0000-7000-8000-000000000001');
      expect(data.payBy, DateTime.utc(2026, 10, 16, 15, 5).toLocal(), reason: 'son ödeme anı bildirimde saat olarak yazar');
    });

    test('apply: veli eşliğinde kişinin kendi kalemi seçilir; velinin kaydı da ödeme bekliyorsa sırada', () async {
      final base = Map<String, dynamic>.from(fixtureMap('rezervasyon_onayla'));
      final own = Map<String, dynamic>.from((base['kalemler'] as List).single as Map)
        ..['kalemId'] = fixtureMap('rezervasyon_yer_tut')['kalemId']
        ..['odemeBekliyor'] = true
        ..['eslikGrubuId'] = 'e1';
      Future<EventApplyResult> apply({required bool parentPays}) async {
        final parent = {...own, 'kalemId': 'veli-kalem', 'kayitId': 'veli-kayit', 'veliKalemi': true, 'odemeBekliyor': parentPays};
        final server = _FakeServer({
          'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
          // Sunucu grubu sepet sırasıyla döner: velinin kalemi çocuğunkinden sonra.
          'POST /rezervasyon/onayla': (_) => {...base, 'kalemler': [own, parent]},
        });
        final r = await LiveEventService(await server.client()).apply(
          const ApplicationSubmission(programId: '0193a000-0000-7000-8000-000000000001', participantId: 'cocuk-1'),
          idempotencyKey: 'k',
        );
        return (r as Success<EventApplyResult>).data;
      }

      final free = await apply(parentPays: false);
      expect((free.status, free.registrationId), ('paymentPending', own['kayitId']));
      expect(free.moreRegistrationIds, isEmpty);
      final both = await apply(parentPays: true);
      expect((both.status, both.registrationId), ('paymentPending', own['kayitId']));
      expect(both.moreRegistrationIds, ['veli-kayit']);
    });

    test('apply: onay kesin reddedilirse (404) tutulan kalem bırakılır', () async {
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'DELETE /rezervasyon/kalem/${fixtureMap('rezervasyon_yer_tut')['kalemId']}': (_) => null,
      });
      final r = await LiveEventService(await server.client()).apply(
        const ApplicationSubmission(programId: 'p', participantId: 'ben'),
        idempotencyKey: 'k',
      );
      expect(r, isA<Failure<EventApplyResult>>());
      expect(server.calls.where((c) => c.method == 'DELETE'), hasLength(1));
    });
  });

  group('LiveEventService.apply: onay hatasında tutulan kalem', () {
    const sent = ['GET /rezervasyon', 'GET /profil', 'POST /rezervasyon', 'POST /rezervasyon/onayla'];
    String releaseHeld() => 'DELETE /rezervasyon/kalem/${fixtureMap('rezervasyon_yer_tut')['kalemId']}';

    // Onay [type] ile düşer: [status] verilirse sunucu o durum ve `kod`la yanıtladı, yoksa yanıt hiç gelmedi.
    // Sunucunun aldığı istekleri (`YÖNTEM yol`) ve apply'ın hatasını döner.
    Future<(List<String>, AppException)> confirmFails(DioExceptionType type, {int? status, String kod = 'yok'}) async {
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (o) => throw DioException(
          requestOptions: o,
          type: type,
          response: status == null ? null : Response(requestOptions: o, statusCode: status, data: {'kod': kod}),
        ),
        releaseHeld(): (_) => null,
      });
      final r = await LiveEventService(await server.client()).apply(
        const ApplicationSubmission(programId: 'p', participantId: 'ben'),
        idempotencyKey: 'k',
      );
      return ([for (final c in server.calls) '${c.method} ${c.path}'], (r as Failure<EventApplyResult>).error);
    }

    test('bağlantı hatası ya da zaman aşımı → kalem silinmez', () async {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final (calls, error) = await confirmFails(type);
        expect(error, isA<NetworkException>(), reason: type.name);
        expect(calls, sent, reason: type.name);
      }
    });

    test('5xx (500, kenar 502/504) ve 503 → kalem silinmez', () async {
      for (final status in [500, 502, 503, 504]) {
        final (calls, error) = await confirmFails(DioExceptionType.badResponse, status: status);
        expect(error, status == 503 ? isA<MaintenanceException>() : isA<ServerException>(), reason: '$status');
        expect(calls, sent, reason: '$status');
      }
    });

    // `idempotency.isleniyor` önceki denemenin anahtarıdır: o onay yeni tutulan kalemi işlemez, kalem kalırsa yer
    // süre dolana dek boşa bloke olur.
    test('kesin ret (409 — idempotency.isleniyor dahil, 422, 429) → tutulan kalem bir kez silinir', () async {
      for (final (status, kod) in const [
        (409, 'kayit.mevcut'),
        (409, 'idempotency.isleniyor'),
        (422, 'sepet.bos'),
        (429, 'rate_limit.asildi'),
      ]) {
        final (calls, error) = await confirmFails(DioExceptionType.badResponse, status: status, kod: kod);
        expect(error.code, kod, reason: '$status $kod');
        expect(calls, [...sent, releaseHeld()], reason: '$status $kod');
      }
    });
  });

  group('LivePlaceService', () {
    test('nearby: tesisler → koordinatsızlar elenir, mesafeye göre sıralı', () async {
      final server = _FakeServer({'GET /tesisler': (_) => fixture('tesisler')});
      final r = await LivePlaceService(await server.client()).nearby(lat: 40.2238, lng: 29.0052);
      final list = (r as Success).data;
      expect(list.map((p) => p.id), ['millet-gsm', 'fethiye-spor-kompleksi']);
      expect(list.first.distanceMeters, 0);
      expect(list.last.categoryLabel, 'Yüzme · Tenis');
    });

    test('detail: GET tesisler/{slug}; tesisteki yaklaşan etkinlikler eylem satırı (programlar?tesisId)', () async {
      final server = _FakeServer({
        'GET /tesisler/fethiye-spor-kompleksi': (_) => fixture('tesis_detay'),
        'GET /programlar': (_) => fixture('programlar'),
      });
      final r = await LivePlaceService(await server.client(), now: () => DateTime(2026, 10, 19)).detail('fethiye-spor-kompleksi');
      final place = (r as Success<PlaceDetail>).data;
      expect(place.name, 'Fethiye Spor Kompleksi');
      expect(server.call('/programlar').queryParameters['tesisId'], '0193b000-0000-7000-8000-000000000001');
      // 18.10'daki etkinlik bitti; kalanlar başlangıca göre.
      expect(place.actions.map((a) => (a.type, a.title, a.targetId)), [
        (PlaceActionType.event, 'Arduino ile ilk robotun · 22.10', '0193a000-0000-7000-8000-000000000002'),
        (PlaceActionType.event, 'Gençlik Kampı - Göknükbelen · 24.11', '0193a000-0000-7000-8000-000000000003'),
      ]);

      final noEvents = _FakeServer({'GET /tesisler/fethiye-spor-kompleksi': (_) => fixture('tesis_detay')});
      final r2 = await LivePlaceService(await noEvents.client()).detail('fethiye-spor-kompleksi');
      expect((r2 as Success<PlaceDetail>).data.actions, isEmpty);
    });
  });

  group('LiveHomeService (yalnız canlı)', () {
    test('mock çağrılmaz; banners/events/nearby canlıdan, tasarım kısayolları, backend\'i olmayan bloklar "yakında"', () async {
      final tesisler = fixtureMap('tesisler');
      final live = _FakeServer({
        'GET /icerik/anasayfa': (_) => fixture('anasayfa'),
        'GET /programlar': (_) => fixture('programlar'),
        'GET /tesisler': (_) => {
          ...tesisler,
          'kayitlar': [
            ...tesisler['kayitlar'] as List,
            {'id': 'g1', 'slug': 'gorukle-genclik-merkezi', 'ad': 'Görükle Gençlik Merkezi', 'branslar': <String>[]},
          ],
        },
      });
      final svc = LiveHomeService(
        await live.client(),
        currentUser: () => const SessionUser(id: 'u1', firstName: 'Deniz', lastName: 'Kaya'),
        unreadCount: () async => 2,
        now: () => DateTime(2026, 10, 16),
      );
      final feed = ((await svc.home()) as Success).data;

      // Okunamayan / boş gelen bloklar: veri yok, blok çizilmez
      expect(feed.wallet, isNull);
      expect(feed.tasks, isEmpty);
      expect(feed.stories, isEmpty);
      expect(feed.deals, isEmpty);
      expect(feed.league, isNull);

      // Oturum + bildirim
      expect(feed.user?.firstName, 'Deniz');
      expect(feed.unreadCount, 2);

      // Canlı bloklar
      expect(feed.banners.map((b) => b.title), ['Gençlik Kampı kayıtları açıldı'], reason: 'aktif kurslar karusele girmez');
      expect(feed.events.map((e) => e.title), ['Uludağ Doğa Yürüyüşü', 'Arduino ile ilk robotun', 'Gençlik Kampı - Göknükbelen']);
      expect(feed.nearby?.places.map((p) => p.id), ['fethiye-spor-kompleksi', 'millet-gsm', 'koordinatsiz-salon'],
          reason: 'konum yok → listenin ilk üç tesisi');
      expect(feed.nearby?.located, isFalse, reason: 'konum yok → mesafe yazılmaz');
      expect(feed.nearby?.moreCount, 1);
      expect(feed.nearby?.total, 4);
      expect(live.call('/programlar').queryParameters['tip'], 'ETKINLIK');
      expect(live.call('/programlar').queryParameters.containsKey('sadeceKayitAcik'), isFalse,
          reason: 'sitedeki vitrin gibi: kaydı kapanmış ama süren etkinlik de görünür');
      expect(live.call('/tesisler').queryParameters['boyut'], LiveHomeService.facilityPageSize);
      expect(live.calls.where((c) => c.path == '/spor-dallari'), isEmpty);

      // Tasarımdaki 8 kısayol; "Gençlik Merkezleri" tek bir tesise değil, gençlik merkezleri listesine açılır
      expect(feed.shortcuts.map((s) => s.id), [
        'app.map', 'app.events', 'app.pools', 'app.sportsSchools', 'app.tennis', 'app.youthCenters', 'app.games', 'app.surveys',
      ]);
      expect(feed.shortcuts.map((s) => s.link.type), ['map', 'events', 'pools', 'sportsSchools', 'tennis', 'youthCenters', 'games', 'surveys']);
      expect(feed.shortcuts[5].link.id, isNull);
    });

    test('konum izni önceden verilmişse en yakın koordinatlı tesis ve mesafesi; konum hatası akışı bozmaz', () async {
      final live = _FakeServer({'GET /tesisler': (_) => fixture('tesisler')});
      final client = await live.client();
      final near = ((await LiveHomeService(client, location: () async => (40.2238, 29.0052)).home()) as Success).data;
      expect(near.nearby?.places.map((p) => p.id), ['millet-gsm', 'fethiye-spor-kompleksi'], reason: 'koordinatsız tesis haritada yok');
      expect(near.nearby?.places.first.distanceMeters, 0);
      expect(near.nearby?.places.first.lat, 40.2238);
      expect(near.nearby?.located, isTrue);
      expect(near.nearby?.moreCount, 1);

      final broken = ((await LiveHomeService(client, location: () async => throw StateError('konum')).home()) as Success).data;
      expect(broken.nearby?.places.first.id, 'fethiye-spor-kompleksi');
      expect(broken.nearby?.located, isFalse);
    });

    test('etkinlikler: bitiş günü geçmiş olan elenir, süren (kaydı kapalı) etkinlik kalır', () async {
      final live = _FakeServer({'GET /programlar': (_) => fixture('programlar')});
      final client = await live.client();
      Future<List<String>> titlesOn(DateTime day) async =>
          ((await LiveHomeService(client, now: () => day).home()) as Success<HomeFeed>).data.events.map((e) => e.title).toList();
      // Fixture: Uludağ 18 Eki, Arduino 22 Eki, Kamp 24–26 Kas.
      expect(await titlesOn(DateTime(2026, 10, 22, 23, 59)), ['Arduino ile ilk robotun', 'Gençlik Kampı - Göknükbelen'],
          reason: 'bitiş günü bugünse hâlâ görünür');
      expect(await titlesOn(DateTime(2026, 11, 25)), ['Gençlik Kampı - Göknükbelen'], reason: 'süren kamp');
      expect(await titlesOn(DateTime(2026, 11, 27)), isEmpty);
    });

    test('misafir: ad yok, bildirim sayısı sorulmaz', () async {
      var asked = false;
      final live = _FakeServer({'GET /programlar': (_) => fixture('programlar')});
      final svc = LiveHomeService(await live.client(), unreadCount: () async {
        asked = true;
        return 5;
      });
      final feed = ((await svc.home()) as Success).data;
      expect(feed.user, isNull);
      expect(feed.unreadCount, 0);
      expect(asked, isFalse);
    });

    test('anasayfa blokları boşsa duyurular; bir blok hatalıysa yalnız o boş kalır', () async {
      final live = _FakeServer({
        'GET /icerik/anasayfa': (_) => {'baslik': 'Anasayfa', 'bloklar': <Object>[]},
        'GET /icerik/duyurular': (_) => fixture('duyurular'),
      });
      final r = await LiveHomeService(await live.client()).home();
      final feed = (r as Success).data;
      expect(feed.banners.single.title, 'Havuz bakımı: 1-3 Aralık kapalı');
      expect(feed.banners.single.link, const AppLink(type: 'content', id: 'havuz-bakimi'));
      expect(live.call('/icerik/duyurular').queryParameters['limit'], LiveHomeService.announcementLimit);
      expect(feed.events, isEmpty);
      expect(feed.nearby, isNull);
      expect(feed.shortcuts, hasLength(8), reason: 'tasarım kısayolları tesis yokken de var');
      expect(feed.shortcuts[5].link, const AppLink(type: 'youthCenters'), reason: 'tesis yokken de liste (boşsa liste söyler)');
    });

    test('hiçbir canlı çağrı yanıt vermezse hata döner (demo akışına düşülmez)', () async {
      final live = _FakeServer({});
      final r = await LiveHomeService(await live.client()).home();
      expect(r, isA<Failure<Object?>>());
    });
  });

  test('LiveHomeService: hikâye halkaları verilen kaynaktan gelir; kaynak hata verirse blok boş kalır, akış bozulmaz', () async {
    final live = _FakeServer({'GET /tesisler': (_) => fixture('tesisler')});
    const ring = [HomeStory(id: 'firsat-o1', label: 'Kahve Durağı', icon: 'tag')];
    final ok = await LiveHomeService(await live.client(), stories: () async => ring).home();
    expect((ok as Success<HomeFeed>).data.stories, ring);
    final broken = await LiveHomeService(await live.client(), stories: () => Future.error(StateError('x'))).home();
    expect((broken as Success<HomeFeed>).data.stories, isEmpty);
    expect(broken.data.nearby, isNotNull);
  });

  group('LiveMapService', () {
    test('Yerler katmanı: koordinatlı tesis → iğne, koordinatsız elenir', () async {
      final live = _FakeServer({'GET /tesisler': (_) => fixture('tesisler')});
      final svc = LiveMapService(await live.client());
      final places = ((await svc.pins(layer: MapLayer.places)) as Success<MapPinsData>).data.pins;
      expect(places.map((p) => p.id), ['fethiye-spor-kompleksi', 'millet-gsm']);
      expect((places.first.lat, places.first.lng), (40.2129, 28.9861));
      expect(places.every((p) => p.layer == MapLayer.places), isTrue);
      expect(places.first.targetId, 'fethiye-spor-kompleksi');
      expect(live.call('/tesisler').queryParameters['boyut'], LiveMapService.pageSize);
    });

    test('Yerler katmanı: tesis kategorisi → ikon, renk, çipler (tasarım sırası, çoklu kategori)', () async {
      Map<String, Object?> tesis(String slug, List<(String, String)> cats, {double? lat = 40.2}) => {
        'id': slug,
        'ad': 'Tesis $slug',
        'slug': slug,
        'enlem': lat,
        'boylam': 29.0,
        'branslar': <String>[],
        'kategoriler': [for (final (s, a) in cats) {'slug': s, 'ad': a}],
      };
      final live = _FakeServer({
        'GET /tesisler': (_) => {
          'kayitlar': [
            tesis('gm', [('genclik', 'Gençlik'), ('spor', 'Spor')]),
            tesis('sahne', [('tiyatro', 'Tiyatro')]),
            tesis('kafe', [('kafeterya', 'Kafeterya')]),
            tesis('yok', [('sosyal', 'Sosyal')], lat: null),
          ],
        },
      });
      final data = ((await LiveMapService(await live.client()).pins(layer: MapLayer.places)) as Success<MapPinsData>).data;
      expect(data.categories.map((c) => (c.id, c.label)), [('tiyatro', 'Tiyatro'), ('spor', 'Spor'), ('genclik', 'Gençlik'), ('kafeterya', 'Kafeterya')]);
      final gm = data.pins.firstWhere((p) => p.id == 'gm');
      expect((gm.icon, gm.color, gm.tone, gm.categoryId, gm.categoryIds.join(',')), ('complex', 'teal', 'tile3', 'genclik', 'genclik,spor'));
      expect(gm.subtitle, 'Gençlik · Spor');
      expect(data.pins.firstWhere((p) => p.id == 'sahne').icon, 'theatre');
      final kafe = data.pins.firstWhere((p) => p.id == 'kafe');
      expect((kafe.icon, kafe.color), ('pin', null)); // renk çipten
    });

    test('Yerler katmanı: branştan çipler (Yüzme, Tenis, Okçuluk, Kamp) sonda; iğne çizimi branştan', () async {
      Map<String, Object?> tesis(String id, String ad, String kategori, List<String> branslar) => {
        'id': id,
        'ad': ad,
        'enlem': 40.2,
        'boylam': 29.0,
        'branslar': branslar,
        'kategoriler': [
          {'slug': kategori, 'ad': kategori == 'spor' ? 'Spor' : 'Gençlik'},
        ],
      };
      final live = _FakeServer({
        'GET /tesisler': (_) => {
          'kayitlar': [
            tesis('kamp', 'Orhaneli Göynükbelen Kampı', 'genclik', ['Kamp']),
            tesis('kort', 'Hüdavendigar Spor Tesisleri', 'spor', ['Kort Tenisi', 'Satranç', 'Tenis']),
            tesis('masa', 'Acemler Spor Tesisleri', 'spor', ['Güreş', 'Masa Tenisi']),
            tesis('havuz', 'Gürsu Yüzme Havuzu', 'spor', []),
            tesis('ok', 'Atıcılar Okçuluk Tesisi', 'spor', ['Okçuluk']),
          ],
        },
      });
      final data = ((await LiveMapService(await live.client()).pins(layer: MapLayer.places)) as Success<MapPinsData>).data;
      expect(data.categories.map((c) => (c.id, c.label)), [
        ('spor', 'Spor'),
        ('genclik', 'Gençlik'),
        ('brans-yuzme', 'Yüzme'),
        ('brans-tenis', 'Tenis'),
        ('brans-okculuk', 'Okçuluk'),
        ('brans-kamp', 'Kamp'),
      ]);
      String icon(String id) => data.pins.firstWhere((p) => p.id == id).icon;
      expect([for (final id in ['kamp', 'kort', 'masa', 'havuz', 'ok']) icon(id)], ['camp', 'tennis', 'ball', 'pool', 'target']);
      expect(data.pins.firstWhere((p) => p.id == 'kort').categoryIds, ['spor', 'brans-tenis']);
      expect(data.pins.firstWhere((p) => p.id == 'masa').categoryIds, ['spor'], reason: 'masa tenisi kort sayılmaz');
    });

    test('Etkinlikler katmanı: tesis koordinatına iğne; bitmiş / koordinatsız / tesissiz elenir; kategoriler', () async {
      Map<String, Object?> event(String id, String slug, String day, {int quota = 20, int taken = 5, String cat = 'k1', String catName = 'Konser'}) => {
        'id': id,
        'ad': 'Etkinlik $id',
        'kategoriTipi': 'ETKINLIK',
        'kategoriId': cat,
        'kategoriAdi': catName,
        'tesisSlug': slug,
        'tesisAdi': 'Tesis $slug',
        'baslangicTarihi': day,
        'bitisTarihi': day,
        'baslangicSaati': '18:30:00',
        'kontenjan': quota,
        'kayitliSayisi': taken,
        'kalanKontenjan': quota - taken,
      };
      final live = _FakeServer({
        'GET /tesisler': (_) => fixture('tesisler'),
        'GET /programlar': (_) => {
          'kayitlar': [
            event('e1', 'fethiye-spor-kompleksi', '2026-10-20'),
            event('e2', 'fethiye-spor-kompleksi', '2026-10-21', quota: 10, taken: 10, cat: 'k2', catName: 'Atölye'),
            event('e3', 'koordinatsiz-salon', '2026-10-20'),
            event('e4', 'millet-gsm', '2026-10-01'),
            event('e5', 'bilinmeyen', '2026-10-20'),
          ],
          'sayfa': 1,
          'boyut': 100,
          'toplamKayit': 5,
        },
      });
      final svc = LiveMapService(await live.client(), now: () => DateTime(2026, 10, 16));
      final data = ((await svc.pins(layer: MapLayer.events)) as Success<MapPinsData>).data;
      expect(data.pins.map((p) => p.targetId), ['e1', 'e2']);
      expect(data.pins.every((p) => p.layer == MapLayer.events), isTrue);
      final (first, second) = (data.pins[0], data.pins[1]);
      expect((first.lat, first.lng), (40.2129, 28.9861));
      expect((second.lat, second.lng), isNot((40.2129, 28.9861))); // aynı tesiste üst üste binmez
      expect(first.subtitle, '20.10 · 18:30 · Tesis fethiye-spor-kompleksi');
      expect((first.status, first.statusTone), ('5/20', 'ok'));
      expect((second.status, second.statusTone), ('10/10', 'warn'));
      expect(data.categories.map((c) => (c.id, c.label)), [('k1', 'Konser'), ('k2', 'Atölye')]);
      expect(first.color, data.categories.first.color);
      expect(live.call('/programlar').queryParameters['tip'], 'ETKINLIK');
    });
  });
}
