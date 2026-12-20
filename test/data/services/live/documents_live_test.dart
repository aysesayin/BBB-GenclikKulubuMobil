import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_document.dart';
import 'package:bbb_genclik_kulubu_app/data/services/auth_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_document_uploader.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuth extends Mock implements AuthService {}

/// İmzalı depo adresi: PUT gövdesi kabul edilir.
class _Storage implements HttpClientAdapter {
  final puts = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    puts.add('${o.method} ${o.uri}');
    await body?.drain<void>();
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<RequestOptions> calls;
  late _Storage storage;

  Future<LiveProfileService> service() async {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    storage = _Storage();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            calls.add(o);
            final Object body = switch ((o.method, o.path)) {
              ('POST', '/dosya/yukle') => {'basarili': true, 'belgeId': 'b1', 'yuklemeUrl': 'https://depo.test/put/b1'},
              ('POST', '/dosya/b1/tamamla') => {'basarili': true, 'belge': <String, Object?>{}},
              ('GET', '/dosya/belgelerim') => [
                {
                  'belgeId': 'b1',
                  'orijinalDosyaAdi': 'izin.jpg',
                  'dosyaTipi': 'image/jpeg',
                  'dosyaBoyutu': 1200,
                  'durum': 'TARAMA_BEKLIYOR',
                  'taramaSonucu': 'BEKLIYOR',
                  'gecerlilikBitis': null,
                  'kalanGun': null,
                  'olusturmaAni': '2026-12-02T09:00:00Z',
                  'belgeTipi': 'VELI_IZIN_BELGESI',
                },
                {
                  'belgeId': 'b0',
                  'orijinalDosyaAdi': 'rapor.pdf',
                  'durum': 'AKTIF',
                  'olusturmaAni': '2026-11-01T09:00:00Z',
                  'belgeTipi': null,
                  'gecerlilikBitis': '2027-11-01',
                },
              ],
              _ => <String, Object?>{},
            };
            h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
          },
        ),
      );
    final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
    return LiveProfileService(
      client,
      authService: _MockAuth(),
      uploader: LiveDocumentUploader(client, storage: Dio()..httpClientAdapter = storage),
    );
  }

  File tempImage() {
    final dir = Directory.systemTemp.createTempSync('belge');
    addTearDown(() => dir.deleteSync(recursive: true));
    return File('${dir.path}${Platform.pathSeparator}izin.jpg')..writeAsBytesSync(List.filled(1200, 7));
  }

  test('çocuk belgesi: dosya/yukle {varlikTipi COCUK, cocukId, belgeTipi} → depoya PUT → tamamla', () async {
    final svc = await service();
    final file = tempImage();
    final r = await svc.uploadDocument(path: file.path, fileName: 'izin.jpg', childId: 'c1', type: DocumentTypes.parentConsent);
    expect(r, isA<Success<void>>());
    final start = calls.firstWhere((c) => c.path == '/dosya/yukle').data as Map;
    expect(start, {
      'dosyaAdi': 'izin.jpg',
      'mimeTipi': 'image/jpeg',
      'boyut': 1200,
      'varlikTipi': 'COCUK',
      'cocukId': 'c1',
      'belgeTipi': 'VELI_IZIN_BELGESI',
    });
    expect(storage.puts, ['PUT https://depo.test/put/b1']);
    expect(calls.last.path, '/dosya/b1/tamamla');
  });

  test('kişinin kendi türsüz belgesi: VATANDAS, cocukId ve belgeTipi yok', () async {
    final svc = await service();
    final file = tempImage();
    await svc.uploadDocument(path: file.path, fileName: 'izin.jpg');
    final start = calls.firstWhere((c) => c.path == '/dosya/yukle').data as Map;
    expect(start['varlikTipi'], 'VATANDAS');
    expect(start.containsKey('cocukId'), isFalse);
    expect(start.containsKey('belgeTipi'), isFalse);
  });

  test('indirim belgesi başvurudan önce: dosya/yukle {varlikTipi INDIRIM, varlikId yok} → belgeId döner', () async {
    final svc = await service();
    final file = tempImage();
    final r = await svc.uploadDiscountDocument(path: file.path, fileName: 'izin.jpg');
    expect(r.dataOrNull, 'b1');
    final start = calls.firstWhere((c) => c.path == '/dosya/yukle').data as Map;
    expect(start['varlikTipi'], 'INDIRIM');
    expect(start.containsKey('varlikId'), isFalse);
    expect(calls.last.path, '/dosya/b1/tamamla');
  });

  test('belgelerim: BelgeOzeti → durum, tür, geçerlilik', () async {
    final docs = (await (await service()).documents()).dataOrNull!;
    expect(docs.map((d) => (d.id, d.state, d.type)), [
      ('b1', DocumentState.scanning, 'VELI_IZIN_BELGESI'),
      ('b0', DocumentState.active, null),
    ]);
    expect(docs.last.validUntil, DateTime(2027, 11, 1));
  });

  test('imzalı adres https değilse dosya gönderilmez, tamamla çağrılmaz', () async {
    SharedPreferences.setMockInitialValues({});
    final paths = <String>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            paths.add('${o.method} ${o.path}');
            final data = {'basarili': true, 'belgeId': 'b9', 'yuklemeUrl': 'http://depo.test/put/b9'};
            h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: data), true);
          },
        ),
      );
    final store = _Storage();
    final uploader = LiveDocumentUploader(
      DioClient(dio: dio, cache: await CacheStore.create(), envelope: false),
      storage: Dio()..httpClientAdapter = store,
    );
    final r = await uploader.uploadBytes(bytes: Uint8List.fromList(List.filled(10, 1)), fileName: 'a.jpg', mime: 'image/jpeg', entityType: 'VATANDAS');
    expect(r, isA<Failure<String>>());
    expect(store.puts, isEmpty);
    expect(paths, ['POST /dosya/yukle']);
  });

  test('gecerlilikBitis yyyy-MM-dd', () {
    expect(LiveDocumentUploader.isoDate(DateTime(2027, 3, 5)), '2027-03-05');
  });
}
