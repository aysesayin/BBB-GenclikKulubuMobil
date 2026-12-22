import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sahte site: gerçek Dio hattından geçer (durum doğrulama, içerik türüne göre JSON çözme); istekleri kaydeder.
class _FakeSite implements HttpClientAdapter {
  _FakeSite(this.respond);

  final Future<ResponseBody> Function(RequestOptions o) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _body(Object? body, {int status = 200, String type = 'application/json; charset=utf-8'}) =>
    ResponseBody.fromString(body is String ? body : jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [type],
    });

/// Web ekibine verilen hazır dosya (sözleşmenin kendisi).
final _contract = File('docs/canliya-gecis/mobil/surum.json').readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// [respond]: sürüm dosyası yanıtı. Canlı API istemcisi çağrılırsa istek kaydedilir (çağrılmamalı).
  Future<(LiveAppService, _FakeSite, _FakeSite)> setup(Future<ResponseBody> Function(RequestOptions o) respond) async {
    SharedPreferences.setMockInitialValues({});
    final site = _FakeSite(respond);
    final api = _FakeSite((_) async => _body({'title': 'yok', 'status': 404}, status: 404));
    final live = DioClient(
      dio: Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))..httpClientAdapter = api,
      cache: await CacheStore.create(),
      envelope: false,
    );
    return (LiveAppService(live, remote: Dio()..httpClientAdapter = site), site, api);
  }

  Future<AppConfig> configFor(Future<ResponseBody> Function(RequestOptions o) respond) async {
    final (svc, _, _) = await setup(respond);
    final r = await svc.config();
    expect(r, isA<Success<AppConfig>>());
    return r.dataOrNull!;
  }

  group('LiveAppService.config (mobil/surum.json)', () {
    test('sitenin kökündeki statik dosyayı ister; canlı API istemcisi kullanılmaz', () async {
      final (svc, site, api) = await setup((_) async => _body(_contract));
      await svc.config();
      expect(ApiConfig.mobileVersionUrl, '${ApiConfig.liveSiteUrl}/mobil/surum.json');
      expect(ApiConfig.mobileVersionUrl, isNot(contains('/api/v1')));
      expect(site.requests.single.method, 'GET');
      expect(site.requests.single.uri.toString(), ApiConfig.mobileVersionUrl);
      expect(site.requests.single.headers['Authorization'], isNull);
      expect(api.requests, isEmpty);
    });

    test('başarı: en düşük sürüm, bakım, mesaj (kırpılmış), bu platformun mağazası; bonuslar 0', () async {
      final c = await configFor(
        (_) async => _body({
          'enDusukSurum': '1.2.0',
          'bakimda': true,
          'bakimMesaji': '  Saat 14.00’e kadar bakımdayız.  ',
          'magaza': {'android': 'https://play.google.com/store/apps/details?id=x', 'ios': 'https://apps.apple.com/app/id1'},
        }),
      );
      expect(c.minVersion, '1.2.0');
      expect(c.maintenance, isTrue);
      expect(c.maintenanceMessage, 'Saat 14.00’e kadar bakımdayız.');
      expect(c.storeUrl, 'https://play.google.com/store/apps/details?id=x'); // test ortamı: Android
      expect((c.welcomeBonus, c.onboardingBonus), (0, 0));
    });

    test('sözleşme dosyası text/plain gelse de çözülür', () async {
      final c = await configFor((_) async => _body(_contract, type: 'text/plain'));
      expect(c.minVersion, '1.0.0');
      expect(c.storeUrl, 'https://play.google.com/store/apps/details?id=com.bbb.genclikkulubu');
    });

    test('404 (bugünkü sunucu) → varsayılan', () async {
      final c = await configFor((_) async => _body('<!DOCTYPE html><h1>404</h1>', status: 404, type: 'text/html'));
      expect(c, LiveAppService.liveConfig);
      // Varsayılan hiçbir sürümü engellemez, bakım yok, bonus 0.
      expect((c.minVersion, c.maintenance, c.storeUrl, c.welcomeBonus, c.onboardingBonus), ('0.0.0', false, '', 0, 0));
    });

    test('bozuk JSON → varsayılan (application/json, text/plain, SPA HTML)', () async {
      for (final (body, type) in [
        ('{"enDusukSurum": "9.9.9",', 'application/json'),
        ('{"enDusukSurum": "9.9.9",', 'text/plain'),
        ('<!DOCTYPE html><div id="root"></div>', 'text/html'),
      ]) {
        expect(await configFor((_) async => _body(body, type: type)), LiveAppService.liveConfig, reason: type);
      }
    });

    test('yanlış tip → varsayılan (alan alan uygulanmaz)', () async {
      for (final body in <Object>[
        {'enDusukSurum': 2},
        {'enDusukSurum': '9.9.9', 'bakimda': 'true'},
        {'enDusukSurum': '9.9.9', 'bakimMesaji': 5},
        {'enDusukSurum': '9.9.9', 'magaza': 'https://play.google.com'},
        {'enDusukSurum': '9.9.9', 'magaza': {'android': 1}},
        ['1.0.0'],
        'null',
      ]) {
        expect(await configFor((_) async => _body(body)), LiveAppService.liveConfig, reason: '$body');
      }
    });

    test('ağ yok / zaman aşımı → varsayılan', () async {
      for (final type in [DioExceptionType.connectionError, DioExceptionType.connectionTimeout, DioExceptionType.receiveTimeout]) {
        final c = await configFor((o) async => throw DioException(requestOptions: o, type: type));
        expect(c, LiveAppService.liveConfig, reason: type.name);
      }
      expect(await configFor((_) async => throw const SocketException('yok')), LiveAppService.liveConfig);
    });

    testWidgets('yanıt hiç gelmezse süre sınırında varsayılanla sürer', (tester) async {
      final (svc, _, _) = await setup((_) => Completer<ResponseBody>().future);
      ApiResult<AppConfig>? result;
      unawaited(svc.config().then((r) => result = r));
      await tester.pump(LiveAppService.versionTimeout - const Duration(milliseconds: 100));
      expect(result, isNull);
      await tester.pump(const Duration(milliseconds: 200));
      expect(result?.dataOrNull, LiveAppService.liveConfig);
      expect(LiveAppService.versionTimeout, lessThanOrEqualTo(const Duration(seconds: 5)));
    });
  });

  group('LiveAppService.fromVersionFile', () {
    test('sözleşme dosyası: Android Play adresi, iOS boş, bakım yok', () {
      final android = LiveAppService.fromVersionFile(_contract, platform: TargetPlatform.android);
      expect(android.minVersion, '1.0.0');
      expect(android.maintenance, isFalse);
      expect(android.maintenanceMessage, isNull);
      expect(android.storeUrl, 'https://play.google.com/store/apps/details?id=com.bbb.genclikkulubu');
      expect(LiveAppService.fromVersionFile(_contract, platform: TargetPlatform.iOS).storeUrl, '');
    });

    test('platform seçimi; Android/iOS dışında mağaza yok; https olmayan adres yok sayılır', () {
      final json = {
        'magaza': {'android': 'market://details?id=x', 'ios': ' https://apps.apple.com/app/id1 '},
      };
      expect(LiveAppService.fromVersionFile(json, platform: TargetPlatform.iOS).storeUrl, 'https://apps.apple.com/app/id1');
      expect(LiveAppService.fromVersionFile(json, platform: TargetPlatform.android).storeUrl, '');
      expect(LiveAppService.fromVersionFile(json, platform: TargetPlatform.windows).storeUrl, '');
    });

    test('eksik alanlar varsayılanda kalır; boş / boşluk bakım mesajı → null', () {
      expect(LiveAppService.fromVersionFile(<String, dynamic>{}), LiveAppService.liveConfig);
      expect(LiveAppService.fromVersionFile({'bakimda': true, 'bakimMesaji': '   '}).maintenanceMessage, isNull);
      expect(LiveAppService.fromVersionFile({'enDusukSurum': ' 1.4.0 '}).minVersion, '1.4.0');
    });

    test('sonSurum (isteğe bağlı) → latestVersion; yoksa boş (uyarı yok)', () {
      expect(LiveAppService.fromVersionFile({'enDusukSurum': '1.0.0', 'sonSurum': ' 1.1.0 '}).latestVersion, '1.1.0');
      expect(LiveAppService.fromVersionFile({'enDusukSurum': '1.0.0'}).latestVersion, isEmpty);
    });
  });
}
