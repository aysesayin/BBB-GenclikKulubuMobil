import 'dart:async';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cart_live_fakes.dart';

const _program = '0193b000-0000-7000-8000-000000000011';
const _self = '01930000-0000-7000-8000-000000000901';
const _child = '01930000-0000-7000-8000-000000000902';
const _sub = ApplicationSubmission(programId: _program, participantId: _self);

/// Sunucu saati (yanıtların `Date` başlığı).
final _t0 = DateTime.utc(2026, 10, 16, 15);
final _expiry = DateTime.utc(2026, 10, 16, 15, 5);

/// v0.41.5 `SepetDto`: `sunucuZamani` ve `rezervasyonBitis` yok.
Map<String, dynamic> _cart(List<Map<String, dynamic>> kalemler) => {'id': 'sepet', 'durum': 'AKTIF', 'kalemler': kalemler};

Map<String, dynamic> _kalem(String id, {String? cocukId, bool parent = false, String? group}) => {
  'id': id,
  'programId': _program,
  'programAdi': 'Yüzme Kursu',
  'kimIcinTip': cocukId == null ? 'KENDISI' : 'COCUK',
  'cocukId': cocukId,
  'birimFiyat': 100.0,
  'kalemDurumu': 'GECERLI',
  'veliKalemi': parent,
  'eslikGrubuId': group,
};

/// `SepeteEklemeSonucu`.
Map<String, dynamic> _held(String kalemId, String bitis) => {'sepetId': 'sepet', 'kalemId': kalemId, 'birimFiyat': 100.0, 'rezervasyonBitis': bitis};

/// Veli eşliği: çocuğun ve velinin kalemi aynı grupta.
List<Map<String, dynamic>> _escortPair() => [
  _kalem('k-cocuk', cocukId: _child, group: 'e1'),
  _kalem('k-veli', parent: true, group: 'e1'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sunucu saati (`Date` başlığı)', () {
    test('yer tut: cihaz saati geride ya da ileride olsa da serverTime sunucunun saati (+1 sn kesinti payı)', () async {
      for (final skew in const [Duration(minutes: -2), Duration(minutes: 3)]) {
        final server = FakeLiveServer({'POST /rezervasyon': () => _held('k1', '2026-10-16T15:05:00Z')})..date = HttpDate.format(_t0);
        final device = _t0.add(skew);
        final s = LiveCartService(await server.client(), now: () => device, currentUserId: () => _self);
        final hold = (await s.hold(_sub)).dataOrNull!;
        expect(hold.serverTime, _t0.add(const Duration(seconds: 1)), reason: 'cihaz farkı $skew');
        expect(hold.expiresAt, _expiry.toLocal());
      }
    });

    test('başlık hiç gelmediyse cihaz saati; sonradan gelmez ya da bozuksa son okunan fark kalır', () async {
      final server = FakeLiveServer({'POST /rezervasyon': () => _held('k1', '2026-10-16T15:05:00Z')});
      var device = _t0.add(const Duration(minutes: 3));
      final s = LiveCartService(await server.client(), now: () => device, currentUserId: () => _self);
      expect((await s.hold(_sub)).dataOrNull!.serverTime, device);

      server.date = HttpDate.format(_t0);
      expect((await s.hold(_sub)).dataOrNull!.serverTime, _t0.add(const Duration(seconds: 1)));
      device = device.add(const Duration(seconds: 10));
      for (final header in [null, 'dün']) {
        server.date = header;
        expect((await s.hold(_sub)).dataOrNull!.serverTime, _t0.add(const Duration(seconds: 11)), reason: 'başlık: $header');
      }
    });

    test('sepet okuması: sunucuZamani yoksa Cart.serverTime başlıktan, başlık yoksa cihaz saati; sunucuZamani öncelikli', () async {
      final server = FakeLiveServer({'GET /rezervasyon': () => _cart([_kalem('k1')])})..date = HttpDate.format(_t0);
      final device = _t0.subtract(const Duration(minutes: 2));
      final s = LiveCartService(await server.client(), now: () => device, currentUserId: () => _self);
      expect((await s.cart()).dataOrNull!.serverTime, _t0.add(const Duration(seconds: 1)));

      final bare = FakeLiveServer({'GET /rezervasyon': () => _cart([_kalem('k1')])});
      final fresh = LiveCartService(await bare.client(), now: () => device, currentUserId: () => _self);
      expect((await fresh.cart()).dataOrNull!.serverTime, device);

      final stamped = FakeLiveServer({
        'GET /rezervasyon': () => {..._cart([_kalem('k1')]), 'sunucuZamani': '2026-10-16T15:01:30Z'},
      })..date = HttpDate.format(_t0);
      final withServer = LiveCartService(await stamped.client(), now: () => device, currentUserId: () => _self);
      expect((await withServer.cart()).dataOrNull!.serverTime, DateTime.utc(2026, 10, 16, 15, 1, 30).toLocal());
    });

    test('depo: bitiş cihaz saatine çevrilir; cihaz 3 dk ileride olsa da sayaç sunucunun kalan süresini gösterir', () async {
      var kalemler = <Map<String, dynamic>>[];
      final server = FakeLiveServer({
        'GET /rezervasyon': () => _cart(kalemler),
        'POST /rezervasyon': () => _held('k1', '2026-10-16T15:05:00Z'),
      })..date = HttpDate.format(_t0);
      var device = _t0.add(const Duration(minutes: 3));
      DateTime now() => device;
      final repo = CartRepositoryImpl(
        LiveCartService(await server.client(), now: now, currentUserId: () => _self),
        clock: HoldClock(now: now),
      );
      expect(await repo.hold(_sub), isA<Success<CartHold>>());

      kalemler = [_kalem('k1')];
      device = device.add(const Duration(seconds: 30));
      server.date = HttpDate.format(_t0.add(const Duration(seconds: 30)));
      final snap = (await repo.cart()).dataOrNull!;
      // Sunucuda 4:30 kaldı; 1 sn pay ile 4:29 (cihaz saatinin 3 dk ileride olması sayacı kısaltmaz).
      expect(snap.deadline, DateTime.utc(2026, 10, 16, 15, 7, 59));
      expect(snap.deadline!.difference(device), const Duration(minutes: 4, seconds: 29));
    });
  });

  group('boşaltma', () {
    test('toplu boşaltma ucu yok → kalemler tek tek; veli kaleminin 404\'ü "zaten bırakıldı" → başarı, bitiş unutulur', () async {
      final server = FakeLiveServer({
        'POST /rezervasyon': () => _held('k-cocuk', '2026-10-16T15:05:00Z'),
        'GET /rezervasyon': () => _cart(_escortPair()),
        'DELETE /rezervasyon/kalem/k-cocuk': () => '',
        'DELETE /rezervasyon/kalem/k-veli': () => const FakeStatus(404),
      });
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      await s.hold(_sub);
      expect((await s.cart()).dataOrNull!.expiresAt, _expiry.toLocal());

      expect(await s.clear(), isA<Success<void>>());
      expect([for (final p in server.paths) if (p.startsWith('DELETE')) p], [
        'DELETE /rezervasyon/kalem/k-cocuk',
        'DELETE /rezervasyon/kalem/k-veli',
      ]);
      expect((await s.cart()).dataOrNull!.expiresAt, isNull);
    });

    test('kalem silinemezse (404 dışı) boşaltma durur', () async {
      final server = FakeLiveServer({
        'GET /rezervasyon': () => _cart(_escortPair()),
        'DELETE /rezervasyon/kalem/k-cocuk': () => const FakeStatus(500),
      });
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      expect(await s.clear(), isA<Failure<void>>());
      expect(server.paths, isNot(contains('DELETE /rezervasyon/kalem/k-veli')));
    });

    test('boşaltma sürerken yeni yer tutulursa yeni bitiş silinmez', () async {
      var bitis = '2026-10-16T15:05:00Z';
      final deleting = Completer<void>();
      final gate = Completer<void>();
      final server = FakeLiveServer({
        'POST /rezervasyon': () => _held('k1', bitis),
        'GET /rezervasyon': () => _cart([_kalem('k1')]),
        'DELETE /rezervasyon/kalem/k1': () async {
          deleting.complete();
          await gate.future;
          return '';
        },
      });
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      await s.hold(_sub);
      final clearing = s.clear();
      await deleting.future;
      bitis = '2026-10-16T15:10:00Z';
      await s.hold(_sub);
      gate.complete();
      expect(await clearing, isA<Success<void>>());
      expect((await s.cart()).dataOrNull!.expiresAt, DateTime.utc(2026, 10, 16, 15, 10).toLocal());
    });
  });

  test('etkinlik başvurusu belge incelemesine girerse ödeme başlatılmaz; sonuç incelemede', () async {
    final server = FakeLiveServer({
      'GET /rezervasyon': () => const FakeStatus(404),
      'GET /profil': () => {'id': _self},
      'POST /rezervasyon': () => _held('yeni', '2026-10-16T15:05:00Z'),
      'POST /rezervasyon/onayla': () => {
        'tamamlananSayisi': 1,
        'kalemler': [
          {
            'kalemId': 'yeni',
            'programId': _program,
            'durum': 'TAMAMLANDI',
            'kayitId': 'k1',
            'tutar': 250,
            'odemeBekliyor': false,
            'belgeIncelemede': true,
          },
        ],
      },
    });
    final r = (await LiveEventService(await server.client()).apply(_sub, idempotencyKey: 'k')).dataOrNull!;
    expect((r.status, r.documentReview, r.paymentAfterReview, r.registrationId), ('applied', true, true, null));
  });

  test('etkinlik başvurusu: sepet boşaltılırken veli kaleminin 404\'ü engel değil; yer tutulup onaylanır', () async {
    final server = FakeLiveServer({
      'GET /rezervasyon': () => _cart(_escortPair()),
      'DELETE /rezervasyon/kalem/k-cocuk': () => '',
      'DELETE /rezervasyon/kalem/k-veli': () => const FakeStatus(404),
      'GET /profil': () => {'id': _self},
      'POST /rezervasyon': () => _held('yeni', '2026-10-16T15:05:00Z'),
      'POST /rezervasyon/onayla': () => {
        'tamamlananSayisi': 1,
        'kalemler': [
          {'kalemId': 'yeni', 'programId': _program, 'durum': 'TAMAMLANDI'},
        ],
      },
    });
    final r = await LiveEventService(await server.client()).apply(_sub, idempotencyKey: 'k');
    expect(r.dataOrNull?.status, 'applied');
    expect(server.paths, [
      'GET /rezervasyon',
      'DELETE /rezervasyon/kalem/k-cocuk',
      'DELETE /rezervasyon/kalem/k-veli',
      'GET /profil',
      'POST /rezervasyon',
      'POST /rezervasyon/onayla',
    ]);
  });
}
