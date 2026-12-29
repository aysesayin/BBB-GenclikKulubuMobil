import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/my_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/services/auth_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_coupon_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_notification_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_support_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/application_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/coupon_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/support_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockAuthService extends Mock implements AuthService {}

Object _fixture(String name) => jsonDecode(File('assets/live_fixtures/profile/$name').readAsStringSync());
Map<String, dynamic> _map(String name) => (_fixture(name) as Map).cast<String, dynamic>();
List<Map<String, dynamic>> _rows(String name) => (_fixture(name) as List).map((e) => (e as Map).cast<String, dynamic>()).toList();

/// Yol → fikstür. Kaydedilen istekler (method path) `calls` içinde.
class _FixtureAdapter implements HttpClientAdapter {
  _FixtureAdapter(this.routes);
  final Map<String, String> routes;
  final calls = <String>[];
  final bodies = <String, Object?>{};
  final headers = <String, Map<String, dynamic>>{};
  final queries = <String, Map<String, String>>{};

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    bodies[key] = o.data;
    headers[key] = o.headers;
    queries[key] = o.uri.queryParameters;
    final file = routes[key];
    if (file == null) return ResponseBody.fromString('{"title":"yok","status":404,"kod":"test.yok"}', 404, headers: _json);
    return ResponseBody.fromString(jsonEncode(_fixture(file)), 200, headers: _json);
  }

  static final _json = {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  };

  @override
  void close({bool force = false}) {}
}

Future<(DioClient, _FixtureAdapter)> _client(Map<String, String> routes) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _FixtureAdapter(routes);
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  return (DioClient(dio: dio, cache: await CacheStore.create(), envelope: false), adapter);
}

void main() {
  group('ProfileMappers', () {
    test('VatandasDto → UserProfile (merkezi hesap: TC yok, BUAN varsayılan)', () {
      final u = ProfileMappers.userProfile(_map('profil.json'));
      expect(u.firstName, 'Deniz');
      expect(u.tcknMasked, '');
      expect(u.phoneMasked, '0555***2233');
      expect(u.emailMasked, 'de****@example.com');
      expect(u.level, 1);
      expect(u.buanBalance, 0);
    });

    test('CocukProfiliDto → ChildProfile soyad kısaltılır', () {
      final c = ProfileMappers.child(_rows('profil.cocuklar.json').first);
      expect(c.displayName, 'Ela Ö.');
      expect(c.initial, 'E');
      expect(c.age, 10);
      expect(c.mernisVerified, isTrue);
      expect(c.avatarUrl, isNull, reason: 'alanı göndermeyen sunucu');
    });

    test('CocukProfiliDto.avatarUrl yalnız mutlak https ise alınır', () {
      String? url(Object? v) => ProfileMappers.child({'id': 'c', 'ad': 'Ela', 'avatarUrl': v}).avatarUrl;
      expect(url('https://hesap.test/c.webp'), 'https://hesap.test/c.webp');
      for (final v in [null, '', 'http://hesap.test/c.webp', '/c.webp', 5]) {
        expect(url(v), isNull, reason: '$v');
      }
    });

    test('TercihGorunumu ↔ NotificationPrefs.channels; boş yanıtta sunucu varsayılanları', () {
      final p = ProfileMappers.prefs(_map('bildirim-tercihlerim.json'), language: 'en');
      expect(p.language, 'en');
      expect(p.channels, const NotificationChannels(email: false, reminderHours: 20));
      // BildirimTercihi.Varsayilan: sms, e-posta, push açık; WhatsApp ve ticari izin kapalı; 24 saat.
      expect(ProfileMappers.prefs(const {}).channels, const NotificationChannels());
      expect(ProfileMappers.prefsBody(p.channels!.copyWith(commercial: true, whatsapp: true)), {
        'smsAcik': true,
        'epostaAcik': false,
        'whatsappAcik': true,
        'pushAcik': true,
        'ticariIzin': true,
        'hatirlatmaSaat': 20,
      });
    });

    test('IndirimDurumOzeti → UserDiscount + türetilmiş tanımlar', () {
      final mine = _rows('indirimlerim.json').map(ProfileMappers.discount).toList();
      expect(mine.first.status, DiscountStatus.approved);
      expect(mine.first.validUntil, DateTime(2027, 6, 30));
      expect(mine.last.status, DiscountStatus.pending);
      expect(mine.last.typeName, 'Kardeş indirimi');
      expect(mine.last.rejectReason, isNull);
      final rejected = ProfileMappers.discount({
        ..._rows('indirimlerim.json').last,
        'durum': 'RED',
        'redGerekcesi': ' Belge okunmuyor. ',
      });
      expect((rejected.status, rejected.rejectReason), (DiscountStatus.rejected, 'Belge okunmuyor.'));
      final types = ProfileMappers.discountTypesFrom(mine);
      expect(types.map((t) => t.name), ['Öğrenci indirimi', 'Kardeş indirimi']);
    });
  });

  group('CouponMappers', () {
    test('bakiyem + kuponlarim → CouponWallet', () {
      final w = CouponMappers.wallet(_map('bakiyem.json'), _rows('kuponlarim.json'));
      expect(w.balance, 150);
      expect(w.items, hasLength(2));
      expect(w.items.first.kind, CouponKind.amount);
      expect(w.items.first.title, 'Telafi kuponu');
      expect(w.items.first.used, isFalse);
      expect(w.items.last.kind, CouponKind.percent);
      expect(w.items.last.used, isTrue);
      expect(w.items.last.source, 'Kullanım limiti doldu');
    });

    test('BakiyeHareketDto işaret bakiye farkından', () {
      final m = Json.list(_map('bakiye.hareketler.json'), CouponMappers.movement);
      expect(m.first.value, -50);
      expect(m.last.value, 200);
      expect(m.last.title, 'TELAFI_IADE');
    });
  });

  group('NotificationMappers', () {
    test('yalnız uygulama içi satırlar (SMS ve push kopyası değil), olay kodu kategoriye eşlenir', () {
      final rows = NotificationMappers.preferInApp(_rows('bildirimlerim.json'));
      expect(rows, hasLength(2));
      final n = rows.map((j) => NotificationMappers.notification(j, readIds: {'0193a0b1-8888-7000-8000-000000000013'})).toList();
      expect(n.first.category, NotificationCategory.reservation);
      expect(n.first.unread, isFalse);
      expect(n.first.icon, 'ticket');
      expect(n.last.title, 'Kış dönemi kayıtları açıldı.');
      expect(n.last.category, NotificationCategory.announcement);
      expect(n.last.link, isNull);
    });
  });

  group('SupportMappers.faqFromBlocks', () {
    test('yalnız SSS blokları; sorular / ogeler / düz dizi; boş soru ya da cevap atlanır', () {
      final faq = SupportMappers.faqFromBlocks({
        'bloklar': [
          {
            'tip': 'HTML',
            'icerik': {'html': '<p>x</p>'},
          },
          {
            'tip': 'SSS',
            'icerik': {
              'sorular': [
                {'soru': 'S1', 'cevap': 'C1'},
                {'soru': ' ', 'cevap': 'C'},
              ],
            },
          },
          {
            'tip': 'SSS',
            'icerik': {
              'ogeler': [
                {'soru': 'S2', 'cevap': 'C2'},
              ],
            },
          },
          {
            'tip': 'SSS',
            'icerik': [
              {'soru': 'S3', 'cevap': 'C3'},
            ],
          },
          {'tip': 'SSS', 'icerik': 'bozuk'},
        ],
      });
      expect(faq.map((f) => (f.question, f.answer)), [('S1', 'C1'), ('S2', 'C2'), ('S3', 'C3')]);
      expect(faq.map((f) => f.id).toSet(), hasLength(3));
      expect(SupportMappers.faqFromBlocks(const {}), isEmpty);
    });
  });

  group('SupportMappers', () {
    test('konular (adı boş olan atlanır), talepte konu adı, durum eşlemesi', () {
      final cats = [for (final j in _rows('ticket-kategorileri.json')) ?SupportMappers.category(j)];
      expect(cats.map((c) => c.name), ['Tesis & Ekipman', 'Öneri & Diğer', 'Kayıt & Ödeme']);
      expect(cats.first.description, 'Tesis temizliği, arıza ve ekipman bildirimleri.');
      expect(cats.last.description, isNull);
      final t = _rows('ticketlarim.json').map((j) => SupportMappers.ticket(j, categories: cats)).toList();
      expect(t.first.category, 'Tesis & Ekipman');
      expect(t.first.status, TicketStatus.inReview);
      expect(t.last.category, 'Öneri & Diğer');
      expect(t.last.status, TicketStatus.answered);
      // Kapatılmış (listede olmayan) konu → ad boş.
      expect(SupportMappers.ticket(_rows('ticketlarim.json').first).category, isEmpty);
    });

    test('silme talebinin konusu: KVKK/hesap adlı konu, yoksa "Diğer", o da yoksa ilk konu', () {
      const kayit = SupportCategory(id: 'a', name: 'Kayıt & Ödeme');
      const diger = SupportCategory(id: 'b', name: 'Öneri & Diğer');
      const kvkk = SupportCategory(id: 'c', name: 'KVKK ve hesap işlemleri');
      expect(SupportMappers.deletionCategory([kayit, diger, kvkk]), kvkk);
      expect(SupportMappers.deletionCategory([kayit, diger]), diger);
      expect(SupportMappers.deletionCategory([kayit]), kayit);
      expect(SupportMappers.deletionCategory(const []), isNull);
    });
  });

  group('Live adapters', () {
    test('LiveProfileService.me → GET /profil; logout → signOutRemote', () async {
      final (client, adapter) = await _client({'GET /api/v1/profil': 'profil.json'});
      final auth = MockAuthService();
      when(auth.signOutRemote).thenAnswer((_) async {});
      final svc = LiveProfileService(client, authService: auth);
      final me = await svc.me();
      expect(me, isA<Success>());
      expect(me.dataOrNull!.fullName, 'Deniz Örnek');
      expect(adapter.calls, ['GET /api/v1/profil']);
      await svc.logout();
      verify(auth.signOutRemote).called(1);
    });

    test('LiveProfileService.logout: çıkış onayı gerekli → ForbiddenException cocuk.cikis_onayi_gerekli', () async {
      final (client, _) = await _client({});
      final auth = MockAuthService();
      when(auth.signOutRemote).thenThrow(const ChildLogoutApprovalRequired());
      final r = await LiveProfileService(client, authService: auth).logout();
      expect(ChildProfileCodes.isLogoutApprovalRequired(r.errorOrNull!), isTrue);
    });

    test('LiveProfileService.addChild → önce GET profil/cocuklar, sonra POST auth/bursa-hesap/cocuklar (beyan + anahtar)', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/profil/cocuklar': 'profil.cocuklar.json',
        'POST /api/v1/auth/bursa-hesap/cocuklar': 'bursa-hesap.cocuklar.post.json',
        'GET /api/v1/auth/bursa-hesap/cocuklar/ekleme': 'bursa-hesap.cocuklar.ekleme.json',
      });
      final svc = LiveProfileService(client, authService: MockAuthService(), refreshToken: () async => 'rt-1');
      expect((await svc.childAddAvailable()).dataOrNull, isTrue);

      final r = (await svc.addChild(tckn: '10000000146', birthDate: DateTime(2019, 3, 10), idempotencyKey: 'anahtar-123')).dataOrNull!;
      expect(adapter.calls.skip(1), ['GET /api/v1/profil/cocuklar', 'POST /api/v1/auth/bursa-hesap/cocuklar']);
      expect(adapter.bodies['POST /api/v1/auth/bursa-hesap/cocuklar'], {
        'refreshToken': 'rt-1',
        'tcKimlikNo': '10000000146',
        'dogumTarihi': '2019-03-10',
        'sorumlulukBeyani': true,
      });
      expect(adapter.headers['POST /api/v1/auth/bursa-hesap/cocuklar']!['Idempotency-Key'], 'anahtar-123');
      expect(r.children!.map((c) => c.displayName), ['Ela Ö.', 'Can Ö.']);
      expect(r.added!.displayName, 'Can Ö.');
    });

    test('LiveProfileService.addChild: oturum yoksa istek gitmez; ekleme ucu okunamazsa form kapalı', () async {
      final (client, adapter) = await _client({'GET /api/v1/profil/cocuklar': 'profil.cocuklar.json'});
      final svc = LiveProfileService(client, authService: MockAuthService());
      final r = await svc.addChild(tckn: '10000000146', birthDate: DateTime(2019, 3, 10), idempotencyKey: 'anahtar-123');
      expect((r as Failure).error, isA<UnauthorizedException>());
      expect(adapter.calls, ['GET /api/v1/profil/cocuklar']);
      expect((await svc.childAddAvailable()).dataOrNull, isNull);
    });

    test('ProfileMappers.childAdd: profilId yoksa eklenen çocuk bilinmez, liste yine döner', () {
      final r = ProfileMappers.childAdd({'profilId': null, 'yeniHesap': false, 'cocuklar': _rows('profil.cocuklar.json')});
      expect(r.added, isNull);
      expect(r.children!.single.displayName, 'Ela Ö.');
    });

    test('LiveProfileService.stats → profil sayaçları + "ödeme bekliyor" ve "N açık" rozetleri; liste yoksa rozet 0', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/profil': 'profil.json',
        'GET /api/v1/kayitlarim': '../services/kayitlarim.json',
        'GET /api/v1/anket/bekleyenler': 'anket.bekleyenler.json',
        'GET /api/v1/puanlarim': 'puanlarim.json',
        'GET /api/v1/firsatlarim': 'firsatlarim.kullanildi.json',
      });
      final s = (await LiveProfileService(client, authService: MockAuthService()).stats()).dataOrNull!;
      expect(s.eventsAttended, 1, reason: 'yalnız kendi onaylı ve başlamış kaydı; profil.kayitSayisi (3) değil');
      expect(s.pendingPayments, 1);
      expect(s.openSurveys, 2);
      expect(s.totalBuanEarned, 350, reason: 'puanlarim.kazanilanToplam');
      expect(s.opportunitiesUsed, 2, reason: 'firsatlarim?durum=KULLANILDI toplamKayit');
      expect(adapter.queries['GET /api/v1/firsatlarim'], containsPair('durum', 'KULLANILDI'));
      expect(s.districtRank, 0, reason: 'lig ucu yok');

      final (noList, _) = await _client({'GET /api/v1/profil': 'profil.json'});
      final s2 = (await LiveProfileService(noList, authService: MockAuthService()).stats()).dataOrNull!;
      expect(s2.pendingPayments, 0);
      expect(s2.openSurveys, 0);
      expect(s2.totalBuanEarned, 0);
      expect(s2.opportunitiesUsed, 0);
      expect(s2.eventsAttended, 0, reason: 'liste yoksa sayaç 0; tüm başvuruları sayan kayitSayisi kullanılmaz');
    });

    test('ApplicationMappers.countsAsAttended: kesinleşmiş ve başlamış kayıt; iptal, ödemesiz, yedek, veli kaydı sayılmaz', () {
      final today = DateTime(2026, 12, 28);
      bool c(Map<String, dynamic> j, {bool kids = false}) =>
          ApplicationMappers.countsAsAttended({'katilimciTipi': 'KENDISI', ...j}, today: today, includeChildren: kids);
      expect(c({'durum': 'ONAYLANDI', 'baslangicTarihi': '2026-12-01'}), isTrue);
      expect(c({'durum': 'ONAYLANDI', 'baslangicTarihi': '2026-12-28'}), isTrue, reason: 'bugün başlayan');
      expect(c({'durum': 'ONAYLANDI', 'baslangicTarihi': '2027-01-10'}), isFalse, reason: 'henüz başlamadı');
      expect(c({'durum': 'ONAYLANDI', 'baslangicTarihi': '2026-12-01', 'seansTarihi': '2027-01-03'}), isFalse, reason: 'seans günü gelmedi');
      expect(c({'durum': 'ONAYLANDI', 'seansTarihi': '2027-01-03', 'girisAni': '2026-12-28T09:00:00Z'}), isTrue, reason: 'bilet okutuldu');
      expect(c({'durum': 'TAMAMLANDI', 'baslangicTarihi': '2026-09-01'}), isTrue);
      expect(c({'durum': 'BIRAKTI', 'baslangicTarihi': '2026-09-01'}), isTrue);
      for (final d in ['BEKLEMEDE', 'BEKLEME_LISTESI', 'BELGE_INCELEMEDE', 'IPTAL', 'VATANDAS_IPTAL']) {
        expect(c({'durum': d, 'baslangicTarihi': '2026-12-01'}), isFalse, reason: d);
      }
      expect(c({'durum': 'IPTAL', 'odemeTamamlanmadi': true, 'baslangicTarihi': '2026-12-01'}), isFalse);
      expect(c({'durum': 'ONAYLANDI', 'veliKaydiMi': true, 'baslangicTarihi': '2026-12-01'}), isFalse, reason: 'veli eşlik kaydı');
      final kid = {'durum': 'ONAYLANDI', 'katilimciTipi': 'COCUGU', 'baslangicTarihi': '2026-12-01'};
      expect(c(kid), isFalse, reason: 'velinin oturumunda çocuğun kaydı');
      expect(c(kid, kids: true), isTrue, reason: 'çocuk oturumunda kendi kaydı');
    });

    test('LiveProfileService.stats çocukta: veliye ait anket sayacı ve izni kapalı BUAN/FIRSAT uçları istenmez', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/profil': 'profil.json',
        'GET /api/v1/kayitlarim': '../services/kayitlarim.json',
        'GET /api/v1/anket/bekleyenler': 'anket.bekleyenler.json',
        'GET /api/v1/puanlarim': 'puanlarim.json',
        'GET /api/v1/firsatlarim': 'firsatlarim.kullanildi.json',
      });
      const child = ChildAccess(isChild: true, permissions: {ChildPermission.game});
      final s = (await LiveProfileService(client, authService: MockAuthService(), childAccess: () => child).stats()).dataOrNull!;
      expect(s.openSurveys, 0);
      expect(s.totalBuanEarned, 0);
      expect(s.opportunitiesUsed, 0);
      expect(s.pendingPayments, 1, reason: 'Başvurularım çocukta salt okunur açık');
      expect(s.eventsAttended, 1, reason: 'çocuk oturumunda liste yalnız çocuğun; ödeme bekleyen sayılmaz');
      for (final path in ['anket/bekleyenler', 'anketler/genel', 'puanlarim', 'firsatlarim', 'buan/lig', 'buan/rozetler']) {
        expect(adapter.calls.where((c) => c.contains('/api/v1/$path')), isEmpty, reason: path);
      }
    });

    test('LiveProfileService.pageTotal: toplamKayit, yoksa satır sayısı', () {
      expect(LiveProfileService.pageTotal({'toplamKayit': 7, 'kayitlar': const []}), 7);
      expect(LiveProfileService.pageTotal({'kayitlar': const [{}, {}]}), 2);
      expect(LiveProfileService.pageTotal(const [{}, {}, {}]), 3);
      expect(LiveProfileService.pageTotal(null), 0);
    });

    test('LiveProfileService.updatePreferences → PUT bildirim-tercihlerim (önce okumadan) + PUT profil/dil', () async {
      final (client, adapter) = await _client({
        'PUT /api/v1/bildirim-tercihlerim': 'bildirim-tercihlerim.json',
        'PUT /api/v1/profil/dil': 'profil.json',
      });
      final svc = LiveProfileService(client, authService: MockAuthService());
      final r = await svc.updatePreferences(const NotificationPrefs(language: 'en', channels: NotificationChannels(commercial: true)));
      expect(r, isA<Success<void>>());
      expect(adapter.calls, ['PUT /api/v1/bildirim-tercihlerim', 'PUT /api/v1/profil/dil']);
      expect(adapter.bodies['PUT /api/v1/bildirim-tercihlerim'], {
        'smsAcik': true,
        'epostaAcik': true,
        'whatsappAcik': false,
        'pushAcik': true,
        'ticariIzin': true,
        'hatirlatmaSaat': 24,
      });
      expect(adapter.bodies['PUT /api/v1/profil/dil'], {'dil': 'en'});
    });

    test('LiveProfileService.refreshChildren → önce GET profil/cocuklar (jeton tazelensin), sonra merkez eşitlemesi', () async {
      final (client, adapter) = await _client({'GET /api/v1/profil/cocuklar': 'profil.cocuklar.json'});
      final auth = MockAuthService();
      const synced = [ChildProfile(id: 'c2', displayName: 'Elif Y.', initial: 'E', age: 12)];
      when(auth.syncChildren).thenAnswer((_) async {
        expect(adapter.calls, ['GET /api/v1/profil/cocuklar']);
        return const Success(synced);
      });
      final r = await LiveProfileService(client, authService: auth).refreshChildren();
      expect(r.dataOrNull, synced);
      verify(auth.syncChildren).called(1);
    });

    test('LiveProfileService.requestDeletion → KVKK silme talebi destek kaydı ("Diğer" konusu); makbuz kayıt numarası', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/ticket-kategorileri': 'ticket-kategorileri.json',
        'POST /api/v1/ticket': 'ticket.post.json',
      });
      final svc = LiveProfileService(client, authService: MockAuthService(), now: () => DateTime(2026, 12, 2));
      final receipt = (await svc.requestDeletion(reason: 'Artık kullanmıyorum')).dataOrNull!;
      final body = adapter.bodies['POST /api/v1/ticket'] as Map;
      expect(body['kategoriId'], '0193a0b1-aaaa-7000-8000-000000000019');
      expect(body['konu'], LiveProfileService.deletionSubject);
      expect(body['aciklama'], startsWith('KVKK kapsamında'));
      expect(body['aciklama'], contains('Gerekçe: Artık kullanmıyorum'));
      expect(receipt.requestNo, 'TK-2026-000140');
      expect(receipt.processUntil, DateTime(2027, 1, 1));
      expect(receipt.emailSent, isFalse);
    });

    test('LiveProfileService.createDiscount → POST /indirim/basvur {indirimId}', () async {
      final (client, adapter) = await _client({'POST /api/v1/indirim/basvur': 'indirim.basvur.post.json'});
      final r = await LiveProfileService(client, authService: MockAuthService()).createDiscount('tip-1');
      expect(r.dataOrNull!.id, '0193a0b1-3333-7000-8000-000000000007');
      expect(r.dataOrNull!.status, DiscountStatus.pending);
      expect(adapter.bodies['POST /api/v1/indirim/basvur'], {'indirimId': 'tip-1'});
    });

    test('LiveProfileService.createDiscount belgeyle → POST /indirim/basvur {indirimId, belgeId}', () async {
      final (client, adapter) = await _client({'POST /api/v1/indirim/basvur': 'indirim.basvur.post.json'});
      await LiveProfileService(client, authService: MockAuthService()).createDiscount('tip-1', documentId: 'belge-1');
      expect(adapter.bodies['POST /api/v1/indirim/basvur'], {'indirimId': 'tip-1', 'belgeId': 'belge-1'});
    });

    test('LiveCouponService.wallet → bakiyem + kuponlarim; redeem → POST /kupon/ekle {kod}', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/bakiyem': 'bakiyem.json',
        'GET /api/v1/kuponlarim': 'kuponlarim.json',
        'POST /api/v1/kupon/ekle': 'kupon.ekle.post.json',
        'GET /api/v1/bakiye/hareketler': 'bakiye.hareketler.json',
      });
      final svc = LiveCouponService(client);
      final w = await svc.wallet();
      expect(w.dataOrNull!.balance, 150);
      expect(adapter.calls, ['GET /api/v1/bakiyem', 'GET /api/v1/kuponlarim']);
      final c = await svc.redeem('YAZ2026-AB12');
      expect(c.dataOrNull!.title, 'Telafi kuponu');
      expect(adapter.bodies['POST /api/v1/kupon/ekle'], {'kod': 'YAZ2026-AB12'});
      final m = await svc.movements();
      expect((m as Success).meta?.total, 2);
    });

    test('LiveNotificationService.readAll yerelde işaretler, list süzer', () async {
      final (client, _) = await _client({'GET /api/v1/bildirimlerim': 'bildirimlerim.json'});
      final cache = await CacheStore.create();
      final svc = LiveNotificationService(client, cache: cache);
      expect((await svc.list()).dataOrNull!.where((n) => n.unread), hasLength(1));
      expect(await svc.readAll(), isA<Success>());
      expect((await svc.list()).dataOrNull!.where((n) => n.unread), isEmpty);
      expect((await svc.list(category: NotificationCategory.event)).dataOrNull, isEmpty);
    });

    test('LiveSupportService.submit → POST /ticket {kategoriId, konu: başlık, aciklama: mesaj}; faq boş', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/ticket-kategorileri': 'ticket-kategorileri.json',
        'POST /api/v1/ticket': 'ticket.post.json',
        'GET /api/v1/ticketlarim': 'ticketlarim.json',
      });
      final svc = LiveSupportService(client);
      expect((await svc.categories()).dataOrNull!.map((c) => c.id), [
        '0193a0b1-aaaa-7000-8000-000000000017',
        '0193a0b1-aaaa-7000-8000-000000000019',
        '0193a0b1-aaaa-7000-8000-000000000020',
      ]);
      final r = await svc.submit(
        categoryId: '0193a0b1-aaaa-7000-8000-000000000019',
        subject: ' Havuz saatleri ',
        message: ' Akşam seansı eklenebilir mi? ',
      );
      expect(r.dataOrNull!.number, 'TK-2026-000140');
      expect(r.dataOrNull!.category, 'Öneri & Diğer');
      expect(adapter.bodies['POST /api/v1/ticket'], {
        'kategoriId': '0193a0b1-aaaa-7000-8000-000000000019',
        'konu': 'Havuz saatleri',
        'aciklama': 'Akşam seansı eklenebilir mi?',
      });
      expect((await svc.faq()).dataOrNull, isEmpty);
      expect((await svc.tickets()).dataOrNull!.first.category, 'Tesis & Ekipman');
    });

    test('LiveSupportService.ticket → VatandasTicketDetayi (konu etiketi süzülür, yazar tipleri); reply → POST mesaj {icerik}', () async {
      const id = '0193a0b1-9999-7000-8000-000000000016';
      final (client, adapter) = await _client({
        'GET /api/v1/ticket-kategorileri': 'ticket-kategorileri.json',
        'GET /api/v1/ticket/$id': 'ticket.detay.json',
        'POST /api/v1/ticket/$id/mesaj': 'ticket.post.json',
      });
      final svc = LiveSupportService(client);
      final d = (await svc.ticket(id)).dataOrNull!;
      expect(d.ticket.number, 'TK-2026-000124');
      expect(d.ticket.category, 'Tesis & Ekipman');
      expect(d.ticket.status, TicketStatus.inReview);
      expect(d.description, 'Soyunma dolabı arızalı\n112 numaralı dolabın kilidi dönmüyor.');
      expect(d.messages.map((m) => m.author), [SupportAuthor.staff, SupportAuthor.citizen, SupportAuthor.system]);
      expect(d.canReply, isTrue);

      expect(await svc.reply(id, '  Kilit değişti mi?  '), isA<Success<void>>());
      expect(adapter.bodies['POST /api/v1/ticket/$id/mesaj'], {'icerik': 'Kilit değişti mi?'});
    });

    test('LiveSupportService.faq: SSS ucu ve SSS sayfası yoksa (404, eski sunucu) anasayfadaki SSS bloğu', () async {
      final (client, adapter) = await _client({'GET /api/v1/icerik/anasayfa': 'icerik.anasayfa.sss.json'});
      final faq = (await LiveSupportService(client).faq()).dataOrNull!;
      expect(faq.map((f) => f.question), ['Kurs ücreti iade edilir mi?', 'Çocuğumu nasıl eklerim?']);
      expect(adapter.calls, ['GET /api/v1/icerik/sss', 'GET /api/v1/icerik/sayfa/sss', 'GET /api/v1/icerik/anasayfa']);
    });

    test('ProblemDetails 404 → NotFoundException(code)', () async {
      final (client, _) = await _client(const {});
      final r = await LiveCouponService(client).movements();
      expect((r as Failure).error, isA<NotFoundException>().having((e) => e.code, 'code', 'test.yok'));
    });

    test('LiveProfileService.discountTypes → GET indirim/tanimlar (belgeGerekliMi); uç yoksa haklardan türetilir', () async {
      final (client, _) = await _client({'GET /api/v1/indirim/tanimlar': 'indirim.tanimlar.json'});
      final types = (await LiveProfileService(client, authService: MockAuthService()).discountTypes()).dataOrNull!;
      expect(types.map((t) => t.id), ['tip-ogr', 'tip-kardes']);
      expect(types.first.description, 'Lise ve üniversite öğrencileri');
      expect(types.first.documentRequired, isTrue);
      expect(types.last.documentRequired, isFalse);

      final (old, adapter) = await _client({'GET /api/v1/indirimlerim': 'indirimlerim.json'});
      final derived = await LiveProfileService(old, authService: MockAuthService()).discountTypes();
      expect(derived, isA<Success<List<DiscountType>>>());
      expect(adapter.calls, contains('GET /api/v1/indirimlerim'));
    });

    test('LiveProfileService oturumlar: başlıkta bu cihazın jetonu; diğerlerini kapat gövdede jetonla, jeton yoksa gitmez', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/profil/oturumlar': 'profil.oturumlar.json',
        'POST /api/v1/profil/oturumlar/digerlerini-kapat': 'profil.oturumlar.digerlerini-kapat.post.json',
      });
      final svc = LiveProfileService(client, authService: MockAuthService(), refreshToken: () async => 'rt-1');
      final list = (await svc.sessions()).dataOrNull!;
      expect(adapter.headers['GET /api/v1/profil/oturumlar']?['X-Mevcut-Refresh-Token'], 'rt-1');
      expect(list.last.isCurrent, isTrue);
      expect(list.last.deviceName, 'Pixel 8');
      expect(list.first.ipAddress, '10.0.0.4');
      expect((await svc.closeOtherSessions()).dataOrNull, 1);
      expect(adapter.bodies['POST /api/v1/profil/oturumlar/digerlerini-kapat'], {'mevcutRefreshToken': 'rt-1'});

      final noToken = LiveProfileService(client, authService: MockAuthService());
      expect(await noToken.closeOtherSessions(), isA<Failure<int>>());
      expect(adapter.calls.where((c) => c.contains('digerlerini-kapat')), hasLength(1));
    });

    test('LiveProfileService değerlendirme: degerlendirmelerim, hakkim ve reddedilen gönderim', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/degerlendirmelerim': 'degerlendirmelerim.json',
        'GET /api/v1/degerlendirme/PROGRAM/prg-1/hakkim': 'degerlendirme.hakkim.json',
        'POST /api/v1/degerlendirme': 'degerlendirme.reddedildi.post.json',
      });
      final svc = LiveProfileService(client, authService: MockAuthService());
      final mine = (await svc.myRatings()).dataOrNull!;
      expect(mine.first.target, RatingTarget.program);
      expect(mine.first.targetName, 'Yüzme (8-12 yaş)');
      expect(mine.last.visibility, RatingVisibility.hidden);

      final e = (await svc.ratingEligibility(RatingTarget.program, 'prg-1')).dataOrNull!;
      expect(e.allowed, isTrue);
      expect(e.existing?.score, 4);

      final r = await svc.rate(target: RatingTarget.program, targetId: 'prg-1', score: 5, anonymous: true);
      expect((r as Failure).error.code, 'degerlendirme.katilim_yok');
      expect(adapter.bodies['POST /api/v1/degerlendirme'], {'hedefTipi': 'PROGRAM', 'hedefId': 'prg-1', 'puan': 5, 'anonimMi': true});
    });
  });
}
