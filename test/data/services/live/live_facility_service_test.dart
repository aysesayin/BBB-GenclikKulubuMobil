import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_facility_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fikstürler: assets/live_fixtures/services (kişisel veri içermez).
Object? _fx(String name) => jsonDecode(File('assets/live_fixtures/services/$name.json').readAsStringSync());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sportsCatalog', () {
    late List<String> started;
    late Completer<void> gate;

    /// Yanıtlar [gate] açılana kadar bekler: hangi isteklerin aynı anda yola çıktığı görülür. [ages] null → 500.
    Future<LiveFacilityService> service({Object? ages}) async {
      SharedPreferences.setMockInitialValues({});
      final cache = await CacheStore.create();
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      started = [];
      gate = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) async {
            started.add(o.path);
            await gate.future;
            final Object? body = switch (o.path) {
              '/spor-dallari' => _fx('spor_dallari'),
              '/donemler' => _fx('donemler'),
              '/kategoriler' => _fx('kategoriler'),
              '/programlar' => _fx('programlar'),
              '/yas-gruplari' => ages,
              _ => null,
            };
            if (body == null) {
              final res = Response<Object?>(requestOptions: o, statusCode: 500, data: {'title': 'hata', 'status': 500});
              return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
            }
            h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
          },
        ),
      );
      return LiveFacilityService(DioClient(dio: dio, cache: cache, envelope: false));
    }

    /// Yanıt beklenmeden yola çıkabilen istekler başlar (sıralı istek, kapı açılmadan hiç başlamaz).
    Future<void> settle() async {
      for (var i = 0; i < 20 && started.length < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('yaş grupları diğer dört uçla aynı anda istenir; uç hata verirse kategorilerden türetilir', () async {
      final s = await service();
      final pending = s.sportsCatalog();
      await settle();
      expect(started, unorderedEquals(['/spor-dallari', '/donemler', '/kategoriler', '/programlar', '/yas-gruplari']));
      gate.complete();
      final r = await pending;
      expect(r, isA<Success<SportsCatalog>>());
      expect(r.dataOrNull?.ageGroups.map((a) => a.label), ['6+ yaş', '6–9 yaş', '18+ yaş']);
    });

    test('yaş grupları geldiyse süzgeç onlardır', () async {
      final s = await service(
        ages: [
          {'id': 'yg-1', 'ad': 'Minikler'},
          {'id': 'yg-2', 'ad': 'Gençler'},
        ],
      );
      final pending = s.sportsCatalog();
      await settle();
      gate.complete();
      final r = await pending;
      expect(r.dataOrNull?.ageGroups.map((a) => a.label), ['Minikler', 'Gençler']);
    });
  });
}
