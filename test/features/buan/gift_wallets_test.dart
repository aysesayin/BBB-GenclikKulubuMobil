import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/data/services/buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_account_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/gift_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/gift_wallet_codes.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/gift_wallet_selector.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/point_movements/widgets/point_movement_row.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Kimin puanıyla?" (sözleşme `mobil-cocuk-profili.md` §6.5): eşleme, canlı uç, mock fixture'ları, seçim bileşeni ve
/// çocuğun puan hareketindeki "Velin kullandı".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GiftMappers.wallets', () {
    test('harcanabilir null → bilinmiyor; merkezHesabiVar false seçilemez', () {
      final w = GiftMappers.wallets({
        'cocukCuzdaniAcik': true,
        'kendi': {'bakiye': 1000, 'rezerve': 200, 'harcanabilir': 800},
        'cocuklar': [
          {'cocukId': 'c-1', 'ad': 'Ela', 'harcanabilir': 0, 'merkezHesabiVar': true},
          {'cocukId': 'c-2', 'ad': 'Can', 'harcanabilir': null, 'merkezHesabiVar': true},
          {'cocukId': 'c-3', 'ad': 'Deniz', 'harcanabilir': null, 'merkezHesabiVar': false},
        ],
      });
      expect(w.childWalletsOpen, isTrue);
      expect(w.ownSpendable, 800);
      expect(w.children.map((c) => (c.childId, c.name, c.spendable, c.hasCentralAccount)), [
        ('c-1', 'Ela', 0, true),
        ('c-2', 'Can', null, true),
        ('c-3', 'Deniz', null, false),
      ]);
      expect(w.selectable.map((c) => c.childId), ['c-1', 'c-2']);
    });

    test('cocukCuzdaniAcik false ya da boş liste → seçim yok', () {
      final closed = GiftMappers.wallets({
        'cocukCuzdaniAcik': false,
        'kendi': {'harcanabilir': 5},
        'cocuklar': [
          {'cocukId': 'c-1', 'ad': 'Ela', 'harcanabilir': 10, 'merkezHesabiVar': true},
        ],
      });
      expect(closed.childWalletsOpen, isFalse);
      expect(closed.children, isEmpty);
      expect(closed.selectable, isEmpty);
      expect(GiftMappers.wallets({'cocukCuzdaniAcik': true, 'kendi': null, 'cocuklar': []}).selectable, isEmpty);
      expect(GiftMappers.wallets(const {}).ownSpendable, isNull);
    });

    test('puan hareketi: ebeveynKullandi (harcama ve iadesi)', () {
      PointMovement m(Map<String, dynamic> extra) =>
          BuanAccountMappers.movement({'id': 'a', 'tip': 'Harcama', 'tutar': -300, 'zaman': '2026-12-10T08:00:00Z', ...extra});
      expect(m({'ebeveynKullandi': true}).parentUsed, isTrue);
      expect(m({'tip': 'Ters', 'tutar': 300, 'ebeveynKullandi': true}).parentUsed, isTrue);
      expect(m({}).parentUsed, isFalse, reason: 'eski yanıtta alan yok');
    });
  });

  group('canlı uç', () {
    late List<RequestOptions> calls;

    Future<LiveBuanService> service(Map<String, Object Function(RequestOptions)> routes) async {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              calls.add(o);
              h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: routes['${o.method} ${o.path}']!(o)), true);
            },
          ),
        );
      return LiveBuanService(DioClient(dio: dio, cache: await CacheStore.create(), envelope: false));
    }

    test('GET hediye-cuzdanlarim', () async {
      final svc = await service({
        'GET /hediye-cuzdanlarim': (_) => {
          'cocukCuzdaniAcik': true,
          'kendi': {'bakiye': 1, 'rezerve': 0, 'harcanabilir': 1},
          'cocuklar': [
            {'cocukId': 'c-1', 'ad': 'Ela', 'harcanabilir': 900, 'merkezHesabiVar': true},
          ],
        },
      });
      final w = (await svc.giftWallets()).dataOrNull!;
      expect(w.selectable.single.spendable, 900);
    });

    test('al: çocuk seçiliyken gövdede cuzdanSahibiCocukId; kalanBakiye çocuğun', () async {
      final svc = await service({
        'POST /hediyeler/h1/al': (_) => {
          'talep': {'id': 't1', 'hediyeAdi': 'Bilet', 'teslimTuru': 'Kod', 'puan': 250, 'durum': 'TeslimEdildi', 'kod': 'K-1'},
          'kalanBakiye': 650,
          'tekrar': false,
        },
      });
      final r = (await svc.redeem('h1', idempotencyKey: 'k-1', childId: 'c-1')).dataOrNull!;
      expect((r.code, r.balance), ('K-1', 650));
      expect(calls.single.data, {'teslimAdresi': null, 'cuzdanSahibiCocukId': 'c-1'});
      expect(calls.single.headers['Idempotency-Key'], 'k-1');

      await svc.redeem('h1', idempotencyKey: 'k-2');
      expect((calls.last.data as Map).containsKey('cuzdanSahibiCocukId'), isFalse, reason: 'kendi puanı');
    });
  });

  group('mock fixture\'ları', () {
    late Duration latency;
    late BuanService svc;

    setUp(() async {
      latency = ApiConfig.mockLatency;
      ApiConfig.mockLatency = Duration.zero;
      SharedPreferences.setMockInitialValues({});
      svc = BuanService(
        DioClient(
          dio: Dio(BaseOptions(baseUrl: 'https://mock.test'))..interceptors.add(MockInterceptor()),
          cache: await CacheStore.create(),
        ),
      );
    });

    tearDown(() {
      ApiConfig.mockLatency = latency;
      BuanService.mockChildOutcome = null;
    });

    test('iki çocuk: biri bakiyeli seçilebilir, biri Bursa Hesabı\'na bağlı değil', () async {
      final w = (await svc.giftWallets()).dataOrNull!;
      expect(w.children.map((c) => (c.name, c.spendable, c.hasCentralAccount)), [('Ela', 9200, true), ('Deniz', null, false)]);
      expect(w.selectable.single.childId, 'chd-ela');
    });

    test('çocuğun cüzdanıyla başarı ve hata kodları', () async {
      final ok = (await svc.redeem('rwd-teleferik', idempotencyKey: 'k', childId: 'chd-ela')).dataOrNull!;
      expect(ok.balance, 1200);
      for (final (outcome, code) in [
        ('not-selectable', GiftWalletCodes.notSelectable),
        ('not-found', GiftWalletCodes.childNotFound),
        ('no-central', GiftWalletCodes.childNoCentral),
        ('no-permission', GiftWalletCodes.noPermission),
        ('closed', GiftWalletCodes.closed),
        ('insufficient', GiftWalletCodes.insufficient),
        ('key-conflict', GiftWalletCodes.keyConflict),
      ]) {
        BuanService.mockChildOutcome = outcome;
        final r = await svc.redeem('rwd-teleferik', idempotencyKey: 'k', childId: 'chd-ela');
        expect((r as Failure).error.code, code, reason: outcome);
      }
    });
  });

  group('arayüz', () {
    setUpAll(() => initializeDateFormatting('tr'));

    Widget app(Widget child, {Locale locale = const Locale('tr')}) => MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('seçim: kendi puanı ilk ve varsayılan; bakiye ya da "Bakiye okunamadı"; yetmiyor uyarısı', (tester) async {
      String? picked = 'unset';
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          GiftWalletSelector(
            ownSpendable: 12450,
            children: const [
              GiftChildWallet(childId: 'c-1', name: 'Ela', spendable: 300, hasCentralAccount: true),
              GiftChildWallet(childId: 'c-2', name: 'Can', hasCentralAccount: true),
            ],
            selectedChildId: null,
            notEnough: true,
            onSelect: (id) => picked = id,
          ),
        ),
      );
      expect(find.text('Kimin puanıyla?'), findsOneWidget);
      expect(find.text('Kendi puanım'), findsOneWidget);
      expect(find.text('12.450 BU\'AN harcanabilir'), findsOneWidget);
      expect(find.text('300 BU\'AN harcanabilir'), findsOneWidget);
      expect(find.text('Bakiye okunamadı'), findsOneWidget);
      expect(find.text('Bu cüzdandaki BU\'AN yetmiyor'), findsOneWidget);
      expect(find.textContaining('"Velin kullandı"'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Kendi puanım')).dy,
        lessThan(tester.getTopLeft(find.text('Ela')).dy),
        reason: 'site sırası: önce kendi puanı',
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('gift-wallet-own'))),
        containsSemantics(hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('gift-wallet-c-1'))),
        containsSemantics(hasCheckedState: true, isChecked: false, isInMutuallyExclusiveGroup: true),
      );
      await tester.tap(find.text('Ela'));
      expect(picked, 'c-1');
      await tester.tap(find.text('Kendi puanım'));
      expect(picked, isNull);
      semantics.dispose();
    });

    testWidgets('İngilizce metinler sitedekiyle aynı', (tester) async {
      await tester.pumpWidget(
        app(
          GiftWalletSelector(
            ownSpendable: null,
            children: const [GiftChildWallet(childId: 'c-1', name: 'Ela', spendable: 5, hasCentralAccount: true)],
            selectedChildId: 'c-1',
            onSelect: (_) {},
          ),
          locale: const Locale('en'),
        ),
      );
      expect(find.text('Whose points?'), findsOneWidget);
      expect(find.text('My points'), findsOneWidget);
      expect(find.text('Balance could not be read'), findsOneWidget);
      expect(find.text('5 BU\'AN available'), findsOneWidget);
    });

    testWidgets('çocuğun puan hareketi: "Velin kullandı"', (tester) async {
      final at = DateTime(2026, 12, 10, 11, 0);
      await tester.pumpWidget(
        app(
          Column(
            children: [
              PointMovementRow(
                movement: PointMovement(id: 'a', type: PointMovementType.spend, amount: -300, title: 'Teleferik', parentUsed: true, at: at),
              ),
              PointMovementRow(
                movement: PointMovement(id: 'b', type: PointMovementType.refund, amount: 300, parentUsed: true, at: at),
              ),
              PointMovementRow(
                movement: PointMovement(id: 'c', type: PointMovementType.spend, amount: -50, title: 'Kitap', at: at),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Hediye harcaması · Velin kullandı · 11:00', findRichText: true), findsOneWidget);
      expect(find.text('Velin kullandı · 11:00', findRichText: true), findsOneWidget, reason: 'başlıksız iade');
      expect(find.text('Hediye harcaması · 11:00', findRichText: true), findsOneWidget);
    });
  });
}
