import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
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

  group('sessionCalendar', () {
    const program = '0193b000-0000-7000-8000-000000000011';
    late List<RequestOptions> calls;

    /// Yalnız takvim ucu yanıtlanır; başka her uç 500 döner (istenmemeli). [calendar] false → takvim de 500.
    /// [member] false → misafir.
    Future<LiveFacilityService> service({bool calendar = true, bool member = true}) async {
      SharedPreferences.setMockInitialValues({});
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      calls = [];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            calls.add(o);
            if (calendar && o.path == '/programlar/$program/takvim') {
              return h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: _fx('takvim')), true);
            }
            final res = Response<Object?>(requestOptions: o, statusCode: 500, data: {'title': 'hata', 'status': 500});
            h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          },
        ),
      );
      return LiveFacilityService(
        DioClient(dio: dio, cache: await CacheStore.create(), envelope: false),
        isAuthenticated: () => member,
      );
    }

    test('kontenjan yoklaması yalnız takvimi ister (program, profil, çocuklar, fiyat yok)', () async {
      final s = await service();
      final r = await s.sessionCalendar(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      expect(calls.map((c) => '${c.method} ${c.path}'), ['GET /programlar/$program/takvim']);
      // Haftanın ilk günü ve gün sayısı (sunucu `tarih`ten ileri `gun` gün verir).
      expect(calls.single.queryParameters, {'tarih': '2026-10-12', 'gun': 7});
      final week = await s.sessions(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      // Haftanın tamamındaki takvimle aynı (diğer uçlar burada hata verse de takvim tek başına yeter).
      expect((r as Success<SessionCalendar>).data.slots, week.dataOrNull?.slots);
      expect(r.data.days, week.dataOrNull?.days);
      expect(r.data.slots, isNotEmpty);
    });

    test('misafirde seans haftası profil ve çocukları istemez (401 dönerdi); üyede ister', () async {
      final guest = await service(member: false);
      final r = await guest.sessions(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      expect(r.dataOrNull?.slots, isNotEmpty);
      expect(calls.map((c) => c.path), isNot(anyOf(contains('/profil'), contains('/profil/cocuklar'))));

      final member = await service();
      await member.sessions(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      expect(calls.map((c) => c.path), containsAll(['/profil', '/profil/cocuklar']));
    });

    test('takvim alınamazsa hata döner', () async {
      final s = await service(calendar: false);
      final r = await s.sessionCalendar(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      expect(r, isA<Failure<SessionCalendar>>());
    });
  });
}
