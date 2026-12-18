// Tenis sayfası: tesislere göre kartlar, önce kaydı açıklar; satırda gün/saat, ücret ve kayıt rozeti (18 Ara 2026).
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view/tennis_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view_model/tennis_view_model.dart';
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

    testWidgets('fotoğraflı giriş, tesis kartı, satırda tarih/saat, ücret ve son gün', (tester) async {
      when(repo.tennisProducts).thenAnswer(
        (_) async => Success([
          TennisProduct(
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
          ),
        ]),
      );
      sl.registerSingleton<FacilityRepository>(repo);
      addTearDown(() => sl.unregister<FacilityRepository>());
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider<UiPrefsController>.value(
          value: prefs,
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const TennisView(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Kortlar ve dersler'), findsOneWidget);
      expect(find.text('1 programda kayıt açık'), findsOneWidget);
      expect(find.text('Hüdavendigar Spor Tesisleri'), findsOneWidget);
      expect(find.text('Osmangazi'), findsOneWidget); // fotoğraftaki çipte
      expect(find.text('Açık Kort · 18+ yaş · Saatlik'), findsOneWidget);
      expect(find.text('15 Ara Sal · 08:00–22:00'), findsOneWidget);
      expect(find.text('Kayıt açık · son gün 16 Oca'), findsOneWidget);
      expect(find.text('seans'), findsOneWidget);
      verifyNever(() => repo.sportsCatalog()); // yaşa bağlı ürün yok → Spor Okulları katalogu istenmez
      expect(tester.takeException(), isNull);
    });
  });
}
