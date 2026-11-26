import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/services/auth_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_coupon_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_notification_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_support_service.dart';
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

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    bodies[key] = o.data;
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
      expect(ProfileMappers.statsFromProfile(_map('profil.json')).eventsAttended, 3);
    });

    test('CocukProfiliDto → ChildProfile soyad kısaltılır', () {
      final c = ProfileMappers.child(_rows('profil.cocuklar.json').first);
      expect(c.displayName, 'Ela Ö.');
      expect(c.initial, 'E');
      expect(c.age, 10);
      expect(c.mernisVerified, isTrue);
    });

    test('TercihGorunumu ↔ NotificationPrefs', () {
      final src = _map('bildirim-tercihlerim.json');
      final p = ProfileMappers.prefs(src, language: 'en');
      expect(p.events, isTrue);
      expect(p.announcements, isFalse);
      expect(p.language, 'en');
      final body = ProfileMappers.prefsBody(const NotificationPrefs(events: false, opportunities: false, announcements: true), src);
      expect(body, {
        'smsAcik': true,
        'epostaAcik': false,
        'whatsappAcik': false,
        'pushAcik': false,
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
    test('uygulama içi / push öncelenir, olay kodu kategoriye eşlenir', () {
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

  group('SupportMappers', () {
    test('kategori adından tür, durum eşlemesi', () {
      final cats = _rows('ticket-kategorileri.json');
      final types = SupportMappers.categoryTypes(cats);
      final t = _rows('ticketlarim.json').map((j) => SupportMappers.ticket(j, categoryTypes: types)).toList();
      expect(t.first.type, SupportType.sikayet);
      expect(t.first.status, TicketStatus.inReview);
      expect(t.last.type, SupportType.oneri);
      expect(t.last.status, TicketStatus.answered);
      expect(SupportMappers.pickCategory(cats, SupportType.talep), '0193a0b1-aaaa-7000-8000-000000000020');
    });
  });

  group('Live adapters', () {
    test('LiveProfileService.me → GET /profil; addChild → live.yok; logout → signOutRemote', () async {
      final (client, adapter) = await _client({'GET /api/v1/profil': 'profil.json'});
      final auth = MockAuthService();
      when(auth.signOutRemote).thenAnswer((_) async {});
      final svc = LiveProfileService(client, authService: auth);
      final me = await svc.me();
      expect(me, isA<Success>());
      expect(me.dataOrNull!.fullName, 'Deniz Örnek');
      expect(adapter.calls, ['GET /api/v1/profil']);
      expect((await svc.addChild(tckn: '1', birthDate: DateTime(2016))), isA<Failure>());
      expect(((await svc.requestDeletion()) as Failure).error.code, 'live.yok');
      await svc.logout();
      verify(auth.signOutRemote).called(1);
    });

    test('LiveProfileService.createDiscount → POST /indirim/basvur {indirimId}', () async {
      final (client, adapter) = await _client({'POST /api/v1/indirim/basvur': 'indirim.basvur.post.json'});
      final r = await LiveProfileService(client, authService: MockAuthService()).createDiscount('tip-1');
      expect(r.dataOrNull!.id, '0193a0b1-3333-7000-8000-000000000007');
      expect(r.dataOrNull!.status, DiscountStatus.pending);
      expect(adapter.bodies['POST /api/v1/indirim/basvur'], {'indirimId': 'tip-1'});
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

    test('LiveSupportService.submit → kategori seçimi + POST /ticket; faq boş', () async {
      final (client, adapter) = await _client({
        'GET /api/v1/ticket-kategorileri': 'ticket-kategorileri.json',
        'POST /api/v1/ticket': 'ticket.post.json',
        'GET /api/v1/ticketlarim': 'ticketlarim.json',
      });
      final svc = LiveSupportService(client);
      final r = await svc.submit(type: SupportType.oneri, topic: 'facilities', message: 'Havuz saatleri\nAkşam seansı eklenebilir mi?');
      expect(r.dataOrNull!.number, 'TK-2026-000140');
      final body = adapter.bodies['POST /api/v1/ticket'] as Map;
      expect(body['kategoriId'], '0193a0b1-aaaa-7000-8000-000000000019');
      expect(body['konu'], 'Havuz saatleri');
      expect((await svc.faq()).dataOrNull, isEmpty);
      expect((await svc.tickets()).dataOrNull!.first.type, SupportType.sikayet);
    });

    test('ProblemDetails 404 → NotFoundException(code)', () async {
      final (client, _) = await _client(const {});
      final r = await LiveCouponService(client).movements();
      expect((r as Failure).error, isA<NotFoundException>().having((e) => e.code, 'code', 'test.yok'));
    });
  });
}
