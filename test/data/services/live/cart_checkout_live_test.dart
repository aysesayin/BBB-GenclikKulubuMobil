import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cart_live_fakes.dart';

const _self = '01930000-0000-7000-8000-000000000901';

/// Onaylanan kayıtlar: örnek yanıttaki (tek kalem) ve veli eşliğindeki iki kayıt.
const _reg = '01932000-0000-7000-8000-000000000601';
const _childReg = '01932000-0000-7000-8000-000000000611';
const _parentReg = '01932000-0000-7000-8000-000000000612';

/// `rezervasyon/onayla` örneği (`CheckoutSonucu`): tek kalem, kaydı ödeme bekliyor.
Map<String, dynamic> _confirmed() {
  final json = File('assets/live_fixtures/services/rezervasyon_onayla.json').readAsStringSync();
  return jsonDecode(json) as Map<String, dynamic>;
}

/// Veli eşliği, velinin kaydı da ücretli: iki kalem de ödeme bekler (sunucunun sırasıyla çocuk, veli).
Map<String, dynamic> _confirmedPair() {
  final ok = _confirmed();
  final kalem = {...(ok['kalemler'] as List).single as Map<String, dynamic>, 'eslikGrubuId': 'e1'};
  return {
    ...ok,
    'tamamlananSayisi': 2,
    'toplamTutar': 200.0,
    'kalemler': [
      {...kalem, 'kalemId': 'k-cocuk', 'kayitId': _childReg, 'veliKalemi': false},
      {...kalem, 'kalemId': 'k-veli', 'kayitId': _parentReg, 'veliKalemi': true},
    ],
  };
}

const _confirm = 'POST /rezervasyon/onayla';
String _summary(String kayitId) => 'GET /odeme/taksit-secenekleri $kayitId';
String _start(String kayitId) => 'POST /odeme/baslat $kayitId';

/// `TaksitSecenekleriSonucu` (tek çekim): indirimler düşülmüş hizmet bedeli; 0 → kartsız başlatılır.
Map<String, dynamic> _fee(double bedel) => {
  'hizmetBedeli': bedel,
  'taksitSunuluyor': false,
  'secenekler': [
    {'taksitSayisi': 1, 'vadeFarkiOrani': 0, 'vadeFarki': 0, 'toplam': bedel, 'taksitTutari': bedel},
  ],
};

/// `OdemeBaslatSonucu.UcretsizOnaylandi`: kayıt ödeme alınmadan onaylandı.
const _freeConfirmed = {'basarili': true, 'uygulananIndirim': 100.0, 'odemeGerekmiyor': true, 'kayitOnaylandi': false};

/// `GenelHataYakalayici`: işlenmemiş her istisnada aynı 500 gövdesi.
const _unexpected = FakeStatus.raw(500, {
  'type': 'https://genclikspor.local/hatalar/sunucu_hatasi',
  'title': 'Beklenmeyen bir hata oluştu.',
  'status': 500,
  'detail': 'İşleminiz tamamlanamadı. Sorun sürerse destek ekibine izleme numarasıyla başvurun.',
  'kod': 'sunucu_hatasi',
  'izlemeKimligi': '0HN8KQ2V5J1RS:00000004',
  'correlationId': '0HN8KQ2V5J1RS:00000004',
});

/// `[ApiController]`'da çıplak `NotFound()` (`odeme/taksit-secenekleri`): ASP.NET'in varsayılan gövdesi.
const _bareNotFound = FakeStatus.raw(404, {
  'type': 'https://tools.ietf.org/html/rfc9110#section-15.5.5',
  'title': 'Not Found',
  'status': 404,
  'traceId': '00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-00',
  'correlationId': '0HN8KQ2V5J1RS:00000005',
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('onay geçti, hazırlık düştü → Success(failed) kayıtla; hata başlığı taşınmaz (500, çıplak 404)', () async {
    for (final error in const [_unexpected, _bareNotFound]) {
      final server = FakeLiveServer({_confirm: _confirmed, 'GET /odeme/taksit-secenekleri': () => error});
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      final r = await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k');
      final data = (r as Success<CheckoutResult>).data;
      expect((data.status, data.orderId, data.message), (CheckoutStatus.failed, _reg, null), reason: '${error.code}');
      expect(data.moreOrderIds, isEmpty);
      expect(server.paths, [_confirm, _summary(_reg)], reason: '${error.code}');
    }
  });

  group('belge incelemesi (`belgeIncelemede`)', () {
    Map<String, dynamic> review(Map<String, dynamic> k) => {...k, 'belgeIncelemede': true, 'odemeBekliyor': false};

    test('tek kalem: ödeme hazırlanmaz, sonuç incelemede ve ücretli; muafiyette (tutar 0) ödeme sonrası yok', () async {
      for (final (fee, paid) in [(100.0, true), (0.0, false)]) {
        final ok = _confirmed();
        final item = (ok['kalemler'] as List).single as Map<String, dynamic>;
        final server = FakeLiveServer({
          _confirm: () => {
            ...ok,
            'kalemler': [review({...item, 'tutar': fee})],
          },
        });
        final s = LiveCartService(await server.client(), currentUserId: () => _self);
        final r = (await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k')).dataOrNull!;
        expect((r.status, r.documentReview, r.paymentAfterReview), (CheckoutStatus.paid, true, paid));
        expect(server.paths, [_confirm]);
      }
    });

    test('çocuk incelemede, velinin kaydı ödeme bekliyor → yalnız velininki ödenir, inceleme bilgisi taşınır', () async {
      final pair = _confirmedPair();
      final items = (pair['kalemler'] as List).cast<Map<String, dynamic>>();
      final server = FakeLiveServer({
        _confirm: () => {
          ...pair,
          'kalemler': [review(items[0]), items[1]],
        },
        _summary(_parentReg): () => _fee(100),
      });
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      final r = (await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k')).dataOrNull!;
      expect((r.status, r.orderId), (CheckoutStatus.pending3ds, _parentReg));
      expect(r.moreOrderIds, isEmpty);
      expect(r.documentReview, isTrue);
    });
  });

  group('veli eşliği, iki kayıt ödeme bekliyor; biri hazırlanamadı', () {
    Future<(CheckoutResult, List<String>)> checkout(Map<String, FutureOr<Object?> Function()> payment) async {
      final server = FakeLiveServer({_confirm: _confirmedPair, ...payment});
      final s = LiveCartService(await server.client(), currentUserId: () => _self);
      final r = await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k');
      return ((r as Success<CheckoutResult>).data, server.paths);
    }

    test('ilki düştü → failed ilki, moreOrderIds [ikincisi]; ikincisi hazırlanmaz', () async {
      final (r, paths) = await checkout({_summary(_childReg): () => _unexpected});
      expect((r.status, r.orderId, r.message), (CheckoutStatus.failed, _childReg, null));
      expect(r.moreOrderIds, [_parentReg]);
      expect(paths, [_confirm, _summary(_childReg)]);
    });

    test('ilki karta hazır, ikincisi düştü → failed ikincisi, moreOrderIds [ilki]', () async {
      final (r, paths) = await checkout({
        _summary(_childReg): () => _fee(100),
        _summary(_parentReg): () => _unexpected,
      });
      expect((r.status, r.orderId, r.message), (CheckoutStatus.failed, _parentReg, null));
      expect(r.moreOrderIds, [_childReg]);
      expect(paths, [_confirm, _summary(_childReg), _summary(_parentReg)]);
    });

    test('ilki ücretsize düşüp onaylandı, ikincisi düştü → onaylanan moreOrderIds\'e girmez', () async {
      final (r, paths) = await checkout({
        _summary(_childReg): () => _fee(0),
        _start(_childReg): () => _freeConfirmed,
        _summary(_parentReg): () => _unexpected,
      });
      expect((r.status, r.orderId, r.message), (CheckoutStatus.failed, _parentReg, null));
      expect(r.moreOrderIds, isEmpty);
      expect(paths, [_confirm, _summary(_childReg), _start(_childReg), _summary(_parentReg)]);
    });

    test('kartsız başlatma 200 ama onaylamadı → gerekçe kalır; karta hazır ilki moreOrderIds\'te', () async {
      final (r, paths) = await checkout({
        _summary(_childReg): () => _fee(100),
        _summary(_parentReg): () => _fee(0),
        // 200 gövdesindeki gerekçe iş kuralıdır, hata başlığı değil: taşınır.
        _start(_parentReg): () => {'basarili': false, 'hataKodu': 'kayit.onaylanamadi', 'mesaj': 'Kayıt onaylanamadı.'},
      });
      expect((r.status, r.orderId, r.message), (CheckoutStatus.failed, _parentReg, 'Kayıt onaylanamadı.'));
      expect(r.moreOrderIds, [_childReg]);
      expect(paths, [_confirm, _summary(_childReg), _summary(_parentReg), _start(_parentReg)]);
    });
  });
}
