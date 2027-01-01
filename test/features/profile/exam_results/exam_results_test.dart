// Profil › Sınav Sonuçlarım: canlı uç eşlemesi, ViewModel durumları, ekran (boş alan çizilmez, veli görünümü,
// rapor adresi her dokunuşta yeniden istenir) ve bildirim bağlantısı.
import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/exam_result.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/exam_result_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_exam_result_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/child_access_policy.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/exam_results/exam_result_format.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/exam_results/view/exam_result_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/exam_results/view/exam_results_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/exam_results/view_model/exam_results_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRepo extends Mock implements ExamResultRepository {}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, (int, Object?)> routes;
  final calls = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    final (status, json) = routes[key] ?? (404, {'kod': 'sonuc.satir_bulunamadi'});
    return ResponseBody.fromString(jsonEncode(json), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _own = <String, dynamic>{
  'id': 's1',
  'programId': 'p1',
  'sinavAdi': 'Mesleki Rehberlik Testi',
  'tarih': '2026-12-20',
  'tesisAdi': 'Merinos Gençlik Merkezi',
  'yayinAni': '2026-12-28T10:00:00',
  'cocukId': null,
  'cocukAdi': null,
};
final _childs = <String, dynamic>{..._own, 'id': 's2', 'sinavAdi': 'Deneme Sınavı', 'cocukId': 'c1', 'cocukAdi': 'Deniz Su'};

Future<(LiveExamResultService, _Adapter)> _service(Map<String, (int, Object?)> routes) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter(routes);
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  return (LiveExamResultService(DioClient(dio: dio, cache: await CacheStore.create(), envelope: false)), adapter);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('tr'));

  group('LiveExamResultService', () {
    test('liste: çocuğun sonucunda ad dolu, tarih gün olarak okunur', () async {
      final (service, _) = await _service({
        'GET /api/v1/sinav-sonuclarim': (200, [_own, _childs]),
      });
      final list = (await service.results()).dataOrNull!;
      expect(list.map((r) => (r.id, r.childName)), [('s1', null), ('s2', 'Deniz Su')]);
      expect(list.first.date, DateTime(2026, 12, 20));
      expect(list.first.publishedAt, DateTime.utc(2026, 12, 28, 10).toLocal());
    });

    test('ayrıntı: boş gelen alan null, ek alanlardan dolu olanlar', () async {
      final (service, _) = await _service({
        'GET /api/v1/sinav-sonuclarim/s1': (200, {
          'sinav': _own,
          'turAdi': 'Sosyal',
          'turMetni': '<p>İnsanlarla çalışmayı seversin.</p>',
          'puan': 87.125,
          'sira': 3,
          'katilimciSayisi': 120,
          'not': '  ',
          'ekAlanlar': [
            {'ad': 'Netler', 'tip': 'SAYI', 'deger': '12.5'},
            {'ad': 'Görüşme', 'tip': 'TARIH', 'deger': '2027-01-31'},
            {'ad': 'Boş', 'tip': 'METIN', 'deger': ''},
          ],
          'genelAciklama': null,
          'raporVar': true,
        }),
      });
      final d = (await service.detail('s1')).dataOrNull!;
      expect((d.typeName, d.score, d.rank, d.participantCount, d.note, d.generalText, d.hasReport), ('Sosyal', 87.125, 3, 120, null, null, true));
      expect(d.fields.map((f) => (f.name, f.type)), [('Netler', ExamFieldType.number), ('Görüşme', ExamFieldType.date)]);
      expect(d.hasOutcome && d.hasRank, isTrue);
    });

    test('yalnız bilgi amaçlı sonuç: puan ve sıra yok', () async {
      final (service, _) = await _service({
        'GET /api/v1/sinav-sonuclarim/s1': (200, {'sinav': _own, 'ekAlanlar': <Object>[], 'raporVar': false, 'sira': 2}),
      });
      final d = (await service.detail('s1')).dataOrNull!;
      expect((d.hasOutcome, d.hasRank, d.hasReport), (false, false, false));
    });

    test('görülemeyen sonuç 404', () async {
      final (service, _) = await _service({});
      final r = await service.detail('yok');
      expect(r, isA<Failure<ExamResultDetail>>().having((f) => f.error, 'error', isA<NotFoundException>()));
    });

    test('rapor adresi yalnız https kabul edilir', () async {
      final (ok, _) = await _service({
        'GET /api/v1/sinav-sonuclarim/s1/rapor': (200, {'adres': 'https://depo.test/rapor.pdf?imza=1'}),
      });
      expect((await ok.reportUrl('s1')).dataOrNull, Uri.parse('https://depo.test/rapor.pdf?imza=1'));
      for (final bad in ['http://depo.test/r.pdf', 'javascript:alert(1)', '']) {
        final (service, _) = await _service({
          'GET /api/v1/sinav-sonuclarim/s1/rapor': (200, {'adres': bad}),
        });
        expect(await service.reportUrl('s1'), isA<Failure<Uri>>(), reason: bad);
      }
    });
  });

  group('ViewModel', () {
    late _MockRepo repo;
    setUp(() => repo = _MockRepo());

    test('boş liste boş durumdur', () async {
      when(repo.results).thenAnswer((_) async => const Success([]));
      final vm = ExamResultsViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<ExamResult>>>());
    });

    test('404 "bulunamadı", ağ hatası değil', () async {
      when(() => repo.detail('s1')).thenAnswer((_) async => const Failure(NotFoundException()));
      final vm = ExamResultDetailViewModel(repo, 's1');
      await vm.load();
      expect(vm.notFound, isTrue);

      when(() => repo.detail('s1')).thenAnswer((_) async => const Failure(NetworkException()));
      await vm.load();
      expect(vm.notFound, isFalse);
    });
  });

  test('biçim: puan yuvarlanmaz, ek alan sayı ve tarihi dile göre', () {
    expect(ExamResultFormat.number(87.125), '87,125');
    expect(ExamResultFormat.number(1250), '1.250');
    expect(ExamResultFormat.field(const ExamResultField(name: 'n', type: ExamFieldType.number, value: '12.5'), 'tr'), '12,5');
    expect(ExamResultFormat.field(const ExamResultField(name: 't', type: ExamFieldType.date, value: '2027-01-31'), 'tr'), '31 Ocak 2027');
    expect(ExamResultFormat.field(const ExamResultField(name: 't', type: ExamFieldType.date, value: 'yakında'), 'tr'), 'yakında');
  });

  test('bildirim ve site bağlantısı Sınav Sonuçlarım\'a açılır; ekran oturum ister, çocuğa açıktır', () {
    const target = '/hesabim/sinav-sonuclari';
    expect(routeForLink(NotificationMappers.link({'olayKodu': 'SINAV_SONUCU_ACIKLANDI', 'hedefBaglanti': target})!), Routes.examResults);
    expect(PushPayload.routeForTarget(target), Routes.examResults);
    expect(routeForLink(HomeContentMappers.linkFor(target)), Routes.examResults);
    expect(routeForLink(HomeContentMappers.linkFor('$target/s1')), Routes.examResult('s1'));
    expect(Routes.isProtected(Routes.examResults), isTrue);
    expect(Routes.isProtected(Routes.examResult('s1')), isTrue);
    expect(ChildAccessPolicy.ruleFor(Routes.examResults), isNull);
    expect(ChildAccess.adult.isChild, isFalse);
  });

  group('ekran', () {
    late _MockRepo repo;
    late UiPrefsController prefs;
    final launched = <Uri>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = UiPrefsController(await CacheStore.create());
      repo = _MockRepo();
      // Ayrıntıya doğrudan gelince altında liste de kurulur.
      when(repo.results).thenAnswer((_) async => const Success([]));
      launched.clear();
      await sl.reset();
      sl.registerSingleton<ExamResultRepository>(repo);
    });
    tearDown(sl.reset);

    // Boş durum maskotu sürekli hareket eder: pumpAndSettle bitmez.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> pump(WidgetTester tester, String location, {bool launches = true}) async {
      final router = GoRouter(
        initialLocation: location,
        routes: [
          GoRoute(
            path: Routes.examResults,
            builder: (_, _) => const ExamResultsView(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, s) => ExamResultDetailView(
                  id: s.pathParameters['id']!,
                  launcher: (u) async {
                    launched.add(u);
                    return launches;
                  },
                ),
              ),
            ],
          ),
          GoRoute(path: Routes.applications, builder: (_, _) => const Text('başvurular')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<UiPrefsController>.value(
          value: prefs,
          child: MaterialApp.router(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('liste: kimin sonucu olduğu yazar, dokununca ayrıntı açılır', (tester) async {
      when(repo.results).thenAnswer((_) async => Success([ExamResult.fromJson(_own), ExamResult.fromJson(_childs)]));
      when(() => repo.detail('s2')).thenAnswer((_) async => Success(ExamResultDetail(exam: ExamResult.fromJson(_childs), typeName: 'Araştırmacı')));
      await pump(tester, Routes.examResults);

      expect(find.text('Mesleki Rehberlik Testi'), findsOneWidget);
      expect(find.text('20 Aralık 2026 · Merinos Gençlik Merkezi'), findsNWidgets(2));
      expect(find.text('Kendi sonucun'), findsOneWidget);
      expect(find.text('Çocuğun: Deniz Su'), findsOneWidget);

      await tester.tap(find.text('Deneme Sınavı'));
      await tester.pumpAndSettle();
      expect(find.text('Araştırmacı'), findsOneWidget);
    });

    testWidgets('boş liste Başvurularım\'a yönlendirir', (tester) async {
      when(repo.results).thenAnswer((_) async => const Success([]));
      await pump(tester, Routes.examResults);
      expect(find.text('Henüz sınav sonucun yok'), findsOneWidget);
      await tester.tap(find.text('Başvurularım'));
      await settle(tester);
      expect(find.text('başvurular'), findsOneWidget);
    });

    testWidgets('ayrıntı: dolu alanlar çizilir, rapor adresi her dokunuşta yeniden istenir', (tester) async {
      when(() => repo.detail('s1')).thenAnswer(
        (_) async => Success(
          ExamResultDetail(
            exam: ExamResult.fromJson(_own),
            typeName: 'Sosyal',
            typeText: '<p>İnsanlarla çalışmayı seversin.</p>',
            score: 87.5,
            rank: 3,
            participantCount: 120,
            note: 'Görüşmeye bekleniyorsun.',
            fields: const [ExamResultField(name: 'Netler', type: ExamFieldType.number, value: '12.5')],
            generalText: '<p>Sonuçlar bilgi amaçlıdır.</p>',
            hasReport: true,
          ),
        ),
      );
      when(() => repo.reportUrl('s1')).thenAnswer((_) async => Success(Uri.parse('https://depo.test/r.pdf')));
      // Uzun ekran: liste görünmeyen kartı kurmaz.
      await tester.binding.setSurfaceSize(const Size(393, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pump(tester, Routes.examResult('s1'));

      for (final text in ['Sosyal', '87,5', '120 katılımcı arasında 3.', 'Görüşmeye bekleniyorsun.', 'Sana özel not', 'Diğer bilgiler', 'Genel açıklama']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('İnsanlarla çalışmayı seversin.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Netler: 12,5', findRichText: true), findsOneWidget);

      final open = find.text('Raporu aç');
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      verify(() => repo.reportUrl('s1')).called(2);
      expect(launched, [Uri.parse('https://depo.test/r.pdf'), Uri.parse('https://depo.test/r.pdf')]);
    });

    testWidgets('ayrıntı: kapalı alanların başlığı ve rapor düğmesi yok', (tester) async {
      when(() => repo.detail('s1')).thenAnswer((_) async => Success(ExamResultDetail(exam: ExamResult.fromJson(_own), typeName: 'Sosyal')));
      await pump(tester, Routes.examResult('s1'));
      for (final text in ['Puan', 'Sıra', 'Sana özel not', 'Diğer bilgiler', 'Genel açıklama', 'Raporu aç']) {
        expect(find.text(text), findsNothing, reason: text);
      }
    });

    testWidgets('rapor açılamazsa uyarı çıkar', (tester) async {
      when(() => repo.detail('s1')).thenAnswer((_) async => Success(ExamResultDetail(exam: ExamResult.fromJson(_own), hasReport: true)));
      when(() => repo.reportUrl('s1')).thenAnswer((_) async => const Failure(NotFoundException(code: 'sonuc.rapor_yok')));
      await pump(tester, Routes.examResult('s1'));
      await tester.tap(find.text('Raporu aç'));
      await tester.pumpAndSettle();
      expect(find.text('Rapor açılamadı. Tekrar dene.'), findsOneWidget);
      expect(launched, isEmpty);
    });

    testWidgets('yayından kalkan sonuç: "Sonuç bulunamadı"', (tester) async {
      when(() => repo.detail('s9')).thenAnswer((_) async => const Failure(NotFoundException()));
      await pump(tester, Routes.examResult('s9'));
      expect(find.text('Sonuç bulunamadı'), findsOneWidget);
    });
  });
}
