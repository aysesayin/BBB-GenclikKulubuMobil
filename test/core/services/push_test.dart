import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/permission_gateway.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/permissions_view_model.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PushPayload', () {
    test('program hedefi etkinlik detayını açar, bildirim kimliği okunur', () {
      final p = PushPayload.fromData({'bildirimId': '42', 'hedefTipi': 'PROGRAM', 'hedefId': '7'});
      expect(p.notificationId, '42');
      expect(p.route, Routes.event('7'));
    });

    test('kayıt / ödeme hedefi başvurularıma gider', () {
      expect(PushPayload.fromData({'hedefTipi': 'ODEME', 'hedefId': '9'}).route, Routes.applications);
    });

    test('hedefsiz ya da tanınmayan hedef bildirim merkezine düşer', () {
      expect(PushPayload.fromData({'bildirimId': '1'}).route, Routes.notifications);
      expect(PushPayload.fromData({'hedefTipi': 'BILINMEYEN'}).route, Routes.notifications);
      expect(PushPayload.fromData({}).notificationId, isNull);
    });
  });

  group('PushPayload sunucu sözleşmesi (hedefBaglanti)', () {
    test('site yolu mobil ekrana eşlenir; sorgu ve son eğik çizgi yok sayılır', () {
      expect(PushPayload.fromData({'bildirimId': 'b1', 'hedefBaglanti': '/hesabim/basvurular'}).route, Routes.applications);
      expect(PushPayload.fromData({'hedefBaglanti': '/hesabim/destek/?x=1'}).route, Routes.support);
      expect(PushPayload.fromData({'hedefBaglanti': '/hesabim/puan'}).route, Routes.points);
      expect(PushPayload.fromData({'hedefBaglanti': '/hesabim/kuponlar'}).route, Routes.coupons);
    });

    test('Başvurularım sekmesi (?durum=) korunur: iptal / iade bildirimi Geçmiş\'i açar; bilinmeyen değer düşer', () {
      expect(
        PushPayload.fromData({'olayKodu': 'KAYIT_IPTAL', 'hedefBaglanti': '/hesabim/basvurular?durum=iptal-iade'}).route,
        '${Routes.applications}?durum=iptal-iade',
      );
      expect(PushPayload.fromData({'hedefBaglanti': '/hesabim/basvurular?durum=aktif'}).route, '${Routes.applications}?durum=aktif');
      expect(PushPayload.fromData({'hedefBaglanti': '/hesabim/basvurular?durum=xyz'}).route, Routes.applications);
    });

    test('tanınmayan yol bildirim merkezine düşer', () {
      expect(PushPayload.fromData({'hedefBaglanti': '/bilinmeyen'}).route, Routes.notifications);
    });

    test('bildirim alanında push kopyası listelenmez', () {
      final list = NotificationMappers.preferInApp([
        {'id': '1', 'kanal': 'UYGULAMA_ICI'},
        {'id': '2', 'kanal': 'PUSH'},
      ]);
      expect(list.map((j) => j['id']), ['1']);
    });
  });

  group('SessionController çıkış kancası', () {
    late SessionController session;
    late SecureStorage secure;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      secure = SecureStorage();
      session = SessionController(secure: secure, cache: await CacheStore.create());
      await session.signIn(
        accessToken: 'a',
        refreshToken: 'r',
        user: const SessionUser(id: 'u', firstName: 'A', lastName: 'B'),
      );
    });

    test('kanca token silinmeden önce çalışır', () async {
      String? tokenSeen;
      session.addBeforeSignOut(() async => tokenSeen = await secure.accessToken);
      await session.signOut();
      expect(tokenSeen, 'a');
      expect(await secure.accessToken, isNull);
      expect(session.isGuest, isTrue);
    });

    test('hata veren kanca çıkışı engellemez; kanca içinden çıkış iç içe çalışmaz', () async {
      var calls = 0;
      session
        ..addBeforeSignOut(() async {
          calls++;
          await session.signOut(); // 401 → yenileme reddi → signOut
        })
        ..addBeforeSignOut(() async => throw StateError('ağ'));
      await session.signOut();
      expect(calls, 1);
      expect(await secure.accessToken, isNull);
    });
  });

  test('canlı izin destesi: bildirim kartı yalnız push kuruluysa', () {
    expect(PermissionsViewModel.liveCardsFor(push: false), [OnbPermission.location]);
    expect(PermissionsViewModel.liveCardsFor(push: true), [OnbPermission.location, OnbPermission.notifications]);
  });
}
