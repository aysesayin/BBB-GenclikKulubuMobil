import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/services/live_crash_reporter.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gönderilen gövdeleri toplar; [status] ile sunucu yanıtı seçilir.
class _Server implements HttpClientAdapter {
  _Server([this.status = 204]);
  final int status;
  final bodies = <Map<String, dynamic>>[];
  final headers = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? stream, Future<void>? cancel) async {
    expect((o.method, o.path), ('POST', '/client-hatalari'));
    bodies.add(jsonDecode(jsonEncode(o.data)) as Map<String, dynamic>);
    headers.add(o.headers);
    return ResponseBody.fromString('', status);
  }

  @override
  void close({bool force = false}) {}
}

LiveCrashReporter _reporter(_Server server) => LiveCrashReporter(
  dio: Dio(BaseOptions(baseUrl: 'https://ornek.test/api/v1'))..httpClientAdapter = server,
  page: () => '/etkinlik/yuzme?tc=10000000146',
  version: () async => '1.0.0+7',
  os: 'Android',
);

void main() {
  const trace = '#0      _Body.build (package:bbb_genclik_kulubu_app/features/events/view/event_detail_view.dart:120:7)\n'
      '#1      StatelessElement.build (package:flutter/src/widgets/framework.dart:5000:1)\n';

  test('gövde: sunucunun beklediği alanlar, sorgusuz sayfa, ilk uygulama satırı; oturum jetonu yok', () async {
    final server = _Server();
    await _reporter(server).record(StateError('bozuk durum'), StackTrace.fromString(trace));

    final b = server.bodies.single;
    expect(b['tur'], 'flutter');
    expect(b['mesaj'], 'Bad state: bozuk durum');
    expect(b['sayfa'], '/etkinlik/yuzme');
    expect((b['kaynak'], b['satir'], b['sutun']), ('/lib/features/events/view/event_detail_view.dart', 120, 7));
    expect((b['uygulama'], b['surum'], b['isletimSistemi']), ('mobil', '1.0.0+7', 'Android'));
    expect(b['stack'], startsWith('#0 _Body.build'));
    expect(server.headers.single.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
    // Sunucu tanımadığı alanı reddeder (400): yalnız sözleşmedeki adlar.
    expect(
      {'tur', 'mesaj', 'kaynak', 'sayfa', 'satir', 'sutun', 'stack', 'uygulama', 'surum', 'tarayici', 'isletimSistemi', 'baglanti', 'yenilemeDenendi'},
      containsAll(b.keys),
    );
  });

  test('çerçeve dışı hata `dart`; kişisel veri ve adres sorgusu gitmez', () async {
    final server = _Server();
    await _reporter(server).record(
      Exception('https://genclik.bursa.bel.tr/a?tc=1 ayse@ornek.com.tr 0532 123 45 67 10000000146'),
      null,
      fatal: true,
    );
    final b = server.bodies.single;
    expect(b['tur'], 'dart');
    expect(b['mesaj'], 'Exception: https://genclik.bursa.bel.tr/a ***@*** *** ***');
    expect(b['stack'], isNull);
  });

  test('aynı hata bir kez, en çok 10 hata; uzun metin kısalır', () async {
    final server = _Server();
    final r = _reporter(server);
    await r.record(StateError('x'), null);
    await r.record(StateError('x'), null);
    expect(server.bodies, hasLength(1));
    for (var i = 0; i < 20; i++) {
      await r.record(StateError('hata $i ${'u' * 900}'), StackTrace.fromString('#0 f (dart:core:1:1)\n' * 300));
    }
    expect(server.bodies, hasLength(LiveCrashReporter.maxReports));
    expect((server.bodies.last['mesaj'] as String).length, LiveCrashReporter.maxMessage);
    expect((server.bodies.last['stack'] as String).length, LiveCrashReporter.maxStack);
  });

  test('bağlantı hatası bildirilmez; sunucu reddederse sessiz kalır', () async {
    final server = _Server(400);
    final r = _reporter(server);
    await r.record(const SocketException('yok'), null);
    await r.record(DioException(requestOptions: RequestOptions()), null);
    expect(server.bodies, isEmpty);
    await r.record(StateError('eski sunucu'), null);
    expect(server.bodies, hasLength(1));
  });

  test('gizli adlı yığın: başlık atılır, build_id ve adresler kalır', () {
    const raw = '*** *** ***\npid: 1, tid: 2, name 1.ui\nos: android arch: arm64\nbuild_id: \'ab12\'\nisolate_dso_base: 7f\n'
        '    #00 abs 0000 virt 0001 _kDartIsolateSnapshotInstructions+0x1f\n';
    final s = LiveCrashReporter.compactStack(raw);
    expect(s, "os: android arch: arm64\nbuild_id: 'ab12'\n#00 abs 0000 virt 0001 _kDartIsolateSnapshotInstructions+0x1f");
    expect(LiveCrashReporter.appFrame(s), isNull);
    expect(LiveCrashReporter.pagePath('//x'), isNull);
  });

  test('sayfa yolu: kişiye götüren kimlik, numara ve davet kodu gitmez; ad ve kısa ad kalır', () {
    expect(LiveCrashReporter.pagePath('/profil/cocuk/0193a0b1-2222-7000-8000-000000000002/duzenle?x=1'), '/profil/cocuk/:id/duzenle');
    expect(LiveCrashReporter.pagePath('/basvurular/48213'), '/basvurular/:id');
    expect(LiveCrashReporter.pagePath('/davet/AYSE-7K2M'), '/davet/:id');
    expect(LiveCrashReporter.pagePath('/etkinlik/yaz-kampi-2026'), '/etkinlik/yaz-kampi-2026');
  });
}
