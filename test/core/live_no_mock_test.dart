import 'dart:collection';
import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/error_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/state_views.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/welcome_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı modda mock veri hiçbir yoldan gösterilmez: istek "henüz yok" hatasıyla döner, ekran "Çok yakında" çizer,
/// karşılığı olmayan bölümler ortak sayfaya yönlenir, demo vaatleri (BUAN / indirim) gizlenir.
void main() {
  late ApiBackend backend;
  setUp(() => backend = ApiConfig.backend);
  tearDown(() => ApiConfig.backend = backend);

  Future<DioClient> mockClient(_OneFile files) async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://mock.test/api/v1'))
      ..interceptors.addAll([MockInterceptor(files: files), ErrorInterceptor()]);
    return DioClient(dio: dio, cache: await CacheStore.create());
  }

  group('MockInterceptor canlı modda', () {
    test('mock dosyası olsa bile UnavailableException döner', () async {
      ApiConfig.backend = ApiBackend.live;
      final bundle = _OneFile('assets/mock/buan.wallet.json', {'success': true, 'data': {'balance': 12450}});
      final r = await (await mockClient(bundle)).get('/buan/wallet', parse: Json.map);
      expect(r, isA<Failure<Map<String, dynamic>>>());
      expect((r as Failure).error, isA<UnavailableException>());
      expect(bundle.reads, 0);
    });

    test('mock modunda dosya yine okunur', () async {
      ApiConfig.backend = ApiBackend.mock;
      final useMock = ApiConfig.useMock;
      final latency = ApiConfig.mockLatency;
      ApiConfig.useMock = true;
      ApiConfig.mockLatency = Duration.zero;
      addTearDown(() {
        ApiConfig.useMock = useMock;
        ApiConfig.mockLatency = latency;
      });
      final bundle = _OneFile('assets/mock/buan.wallet.json', {'success': true, 'data': {'balance': 12450}});
      final r = await (await mockClient(bundle)).get('/buan/wallet', parse: Json.map);
      expect(r.dataOrNull?['balance'], 12450);
    });
  });

  group('Routes.isLiveUnavailable', () {
    test('karşılığı olmayan bölümler', () {
      for (final p in ['/firsatlar', '/firsatlar/cuzdan', '/firsat/x', '/firsat/x/yakalandi',
        '/buan', '/buan/lig', '/buan/quiz']) {
        expect(Routes.isLiveUnavailable(p), isTrue, reason: p);
      }
    });

    test('canlı bölümler etkilenmez', () {
      for (final p in [Routes.home, Routes.events, Routes.pools, Routes.sportsSchools, Routes.applications, Routes.profile,
        Routes.notifications, Routes.search, Routes.event('e1'), Routes.place('p1'), Routes.purchase, Routes.card, Routes.turnstile,
        Routes.map, Routes.surveys, Routes.survey('s1'), Routes.qrScan, Routes.games, '/oyun/gunun-kelimesi',
        Routes.story('firsat-o1')]) {
        expect(Routes.isLiveUnavailable(p), isFalse, reason: p);
      }
    });
  });

  group('LiveAppService', () {
    Future<LiveAppService> service(Object? texts) async {
      SharedPreferences.setMockInitialValues({});
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
        ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: texts))));
      return LiveAppService(DioClient(dio: dio, cache: await CacheStore.create(), envelope: false));
    }

    test('yapılandırma sabit: bakım yok, bonus 0', () async {
      final svc = await service(const <Object>[]);
      final c = (await svc.config()).dataOrNull!;
      expect(c.welcomeBonus, 0);
      expect(c.onboardingBonus, 0);
      expect(svc.defaults, LiveAppService.liveConfig);
    });

    test('yasal metin onay-metinleri içinden türe göre (en yeni sürüm); sayısal tip de çözülür', () async {
      final svc = await service([
        {'tip': 'KVKK', 'surum': 1, 'baslik': 'KVKK Açık Rıza', 'icerik': 'eski'},
        {'tip': 'KVKK', 'surum': 2, 'baslik': 'KVKK Açık Rıza', 'icerik': 'yeni'},
        {'tip': 'AYDINLATMA', 'surum': 1, 'baslik': 'Aydınlatma', 'icerik': 'aydınlatma'},
        {'tip': 4, 'surum': 1, 'baslik': 'Şartlar', 'icerik': 'şartlar'},
      ]);
      // Panelde KVKK türü açık rıza metnidir; "KVKK Aydınlatma Metni" AYDINLATMA türünden okunur.
      expect((await svc.legalText('consent')).dataOrNull, 'yeni');
      expect((await svc.legalText('explicit-consent')).dataOrNull, 'yeni');
      expect((await svc.legalText('kvkk')).dataOrNull, 'aydınlatma');
      expect((await svc.legalText('terms')).dataOrNull, 'şartlar');
      expect((await svc.legalText('privacy')).errorOrNull, isA<UnavailableException>());
      expect((await svc.legalText('bilinmeyen')).errorOrNull, isA<UnavailableException>());
    });

    test('yasal metin icerik temizlenmiş HTML (0.44.0): ham döner; görünür metinsiz gövde yayınlanmamış sayılır', () async {
      final svc = await service([
        {'tip': 'KVKK', 'surum': 1, 'icerik': '<p>Açık <strong>rıza</strong><br>metni</p>'},
        {'tip': 'AYDINLATMA', 'surum': 1, 'icerik': '<p></p>'},
      ]);
      expect((await svc.legalText('consent')).dataOrNull, '<p>Açık <strong>rıza</strong><br>metni</p>');
      expect((await svc.legalText('kvkk')).errorOrNull, isA<UnavailableException>());
    });
  });

  test('karşılama etiketleri: canlıda indirim / BUAN vaatleri çıkarılır', () {
    const raw = 'Uludağ Kampı|%40 İndirim|+2.000 BUAN|Konser|Yüzme';
    expect(WelcomeViewModel.tagsFor(raw, live: true), ['Uludağ Kampı', 'Konser', 'Yüzme']);
    expect(WelcomeViewModel.tagsFor(raw, live: false), hasLength(5));
  });

  testWidgets('ErrorStateView: UnavailableException → genel hata ve tekrar dene, "Yakında" yok (11 Ara 2026)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: ErrorStateView(error: const UnavailableException(), onRetry: () async {})),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bir şeyler ters gitti'), findsOneWidget);
    expect(find.text('Bu bölüm şu an kullanılamıyor.'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(find.textContaining('akında'), findsNothing);
  });
}

/// Tek mock dosyası sunan asset paketi; kaç kez okunduğunu sayar.
/// Tek mock dosyası; içeriğin kaç kez okunduğunu sayar (varlık denetimi okuma sayılmaz).
class _OneFile extends MapView<String, String> {
  _OneFile(String path, Map<String, Object?> json) : super({path: jsonEncode(json)});

  int reads = 0;

  @override
  String? operator [](Object? key) {
    reads++;
    return super[key];
  }
}
