// Tenis sayfası: tesislere göre kartlar, önce kaydı açıklar; satırda gün/saat, ücret ve kayıt rozeti (18 Ara 2026).
// Fotoğraflı giriş kartı canlıda da çizilir, kort / ders süzgeci yalnız ikisi de varken görünür (30 Ara 2026).
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/sport_photos.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view/tennis_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view_model/tennis_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/widgets/tennis_hero.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'svc_fixtures.dart';

const _open = RegistrationStatus(code: RegistrationCode.open);

TennisProduct _p(String id, {String facilityId = 'h', RegistrationStatus? reg}) => TennisProduct(
  id: id,
  itemId: id,
  name: id,
  facilityId: facilityId,
  facility: facilityId == 'h' ? 'Hüdavendigar Spor Tesisleri' : (facilityId.isEmpty ? '' : 'Acemler'),
  registration: reg,
);

void main() {
  late MockFacilityRepository repo;

  setUp(() => repo = MockFacilityRepository());

  group('TennisViewModel', () {
    test('kaydı açık olan önce, sonra açılacak, en sonda kapalı; tesis sırası da öyle, tesissiz en sonda', () async {
      when(repo.tennisProducts).thenAnswer(
        (_) async => Success([
          _p('kapali', facilityId: 'a', reg: const RegistrationStatus(code: RegistrationCode.closed)),
          _p('tesissiz', facilityId: '', reg: _open),
          _p('acilacak', reg: const RegistrationStatus(code: RegistrationCode.notYetOpen)),
          _p('acik', reg: _open),
          _p('dolu', reg: const RegistrationStatus(code: RegistrationCode.open, occupancy: Occupancy.full)),
        ]),
      );
      final vm = TennisViewModel(repo);
      await vm.load();
      expect(vm.visible(null).map((p) => p.id), ['tesissiz', 'acik', 'acilacak', 'kapali', 'dolu']);
      final places = vm.places(null);
      expect(places.map((t) => t.id), ['h', 'a', '']);
      expect(places.first.items.map((p) => p.id), ['acik', 'acilacak', 'dolu']);
    });

    test('kort mu ders mi: sunucunun tenis kategorileri; tanınmayan adda seansla satılan kort sayılır', () {
      bool court(String category, {bool sessionSale = false}) =>
          TennisViewModel.isCourt(TennisProduct(id: 'x', itemId: 'x', name: 'x', category: category, sessionSale: sessionSale));
      for (final c in ['Açık Kort', 'Kapalı Kort', 'Toprak Kort', 'Kort Kirası', 'Kort Kiralama']) {
        expect(court(c), isTrue, reason: c);
      }
      for (final c in ['Kort Tenis Özel Ders', 'Özel Ders', 'Yetişkin Kursu', 'Takım Alt Yapı', 'Pickleball']) {
        expect(court(c, sessionSale: true), isFalse, reason: c);
      }
      expect((court('Outdoor court', sessionSale: true), court('Adult course')), (true, false));
      expect(TennisViewModel.isCourt(_p('3. Açık Kort Kiralama')), isTrue); // kategori yoksa addan
    });

    test('süzgeç: kort / ders ayrılır, boş kalan tesis çıkar; tek tür varken süzgeç yok ve etkisiz', () async {
      final court = _p('Açık kort', reg: _open), lesson = _p('Yetişkin kursu', facilityId: 'a', reg: _open);
      when(repo.tennisProducts).thenAnswer((_) async => Success([court, lesson]));
      final vm = TennisViewModel(repo);
      await vm.load();
      List<String> ids() => [for (final t in vm.places(null)) ...t.items.map((p) => p.id)];
      expect((vm.hasFilter(null), vm.filter(null)), (true, TennisFilter.all));
      expect(ids(), ['Açık kort', 'Yetişkin kursu']);
      vm.setFilter(TennisFilter.courts);
      expect(ids(), ['Açık kort']);
      vm.setFilter(TennisFilter.lessons);
      expect(ids(), ['Yetişkin kursu']);

      when(repo.tennisProducts).thenAnswer((_) async => Success([court]));
      await vm.load();
      expect((vm.hasFilter(null), vm.filter(null)), (false, TennisFilter.all));
      expect(ids(), ['Açık kort']);
    });
  });

  group('TennisView', () {
    late UiPrefsController prefs;

    setUpAll(() async {
      await initializeDateFormatting('tr');
      SharedPreferences.setMockInitialValues({});
      final cache = await CacheStore.create();
      prefs = UiPrefsController(cache);
      // SSS deposu kayıtlı değil → SSS bölümü çizilmez.
      sl.registerSingleton<CacheStore>(cache);
    });

    tearDownAll(sl.reset);

    /// [products] ile Tenis sayfası; [width] ekran eni, [scale] yazı ölçeği.
    Future<void> pump(
      WidgetTester tester,
      List<TennisProduct> products, {
      double width = 393,
      double scale = 1,
      Locale locale = const Locale('tr'),
      ThemeData? theme,
    }) async {
      when(repo.tennisProducts).thenAnswer((_) async => Success(products));
      sl.registerSingleton<FacilityRepository>(repo);
      addTearDown(() => sl.unregister<FacilityRepository>());
      tester.view.physicalSize = Size(width * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider<UiPrefsController>.value(
          value: prefs,
          child: MaterialApp(
            theme: theme ?? AppTheme.light,
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const TennisView(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    }

    final kort = TennisProduct(
      id: 'k',
      itemId: 'k',
      name: '3. Açık Kort Kiralama',
      category: 'Açık Kort',
      facilityId: 'h',
      facility: 'Hüdavendigar Spor Tesisleri',
      district: 'Osmangazi',
      minAge: 18,
      weekdays: const [2],
      start: '08:00',
      end: '22:00',
      slotMinutes: 60,
      firstDay: DateTime(2026, 12, 15),
      lastDay: DateTime(2026, 12, 15),
      price: 300,
      priceUnit: PriceUnit.session,
      registration: RegistrationStatus(code: RegistrationCode.open, salesEnd: DateTime(2027, 1, 16, 2)),
      sessionSale: true,
    );
    const ders = TennisProduct(
      id: 'd',
      itemId: 'd',
      name: 'Yetişkin kursu',
      category: 'Yetişkin Kursu',
      facilityId: 'a',
      facility: 'Acemler BUSKİ Spor Tesisleri',
      registration: _open,
    );

    /// Giriş kartındaki tenis fotoğrafı.
    final heroPhoto = find.descendant(
      of: find.byType(TennisHero),
      matching: find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == SportPhotos.tennisHero,
      ),
    );

    testWidgets('fotoğraflı giriş, tesis kartı, satırda tarih/saat, ücret ve son gün', (tester) async {
      await pump(tester, [kort]);
      expect(find.text('Kortlar ve dersler'), findsOneWidget);
      expect(heroPhoto, findsOneWidget);
      expect(find.text('Hüdavendigar Spor Tesisleri'), findsOneWidget);
      expect(find.text('Osmangazi · 1 programda kayıt açık', findRichText: true), findsOneWidget);
      expect(find.text('Açık Kort · 18+ yaş · Saatlik'), findsOneWidget);
      expect(find.text('15 Ara Sal · 08:00–22:00'), findsOneWidget);
      expect(find.text('Kayıt açık · son gün 16 Oca'), findsOneWidget);
      expect(find.text('seans'), findsOneWidget);
      expect(find.byType(FilterPill), findsNothing); // yalnız kort var
      verifyNever(() => repo.sportsCatalog()); // yaşa bağlı ürün yok → Spor Okulları katalogu istenmez
      expect(tester.takeException(), isNull);
    });

    testWidgets('yedi gün birden "Her gün"; kategori adla aynıysa yinelenmez', (tester) async {
      await pump(tester, [
        const TennisProduct(
          id: 'h',
          itemId: 'h',
          name: 'Açık kort',
          category: 'Açık Kort',
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          start: '08:00',
          end: '22:00',
          slotMinutes: 60,
        ),
      ]);
      expect(find.text('Her gün · 08:00–22:00'), findsOneWidget);
      expect(find.text('Saatlik'), findsOneWidget);
    });

    testWidgets('canlıda da giriş kartının fotoğrafı çizilir (0048 istisnası), öteki gömülü fotoğraflar kapalı', (tester) async {
      ApiConfig.backend = ApiBackend.live;
      addTearDown(() => ApiConfig.backend = ApiBackend.mock);
      await pump(tester, [kort]);
      expect(heroPhoto, findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(SportPhotos.of(sport: 'tenis'), isNull);
    });

    testWidgets('süzgeç: Kort kiralama ve Dersler listeyi ayırır, Tümü geri getirir', (tester) async {
      await pump(tester, [kort, ders]);
      final kortRow = find.text('3. Açık Kort Kiralama'), dersRow = find.text('Yetişkin kursu', skipOffstage: false);
      expect(kortRow, findsOneWidget);
      expect(dersRow, findsOneWidget);
      await tester.tap(find.text('Dersler'));
      await tester.pumpAndSettle();
      expect(kortRow, findsNothing);
      expect(dersRow, findsOneWidget);
      await tester.tap(find.text('Kort kiralama'));
      await tester.pumpAndSettle();
      expect(kortRow, findsOneWidget);
      expect(dersRow, findsNothing);
      await tester.tap(find.text('Tümü'));
      await tester.pumpAndSettle();
      expect(kortRow, findsOneWidget);
      expect(dersRow, findsOneWidget);
    });

    for (final (name, width, scale, locale) in [
      ('dar ekran', 320.0, 1.0, const Locale('tr')),
      ('Kolay Mod yazısı', 360.0, 1.2, const Locale('tr')),
      ('en büyük yazı', 360.0, 2.0, const Locale('de')),
      ('Almanca', 360.0, 1.0, const Locale('de')),
      ('sağdan sola', 393.0, 1.0, const Locale('ar')),
    ]) {
      testWidgets('taşmaz: $name', (tester) async {
        await pump(tester, [kort, ders], width: width, scale: scale, locale: locale, theme: AppTheme.dark);
        expect(tester.takeException(), isNull);
        expect(heroPhoto, findsOneWidget);
        if (scale == 1) {
          // Yan yana düzende yazı fotoğrafın üstüne binmez.
          final text = tester.getRect(find.descendant(of: find.byType(TennisHero), matching: find.byType(Text)).last);
          final hero = tester.getRect(find.byType(TennisHero));
          expect(locale.languageCode == 'ar' ? text.left >= hero.center.dx : text.right <= hero.center.dx, isTrue);
        }
      });
    }
  });
}
