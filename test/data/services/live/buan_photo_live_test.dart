import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/photo_report.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_document_uploader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Çek Kazan / Fikrin ile Kazan (sözleşme §6.3, §6.7): sekmeler görev listesinden, fotoğraf `BUAN_FOTOGRAF` belgesi
/// (yükle → PUT → tamamla), gönderi `tamamla {metin, konu?, belgeId?, konum?}`, Gönderilerim `gorevlerim?tur=…`,
/// önizleme `dosya/{id}?goruntule=true`.
void main() {
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

  Map<String, Object?> task(String code, String tur, {String? tema, List<String>? konular, String? durum, String? sonraki, int? minYas}) => {
    'kod': code,
    'tur': tur,
    'ad': 'Görev $code',
    'grup': 'KAMPANYA',
    'tutar': 50,
    'tamamlamaBicimi': 'BEYAN',
    'onayGerekir': true,
    'kisiDurumu': ?durum,
    'sonrakiZaman': ?sonraki,
    'minYas': ?minYas,
    'turVerisi': {'tema': ?tema, 'konular': ?konular},
  };

  Map<String, Object? Function(RequestOptions)> uploadRoutes(List<Object?> starts, {String id = 'b-1'}) => {
    'POST /dosya/yukle': (RequestOptions o) {
      starts.add(o.data);
      return {'basarili': true, 'belgeId': id, 'yuklemeUrl': 'https://depo.test/put/$id'};
    },
    'POST /dosya/$id/tamamla': (RequestOptions o) => {'basarili': true, 'belge': {'id': id}},
  };

  group('LiveDocumentUploader.uploadBytes', () {
    test('yalnız dosyaAdi / mimeTipi / boyut / varlikTipi; PUT yetkisiz ve doğru türle; belge kimliği döner', () async {
      final starts = <Object?>[];
      final server = _FakeServer({...uploadRoutes(starts)});
      final storage = _Storage();
      final up = LiveDocumentUploader(await server.client(), storage: storage.dio);
      final r = await up.uploadBytes(bytes: jpeg, fileName: 'cek.jpg', mime: 'image/jpeg', entityType: LiveDocumentUploader.buanPhoto);
      expect(r.dataOrNull, 'b-1');
      expect(starts.single, {'dosyaAdi': 'cek.jpg', 'mimeTipi': 'image/jpeg', 'boyut': jpeg.length, 'varlikTipi': 'BUAN_FOTOGRAF'});
      final put = storage.calls.single;
      expect(put.method, 'PUT');
      expect(put.uri.toString(), 'https://depo.test/put/b-1');
      expect(put.headers[Headers.contentTypeHeader], 'image/jpeg');
      expect(put.headers.containsKey('Authorization'), isFalse);
      expect(storage.bodies.single, jpeg);
      expect(server.of('POST', '/dosya/b-1/tamamla'), hasLength(1));
    });

    test('boş ya da 10 MB üstü: ağa çıkmadan dosya.gecersiz; dosya hata kodu AppException.code olur', () async {
      final server = _FakeServer({
        'POST /dosya/yukle': (_) => const _Status(400, {'kod': 'dosya.boyut_asildi', 'mesaj': 'Büyük'}),
      });
      final up = LiveDocumentUploader(await server.client(), storage: _Storage().dio);
      for (final bytes in [Uint8List(0), Uint8List(LiveDocumentUploader.maxBytes + 1)]) {
        final e = (await up.uploadBytes(bytes: bytes, fileName: 'x.jpg', mime: 'image/jpeg', entityType: 'BUAN_FOTOGRAF')).errorOrNull;
        expect(e?.code, 'dosya.gecersiz');
      }
      expect(server.calls, isEmpty);
      final e = (await up.uploadBytes(bytes: jpeg, fileName: 'x.jpg', mime: 'image/jpeg', entityType: 'BUAN_FOTOGRAF')).errorOrNull;
      expect(e?.code, 'dosya.boyut_asildi');
    });

    group('tamamla geçici hatayla düşerse aynı belgeyle bir kez yeniden denenir; yeni yükleme açılmaz', () {
      Future<(ApiResult<String>, _FakeServer, List<Object?>, _Storage)> run(
        List<Object?> replies, {
        Duration delay = Duration.zero,
        Duration busyDelay = Duration.zero,
      }) async {
        final starts = <Object?>[];
        var i = 0;
        final server = _FakeServer({
          ...uploadRoutes(starts),
          'POST /dosya/b-1/tamamla': (_) => replies[i++],
        });
        final storage = _Storage();
        final up = LiveDocumentUploader(await server.client(), storage: storage.dio, completeRetryDelay: delay, busyRetryDelay: busyDelay);
        final r = await up.uploadBytes(bytes: jpeg, fileName: 'cek.jpg', mime: 'image/jpeg', entityType: LiveDocumentUploader.buanPhoto);
        return (r, server, starts, storage);
      }

      const ok = {'basarili': true, 'belge': {'id': 'b-1'}};
      for (final (name, first, wait) in [
        ('503 sıra dolu (dosya.mesgul): Retry-After kadar', const _Status(503, {'kod': 'dosya.mesgul', 'mesaj': 'Yoğun'}), 60),
        ('500', const _Status(500, {'kod': 'sunucu', 'mesaj': 'Hata'}), 30),
        ('409 aynı belge işleniyor', const _Status(409, {'kod': 'dosya.tamamlama_suruyor', 'mesaj': 'İşleniyor'}), 30),
        ('işleniyor kodu başka durum koduyla', const _Status(400, {'kod': 'dosya.tamamlama_suruyor', 'mesaj': 'İşleniyor'}), 30),
        ('ağ zaman aşımı', const _Drop(), 30),
      ]) {
        test('$name → bekleyip aynı belge; başarı', () async {
          final watch = Stopwatch()..start();
          final (r, server, starts, storage) = await run(
            [first, ok],
            delay: const Duration(milliseconds: 30),
            busyDelay: const Duration(milliseconds: 60),
          );
          expect(r.dataOrNull, 'b-1');
          expect(watch.elapsed, greaterThanOrEqualTo(Duration(milliseconds: wait)), reason: 'kısa bekleme');
          expect(server.of('POST', '/dosya/b-1/tamamla'), hasLength(2));
          expect(starts, hasLength(1), reason: 'yeni yükleme açılmaz');
          expect(storage.calls, hasLength(1), reason: 'bayt yeniden gönderilmez');
        });
      }

      test('yeniden denemede "zaten tamamlandı": ilk istek sunucuda bitmiş, belge kimliği döner', () async {
        final (r, server, starts, _) = await run([const _Drop(), const _Status(400, {'kod': 'dosya.zaten_tamamlandi', 'mesaj': 'Bitti'})]);
        expect(r.dataOrNull, 'b-1');
        expect(server.of('POST', '/dosya/b-1/tamamla'), hasLength(2));
        expect(starts, hasLength(1));
      });

      test('yalnız bir kez: ikinci geçici hata da döner; kesin ret ve ilk istekte "zaten tamamlandı" yeniden denenmez', () async {
        const busy = _Status(503, {'kod': 'dosya.mesgul', 'mesaj': 'Yoğun'});
        final (twice, s1, starts, _) = await run([busy, busy, ok]);
        expect(twice.errorOrNull, isA<MaintenanceException>());
        expect(s1.of('POST', '/dosya/b-1/tamamla'), hasLength(2));
        expect(starts, hasLength(1));

        for (final code in ['dosya.icerik_gecersiz', 'dosya.zaten_tamamlandi']) {
          final (r, s2, _, _) = await run([_Status(400, {'kod': code, 'mesaj': 'Ret'}), ok]);
          expect(r.errorOrNull?.code, code);
          expect(s2.of('POST', '/dosya/b-1/tamamla'), hasLength(1), reason: code);
        }
      });

      test('dosya yolu yüklemesi (öteki belgeler) tamamla\'yı yeniden denemez', () async {
        final starts = <Object?>[];
        final server = _FakeServer({
          ...uploadRoutes(starts),
          'POST /dosya/b-1/tamamla': (_) => const _Status(503, {'kod': 'dosya.mesgul', 'mesaj': 'Yoğun'}),
        });
        final dir = Directory.systemTemp.createTempSync('cek');
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File('${dir.path}${Platform.pathSeparator}izin.jpg')..writeAsBytesSync(jpeg);
        final up = LiveDocumentUploader(await server.client(), storage: _Storage().dio, completeRetryDelay: Duration.zero);
        final r = await up.upload(path: file.path, fileName: 'izin.jpg', entityType: 'VATANDAS');
        expect(r.errorOrNull, isA<MaintenanceException>());
        expect(server.of('POST', '/dosya/b-1/tamamla'), hasLength(1));
      });

      test('yeniden denenebilir hatalar: ağ, 5xx, 503, 409, işleniyor kodu; öteki 4xx ve hız sınırı değil', () {
        expect((LiveDocumentUploader.inProgressCode, LiveDocumentUploader.busyQueueCode), ('dosya.tamamlama_suruyor', 'dosya.mesgul'));
        expect(LiveDocumentUploader.completeRetryable(const NetworkException()), isTrue);
        expect(LiveDocumentUploader.completeRetryable(const ConflictException()), isTrue);
        expect(LiveDocumentUploader.completeRetryable(const MaintenanceException()), isTrue);
        expect(LiveDocumentUploader.completeRetryable(const ServerException(statusCode: 502)), isTrue);
        expect(LiveDocumentUploader.completeRetryable(const ServerException(statusCode: 418)), isFalse);
        expect(LiveDocumentUploader.completeRetryable(const ValidationException(code: 'dosya.boyut_asildi')), isFalse);
        expect(LiveDocumentUploader.completeRetryable(const RateLimitException()), isFalse);
      });

      test('Çek Kazan gönderimi: tamamla 503 alınca aynı belgeyle yeniden denenir, gönderi o belgeyle gider', () async {
        final starts = <Object?>[];
        var completes = 0;
        final server = _FakeServer({
          ...uploadRoutes(starts),
          'POST /dosya/b-1/tamamla': (_) => ++completes == 1 ? const _Status(503, {'kod': 'dosya.mesgul', 'mesaj': 'Yoğun'}) : ok,
          'POST /buan/gorevler/FOTO/tamamla': (_) => {'tamamlamaId': 't-1', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50},
        });
        final client = await server.client();
        final svc = LiveBuanTasksService(client, uploader: LiveDocumentUploader(client, storage: _Storage().dio, completeRetryDelay: Duration.zero, busyRetryDelay: Duration.zero));
        final r = await svc.submitReport(PhotoReportDraft(typeId: 'FOTO', categoryId: null, note: 'Kırık bank', photo: jpeg));
        expect(r.dataOrNull?.id, 't-1');
        expect(starts, hasLength(1));
        expect(server.of('POST', '/buan/gorevler/FOTO/tamamla').single.data, {'metin': 'Kırık bank', 'belgeId': 'b-1'});
      });
    });

    test('tür baytlardan: JPEG / PNG / WebP; HEIC ve başkası null; uzantı türden', () {
      expect(LiveDocumentUploader.sniffImageMime(jpeg), 'image/jpeg');
      expect(LiveDocumentUploader.sniffImageMime([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0]), 'image/png');
      expect(LiveDocumentUploader.sniffImageMime([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits]), 'image/webp');
      expect(LiveDocumentUploader.sniffImageMime([0, 0, 0, 0x18, ...'ftypheic'.codeUnits]), isNull);
      expect(LiveDocumentUploader.sniffImageMime([0xFF]), isNull);
      expect(['image/jpeg', 'image/png', 'image/webp'].map(LiveDocumentUploader.extensionOf), ['jpg', 'png', 'webp']);
    });
  });

  group('sekmeler (reportTypes)', () {
    test('FOTOGRAF / FIKIR görevleri: Güzellik, Sorun, öteki fotoğraf, fikir sırası; konu, tema, sınır, kişi durumu', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [
          task('FIKIR_1', 'FIKIR', konular: ['ulasim', 'CEVRE']),
          {'kod': 'S', 'tur': 'SANS', 'ad': 'Şans'},
          task('FOTO_SORUN', 'FOTOGRAF', tema: 'sorun', konular: ['ULASIM']),
          task('FOTO_DIGER', 'FOTOGRAF'),
          task('FOTO_GUZEL', 'FOTOGRAF', tema: 'GUZELLIK', durum: 'ONAY_BEKLIYOR'),
        ],
      });
      final types = (await LiveBuanTasksService(await server.client()).reportTypes()).dataOrNull!;
      expect(types.map((t) => t.id), ['FOTO_GUZEL', 'FOTO_SORUN', 'FOTO_DIGER', 'FIKIR_1']);
      final [guzel, sorun, diger, fikir] = types;
      expect((guzel.theme, guzel.requiresPhoto, guzel.status, guzel.open), ('GUZELLIK', true, BuanTaskStatus.pending, false));
      expect((sorun.theme, sorun.topicRequired), ('SORUN', false));
      expect(sorun.categories.map((c) => c.id), ['ULASIM']);
      expect((sorun.minTextLength, sorun.maxTextLength), (10, 500));
      expect(diger.theme, isNull);
      expect((fikir.requiresPhoto, fikir.minTextLength, fikir.maxTextLength), (false, 20, 1000));
      expect(fikir.categories.map((c) => c.id), ['ULASIM', 'CEVRE']);
      expect((fikir.topicRequired, fikir.open, fikir.reward, fikir.label), (true, true, 50, 'Görev FIKIR_1'));
    });

    test('fikir / fotoğraf görevi yoksa "uç yok" (sayfa açık durmaz); ağ hatası olduğu gibi', () async {
      final none = LiveBuanTasksService(await _FakeServer({'GET /buan/gorevler': (_) => [task('S', 'SANS')]}).client());
      expect((await none.reportTypes()).errorOrNull, isA<UnavailableException>());
      final down = LiveBuanTasksService(
        await _FakeServer({'GET /buan/gorevler': (_) => const _Status(503, {'title': 'Bakım', 'status': 503})}).client(),
      );
      expect((await down.reportTypes()).errorOrNull, isNot(isA<UnavailableException>()));
    });
  });

  test('Gönderilerim: tur=FIKIR&tur=FOTOGRAF tekrarlı sorgu; durum, ret gerekçesi, belge, konu', () async {
    final server = _FakeServer({
      'GET /buan/gorevlerim': (_) => {
        'kayitlar': [
          {'id': 'g1', 'gorevAdi': 'Sorun bildir', 'tur': 'FOTOGRAF', 'tarih': '2026-12-10T10:00:00+03:00', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50, 'belgeId': 'b-1', 'konu': 'ulasim'},
          {'id': 'g2', 'gorevAdi': 'Fikir', 'tur': 'FIKIR', 'tarih': '2026-12-09T10:00:00+03:00', 'durum': 'REDDEDILDI', 'tutar': 30, 'retGerekcesi': 'Kapsam dışı', 'belgeId': 'yok'},
          {'id': 'g3', 'gorevAdi': 'Güzel', 'tur': 'FOTOGRAF', 'tarih': '2026-12-08T10:00:00+03:00', 'durum': 'YAZILDI', 'tutar': 50, 'retGerekcesi': 'yok sayılır'},
        ],
        'sayfa': 1,
        'boyut': 20,
        'toplamKayit': 3,
      },
    });
    final mine = (await LiveBuanTasksService(await server.client()).myReports()).dataOrNull!;
    final q = server.calls.single.queryParameters;
    expect(q['tur'], ['FIKIR', 'FOTOGRAF']);
    expect((q['sayfa'], q['boyut']), (1, 20));
    expect(server.calls.single.uri.query, contains('tur=FIKIR&tur=FOTOGRAF'));
    expect(mine.map((r) => (r.id, r.status, r.statusNote, r.documentId, r.topic, r.photo)), [
      ('g1', ReportStatus.pending, null, 'b-1', 'ULASIM', true),
      ('g2', ReportStatus.rejected, 'Kapsam dışı', null, null, false),
      ('g3', ReportStatus.approved, null, null, null, true),
    ]);
  });

  test('önizleme: dosya/{id}?goruntule=true → https adres; 404 ve güvensiz adres yer tutucuya düşer', () async {
    final server = _FakeServer({
      'GET /dosya/b-1': (_) => {'url': 'https://depo.test/get/b-1?imza=x'},
      'GET /dosya/b-2': (_) => const _Status(404, {'kod': 'dosya.erisilemez', 'mesaj': 'Yok'}),
      'GET /dosya/b-3': (_) => {'url': 'http://depo.test/get/b-3'},
    });
    final svc = LiveBuanTasksService(await server.client());
    expect((await svc.photoUrl('b-1')).dataOrNull, 'https://depo.test/get/b-1?imza=x');
    expect(server.calls.first.queryParameters, {'goruntule': true});
    expect((await svc.photoUrl('b-2')).errorOrNull, isA<NotFoundException>());
    expect((await svc.photoUrl('b-3')).errorOrNull, isA<NotFoundException>());
  });

  group('gönderim (submitReport)', () {
    test('fikir: tamamla {metin, konu}; belge ve konum gitmez; sonuç onay bekliyor', () async {
      final server = _FakeServer({
        'POST /buan/gorevler/FIKIR_1/tamamla': (_) => {'tamamlamaId': 't-1', 'durum': 'ONAY_BEKLIYOR', 'tutar': 30},
      });
      final svc = LiveBuanTasksService(await server.client(), uploader: LiveDocumentUploader(await server.client(), storage: _Storage().dio));
      final r = (await svc.submitReport(
        const PhotoReportDraft(typeId: 'FIKIR_1', categoryId: 'CEVRE', note: 'Parka bisiklet yolu', latitude: 40.1, longitude: 29.1),
      )).dataOrNull!;
      expect(server.of('POST', '/buan/gorevler/FIKIR_1/tamamla').single.data, {'metin': 'Parka bisiklet yolu', 'konu': 'CEVRE'});
      expect(server.of('POST', '/dosya/yukle'), isEmpty);
      expect((r.id, r.status, r.photo, r.topic, r.documentId), ('t-1', ReportStatus.pending, false, 'CEVRE', null));
    });

    test('fotoğraf: belge yüklenir, tamamla {metin, konu, belgeId, konum}; konumsuz taslakta konum gitmez', () async {
      final starts = <Object?>[];
      final server = _FakeServer({
        ...uploadRoutes(starts),
        'POST /buan/gorevler/FOTO_SORUN/tamamla': (_) => {'tamamlamaId': 't-2', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50},
      });
      final client = await server.client();
      final svc = LiveBuanTasksService(client, uploader: LiveDocumentUploader(client, storage: _Storage().dio));
      final r = (await svc.submitReport(
        PhotoReportDraft(
          typeId: 'FOTO_SORUN',
          categoryId: 'ULASIM',
          note: 'Durak camı kırık',
          photo: jpeg,
          photoName: 'cek.jpg',
          photoMime: 'image/jpeg',
          latitude: 40.1956,
          longitude: 29.0601,
        ),
      )).dataOrNull!;
      expect((starts.single as Map)['varlikTipi'], 'BUAN_FOTOGRAF');
      expect(server.of('POST', '/buan/gorevler/FOTO_SORUN/tamamla').single.data, {
        'metin': 'Durak camı kırık',
        'konu': 'ULASIM',
        'belgeId': 'b-1',
        'konum': {'enlem': 40.1956, 'boylam': 29.0601},
      });
      expect((r.documentId, r.photo, r.status), ('b-1', true, ReportStatus.pending));

      await svc.submitReport(PhotoReportDraft(typeId: 'FOTO_SORUN', categoryId: 'ULASIM', note: 'Yine kırık', photo: Uint8List.fromList(jpeg)));
      expect(server.of('POST', '/buan/gorevler/FOTO_SORUN/tamamla').last.data, {'metin': 'Yine kırık', 'konu': 'ULASIM', 'belgeId': 'b-1'});
    });

    test('gönderim reddinde aynı fotoğraf yeniden yüklenmez; belge kullanılmışsa bırakılır, sonraki deneme yeniden yükler', () async {
      final starts = <Object?>[];
      var reply = 'ret';
      final server = _FakeServer({
        ...uploadRoutes(starts),
        'POST /buan/gorevler/FOTO/tamamla': (_) => switch (reply) {
          'ret' => const _Status(422, {'title': 'Metin', 'status': 422, 'kod': 'buan.beyan_metni_gerekli'}),
          'kullanilmis' => const _Status(422, {'title': 'Kullanılmış', 'status': 422, 'kod': 'buan.belge_kullanilmis'}),
          _ => {'tamamlamaId': 't-3', 'durum': 'ONAY_BEKLIYOR', 'tutar': 50},
        },
      });
      final client = await server.client();
      final svc = LiveBuanTasksService(client, uploader: LiveDocumentUploader(client, storage: _Storage().dio));
      PhotoReportDraft draft() => PhotoReportDraft(typeId: 'FOTO', categoryId: null, note: 'Kısa', photo: jpeg);

      expect((await svc.submitReport(draft())).errorOrNull?.code, 'buan.beyan_metni_gerekli');
      expect((await svc.submitReport(draft())).errorOrNull?.code, 'buan.beyan_metni_gerekli');
      expect(starts, hasLength(1), reason: 'aynı fotoğraf: önceki belge yeniden kullanılır');

      reply = 'kullanilmis';
      expect((await svc.submitReport(draft())).errorOrNull?.code, 'buan.belge_kullanilmis');
      reply = 'ok';
      expect((await svc.submitReport(draft())).dataOrNull?.id, 't-3');
      expect(starts, hasLength(2), reason: 'kullanılmış belge bırakıldı, fotoğraf yeniden yüklendi');
    });

    test('yükleme düşerse gönderilmez; hata kodu ekrana gider', () async {
      final server = _FakeServer({
        'POST /dosya/yukle': (_) => const _Status(400, {'kod': 'dosya.icerik_gecersiz', 'mesaj': 'Bozuk'}),
      });
      final client = await server.client();
      final svc = LiveBuanTasksService(client, uploader: LiveDocumentUploader(client, storage: _Storage().dio));
      final e = (await svc.submitReport(PhotoReportDraft(typeId: 'FOTO', categoryId: null, note: 'Bir şey var', photo: jpeg))).errorOrNull;
      expect(e?.code, 'dosya.icerik_gecersiz');
      expect(server.of('POST', '/buan/gorevler/FOTO/tamamla'), isEmpty);
    });
  });
}

/// İmzalı depo adresine giden ham PUT'ları yakalayan istemci.
class _Storage {
  _Storage() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          calls.add(o);
          if (o.data case final Stream<List<int>> s) {
            bodies.add(Uint8List.fromList([for (final c in await s.toList()) ...c]));
          }
          h.resolve(Response(requestOptions: o, statusCode: 200));
        },
      ),
    );
  }

  final dio = Dio();
  final calls = <RequestOptions>[];
  final bodies = <Uint8List>[];
}

/// Yanıt gelmedi (alma zaman aşımı): istek sunucuda işlenmiş olabilir.
class _Drop {
  const _Drop();
}

/// Hata yanıtı (ProblemDetails ya da dosya uçlarının `{kod, mesaj}` gövdesiyle).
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

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final handler = routes['${o.method} ${o.path}'];
          final data = handler == null ? const _Status(404, {'title': 'yok', 'status': 404, 'kod': 'yok'}) : handler(o);
          if (data is _Drop) {
            return h.reject(DioException(requestOptions: o, type: DioExceptionType.receiveTimeout), true);
          }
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
