import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/invoice.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_invoice_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_payment_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/payment_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/training_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `method path` → sıradaki (durum, gövde); son yanıt tekrarlanır.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, List<(int, Object?)>> routes;
  final calls = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    calls.add(o);
    final queue = routes['${o.method} ${o.uri.path}'] ?? [(404, {'kod': 'test.yok'})];
    final (status, json) = queue.length > 1 ? queue.removeAt(0) : queue.first;
    return ResponseBody.fromString(json == null ? '' : jsonEncode(json), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _put = 'PUT /auth/bursa-hesap/profil/fatura-adresi';

Future<(DioClient, _Adapter)> _client(Map<String, List<(int, Object?)>> routes) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter({'GET /profil': [(200, <String, Object?>{})], ...routes});
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'))..httpClientAdapter = adapter;
  return (DioClient(dio: dio, cache: await CacheStore.create(), envelope: false), adapter);
}

void main() {
  const address = InvoiceAddress(city: 'Bursa', district: 'Nilüfer', address: 'Örnek Mah. Deneme Cad. No: 12/3');

  test('faturalarim: üç durum, pdfVar, kayıt ve aidat eşleşmesi; bilinmeyen durum "hazırlanıyor"', () async {
    final (c, _) = await _client({
      'GET /faturalarim': [
        (200, [
          {'id': 'f1', 'kayitId': 'k1', 'aidatOdemesiId': null, 'durum': 'KESILDI', 'belgeNo': 'GIB2027000000001', 'pdfVar': true},
          {'id': 'f2', 'kayitId': null, 'aidatOdemesiId': 'a1', 'durum': 'ALICI_BILGISI_BEKLIYOR', 'belgeNo': null, 'pdfVar': false},
          {'id': 'f3', 'kayitId': 'k2', 'durum': 'BEKLIYOR'},
          {'id': 'f4', 'kayitId': 'k3', 'durum': 'YENI_DURUM'},
        ]),
      ],
    });
    final list = (await LiveInvoiceService(c, refreshToken: () async => 'rt').invoices()).dataOrNull!;
    expect([for (final i in list) (i.id, i.registrationId, i.duesPaymentId, i.status, i.documentNo, i.hasPdf)], [
      ('f1', 'k1', null, InvoiceStatus.issued, 'GIB2027000000001', true),
      ('f2', null, 'a1', InvoiceStatus.addressNeeded, null, false),
      ('f3', 'k2', null, InvoiceStatus.preparing, null, false),
      ('f4', 'k3', null, InvoiceStatus.preparing, null, false),
    ]);
  });

  test('adres seçenekleri listeleri ve sınırlarıyla okunur', () async {
    final (c, _) = await _client({
      'GET /auth/bursa-hesap/profil/fatura-adresi/secenekler': [
        (200, {'iller': ['Bursa', 'İzmir'], 'ilceler': {'Bursa': ['Nilüfer']}, 'adresEnKisa': 12, 'adresEnUzun': 200}),
      ],
    });
    final o = (await LiveInvoiceService(c, refreshToken: () async => 'rt').addressOptions()).dataOrNull!;
    expect(o.cities, ['Bursa', 'İzmir']);
    expect(o.districts, {'Bursa': ['Nilüfer']});
    expect((o.minLength, o.maxLength), (12, 200));
  });

  test('adres: güncel refresh token ve Idempotency-Key ile; 401 oturum.gecersiz bir kez tekrarlanır', () async {
    final (c, adapter) = await _client({
      _put: [(401, {'kod': 'oturum.gecersiz'}), (204, null)],
    });
    final tokens = ['eski', 'yeni'];
    final r = await LiveInvoiceService(c, refreshToken: () async => tokens.removeAt(0)).saveAddress(address, key: 'key-1');
    expect(r, isA<Success<void>>());
    final puts = adapter.calls.where((o) => o.method == 'PUT').toList();
    expect([for (final o in puts) (o.data as Map)['refreshToken']], ['eski', 'yeni']);
    expect(puts.last.data, {'refreshToken': 'yeni', 'il': 'Bursa', 'ilce': 'Nilüfer', 'adres': 'Örnek Mah. Deneme Cad. No: 12/3'});
    expect({for (final o in puts) o.headers['Idempotency-Key']}, {'key-1'});
  });

  test('adres hataları tipli ve koduyla gelir', () async {
    for (final (status, code, type) in <(int, String, Type)>[
      (400, 'fatura_adresi.adres_gecersiz', ValidationException),
      (409, 'fatura_adresi.isleniyor', ConflictException),
      (422, 'fatura_adresi.scope_yetersiz', ValidationException),
      (503, 'fatura_adresi.kapali', MaintenanceException),
    ]) {
      final (c, _) = await _client({_put: [(status, {'kod': code})]});
      final e = ((await LiveInvoiceService(c, refreshToken: () async => 'rt').saveAddress(address, key: 'k')) as Failure).error;
      expect((e.runtimeType, e.code), (type, code));
    }
    final (c, _) = await _client({_put: [(429, {'kod': 'fatura_adresi.cok_sik', 'tekrarDeneSaniye': 40})]});
    final e = ((await LiveInvoiceService(c, refreshToken: () async => 'rt').saveAddress(address, key: 'k')) as Failure).error;
    expect((e as RateLimitException).retryAfterSeconds, 40);
  });

  group('ödeme ön bilgisi', () {
    test('kayıt ve aidat aynı iki alanı okur; eksik / null alan "gerekmiyor"', () async {
      final (c, _) = await _client({
        'GET /odeme/taksit-secenekleri': [
          (200, {
            'hizmetBedeli': 250,
            'faturaAdresiGerekli': true,
            'iadeKosulu': {'yontem': 'BAKIYE', 'onayZorunlu': true, 'metinKodu': 'IADE_KOSULU_BAKIYE', 'metinSurumu': 'd11f'},
          }),
        ],
        'GET /aidatlarim/odeme-bilgisi': [(200, {'iadeKosulu': null, 'faturaAdresiGerekli': null})],
      });
      final s = LivePaymentService(c);
      final reg = (await s.summary('k1')).dataOrNull!;
      expect((reg.amount, reg.invoiceAddressRequired, reg.refundTerm?.credit, reg.refundTerm?.version), (250, true, RefundCredit.balance, 'IADE_KOSULU_BAKIYE:d11f'));
      final dues = (await s.duesInfo()).dataOrNull!;
      expect((dues.amount, dues.invoiceAddressRequired, dues.refundTerm), (null, false, null));
    });

    test('bilinmeyen metin kodu: koşul var ama cümlesi yok', () {
      final t = PaymentMappers.summary({'iadeKosulu': {'yontem': 'CEK', 'metinKodu': 'IADE_KOSULU_CEK', 'metinSurumu': '1'}}).refundTerm!;
      expect(t.credit, isNull);
    });

    test('iadeKosuluOnayi yalnız işaretliyse gövdeye girer', () {
      expect(PaymentMappers.startBody('k1').containsKey('iadeKosuluOnayi'), isFalse);
      expect(PaymentMappers.startBody('k1', approvals: const PaymentApprovals(refundTerm: true))['iadeKosuluOnayi'], isTrue);
      final dues = PaymentMappers.duesBody(
        const DuesTarget(athleteId: 's', months: ['2027-01-01']),
        const CardInput(number: '1', expiryMonth: 1, expiryYear: 2030, cvv: '1'),
        approvals: const PaymentApprovals(refundTerm: true),
      );
      expect(dues['iadeKosuluOnayi'], isTrue);
    });
  });

  test('aidat iadesinin yolu: bakiye ve kupon; karta iade null', () {
    RefundCredit? credit(Object? v) => TrainingMappers.payment({'id': 'o', 'tutar': 1, 'durum': 'IADE_EDILDI', 'iadeYontemi': v}).refundCredit;
    expect([credit('BAKIYE'), credit('KUPON'), credit('PARA'), credit(null)], [RefundCredit.balance, RefundCredit.coupon, null, null]);
  });

  test('"İptal ve iade koşulları" yasal sayfa ucundan; yayında değilse NotFound', () async {
    final (c, _) = await _client({'GET /onay-metinleri/yasal/IPTAL_IADE': [(200, {'baslik': 'x', 'icerik': '<p>Koşul</p>'})]});
    expect((await LiveAppService(c).legalText(LiveAppService.refundPolicyKey)).dataOrNull, '<p>Koşul</p>');
    final (none, _) = await _client({});
    expect(((await LiveAppService(none).legalText(LiveAppService.refundPolicyKey)) as Failure).error, isA<NotFoundException>());
  });
}
