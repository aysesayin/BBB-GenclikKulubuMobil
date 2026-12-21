import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/favorite.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/favorite_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/favorite_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/favorite_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/favorites/view/favorites_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/favorites/view_model/favorites_entry_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/favorites/view_model/favorites_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFavorites extends Mock implements FavoriteRepository {}

class _MockDio extends Mock implements DioClient {}

final _facility = FavoriteItem(
  id: 'f1',
  type: FavoriteType.facility,
  targetId: 'g-tesis',
  name: 'Millet Gençlik Spor Merkezi',
  createdAt: DateTime(2026, 12, 12),
  link: const AppLink(type: 'place', id: 'millet-gsm'),
  subtitle: 'Millet Cd. Nilüfer',
);
final _branch = FavoriteItem(id: 'f2', type: FavoriteType.sportBranch, targetId: 'g-dal', name: 'Voleybol', createdAt: DateTime(2026, 11, 20));
final _gone = FavoriteItem(id: 'f3', type: FavoriteType.program, targetId: 'g-eski', createdAt: DateTime(2026, 6, 2));

void main() {
  setUpAll(() async {
    registerFallbackValue(_facility);
    await initializeDateFormatting('tr');
  });

  setUp(LoadableViewModel.clearMemo);

  group('canlı: FavoriOzeti', () {
    test('ad, tür, tarih; sitedeki yol uygulama sayfasına çevrilir', () {
      final f = FavoriteMappers.item(const {
        'id': 'fav',
        'hedefTipi': 'TESIS',
        'hedefId': 'g-1',
        'olusturmaTarihi': '2026-12-12T09:30:00Z',
        'hedefAdi': 'Millet GSM',
        'hedefYolu': '/tesisler/millet-gsm',
      });
      expect(f.type, FavoriteType.facility);
      expect(f.targetId, 'g-1');
      expect(f.name, 'Millet GSM');
      expect(f.createdAt, DateTime.utc(2026, 12, 12, 9, 30).toLocal());
      expect(f.link, const AppLink(type: 'place', id: 'millet-gsm'));
    });

    test('program ve havuz programı yolu; yolu olmayan ya da karşılığı olmayan açılmaz', () {
      expect(FavoriteMappers.link('/programlar/zumba'), const AppLink(type: 'event', id: 'zumba'));
      expect(FavoriteMappers.link('/havuzlar/mihrapli/p-1'), const AppLink(type: 'sessions', id: 'p-1'));
      expect(FavoriteMappers.link(null), isNull);
      expect(FavoriteMappers.link(''), isNull);
      expect(FavoriteMappers.link('/havuzlar'), isNull); // liste sayfası, kayıt değil
      expect(FavoriteMappers.link('/duyurular/x'), isNull);
      expect(FavoriteMappers.link('https://ornek.com/x'), isNull);
    });

    test('kart alanları (web 4d7cfa53): görsel tam adres, alt bilgi, programda kayıt durumu', () {
      final now = DateTime(2026, 12, 16, 10);
      final f = FavoriteMappers.item(const {
        'id': 'fav',
        'hedefTipi': 'PROGRAM',
        'hedefId': 'p-1',
        'hedefAdi': 'Yetişkin Yüzme',
        'hedefYolu': '/havuzlar/mihrapli/yetiskin-yuzme',
        'yayindaMi': true,
        'gorselUrl': '/api/v1/medya/m-1/icerik?boy=400',
        'altBilgi': 'Yüzme · Mihraplı Havuzu',
        'kayitAlinabilirMi': false,
        'kayitModeli': 'DONEMLIK',
        'kayitDurumu': {'kod': 'HENUZ_BASLAMADI', 'satisBaslangici': '2026-12-20T07:00:00Z', 'acilisaKalanSaniye': 3600},
        'doluluk': 'YER_VAR',
      }, now: now);
      expect(f.published, isTrue);
      expect(f.imageUrl, endsWith('/api/v1/medya/m-1/icerik?boy=400'));
      expect(f.imageUrl, startsWith('http'));
      expect(f.subtitle, 'Yüzme · Mihraplı Havuzu');
      expect(f.link, const AppLink(type: 'sessions', id: 'yetiskin-yuzme')); // ad seans ekranında kimliğe çevrilir
      expect(f.registration?.code, RegistrationCode.notYetOpen);
      expect(f.registration?.opensAt, now.add(const Duration(hours: 1)));

      // Tesiste kayıt durumu yok; eski sunucu (alan yok) adla yayında sayılır.
      final old = FavoriteMappers.item(const {'id': 'f', 'hedefTipi': 'TESIS', 'hedefId': 't', 'hedefAdi': 'GSM', 'hedefYolu': '/tesisler/gsm'});
      expect(old.published, isTrue);
      expect(old.registration, isNull);
      expect(old.imageUrl, isNull);
    });

    test('yayında olmayan hedef: ad kalabilir ama kart alanları ve bağlantı yok', () {
      final f = FavoriteMappers.item(const {
        'id': 'fav',
        'hedefTipi': 'PROGRAM',
        'hedefId': 'p-1',
        'hedefAdi': 'Eski Kurs',
        'hedefYolu': '/programlar/eski-kurs',
        'yayindaMi': false,
        'gorselUrl': null,
        'kayitAlinabilirMi': null,
      });
      expect(f.published, isFalse);
      expect(f.name, 'Eski Kurs');
      expect(f.link, isNull);
      expect(f.registration, isNull);
    });

    test('fırsat (FIRSAT): slug adresi fırsat detayını açar; yayından kalkan adıyla kalır, açılmaz', () {
      final f = FavoriteMappers.item(const {
        'id': 'fav',
        'hedefTipi': 'FIRSAT',
        'hedefId': 'o-1',
        'hedefAdi': 'Kahve %20 indirim',
        'hedefYolu': '/firsatlar/kahve-indirimi',
        'yayindaMi': true,
      });
      expect(f.type, FavoriteType.opportunity);
      expect(f.link, const AppLink(type: 'opportunitySlug', id: 'kahve-indirimi'));
      expect(Routes.opportunityBySlug('kahve-indirimi'), '/firsat/adres/kahve-indirimi');

      final gone = FavoriteMappers.item(const {
        'id': 'fav2',
        'hedefTipi': 'FIRSAT',
        'hedefId': 'o-2',
        'hedefAdi': 'Biten Fırsat',
        'hedefYolu': null,
        'yayindaMi': false,
      });
      expect(gone.published, isFalse);
      expect(gone.name, 'Biten Fırsat');
      expect(gone.link, isNull);
    });

    test('silinmiş hedef: ad null, satır açılmaz', () {
      final f = FavoriteMappers.item(const {'id': 'fav', 'hedefTipi': 'egitmen', 'hedefId': 'g', 'hedefAdi': null, 'hedefYolu': null});
      expect(f.type, FavoriteType.instructor);
      expect(f.name, isNull);
      expect(f.link, isNull);
      expect(f.published, isFalse);
    });
  });

  group('mock', () {
    test('users.me.favorites.json modele uyar; bağlantılar uygulama sayfası', () {
      final json = jsonDecode(File('assets/mock/users.me.favorites.json').readAsStringSync()) as Map<String, dynamic>;
      final items = Json.list(json['data'], FavoriteItem.fromJson);
      expect(items, hasLength(5));
      expect(items.first.link, const AppLink(type: 'place', id: 'plc-millet-gsm'));
      expect(items.where((f) => f.name == null), hasLength(1));
      expect(items.where((f) => f.link == null), hasLength(2));
      expect(items.every((f) => f.createdAt != null), isTrue);
    });

    test('aç/kapa istemcide: çıkar, sonra geri ekle', () async {
      final service = FavoriteService(_MockDio());
      expect((await service.toggle('TESIS', 'plc-1')).dataOrNull, isFalse);
      expect((await service.toggle('TESIS', 'plc-1')).dataOrNull, isTrue);
    });
  });

  group('FavoritesViewModel', () {
    late _MockFavorites repo;
    late FavoritesViewModel vm;

    setUp(() {
      repo = _MockFavorites();
      when(repo.mine).thenAnswer((_) async => Success([_facility, _branch, _gone]));
      vm = FavoritesViewModel(repo);
    });

    test('liste yüklenir; boş liste boş durum', () async {
      await vm.load();
      expect(vm.state.dataOrNull, [_facility, _branch, _gone]);

      when(repo.mine).thenAnswer((_) async => const Success(<FavoriteItem>[]));
      final empty = FavoritesViewModel(repo);
      await empty.load();
      expect(empty.state, isA<ViewEmpty<List<FavoriteItem>>>());
    });

    test('türe göre gruplar sabit sırayla (tesis, program, eğitmen, branş); grupta en yeni üstte; sekme', () async {
      final older = FavoriteItem(id: 'f4', type: FavoriteType.facility, targetId: 'g4', name: 'Eski Tesis', createdAt: DateTime(2026, 1, 1));
      when(repo.mine).thenAnswer((_) async => Success([_branch, older, _gone, _facility]));
      await vm.load();
      expect(vm.groups.map((g) => g.type), [FavoriteType.facility, FavoriteType.program, FavoriteType.sportBranch]);
      expect(vm.groups.first.items, [_facility, older]);
      expect(vm.showTabs, isTrue);
      expect(vm.tab, isNull);
      expect(vm.visibleGroups, hasLength(3));

      vm.setTab(FavoriteType.sportBranch);
      expect(vm.visibleGroups.single.items, [_branch]);

      // Seçili türün son favorisi çıkınca Tümü'ne düşer; tek tür kalınca şerit yok.
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await vm.remove(_branch);
      expect(vm.tab, isNull);
      await vm.remove(_gone);
      expect(vm.showTabs, isFalse);
    });

    test('fırsat grubu en sonda (site sırası); bildirimden gelen ?tur=firsat sekmesi seçili açılır', () async {
      final deal = FavoriteItem(id: 'f9', type: FavoriteType.opportunity, targetId: 'o-1', name: 'Kahve', createdAt: DateTime(2026, 12, 19));
      when(repo.mine).thenAnswer((_) async => Success([deal, _facility, _branch]));
      final tabbed = FavoritesViewModel(repo, initialTab: FavoriteType.byTab['firsat']);
      await tabbed.load();
      expect(tabbed.groups.map((g) => g.type), [FavoriteType.facility, FavoriteType.sportBranch, FavoriteType.opportunity]);
      expect(tabbed.tab, FavoriteType.opportunity);
      expect(tabbed.visibleGroups.single.items, [deal]);
      expect(FavoriteType.byTab['xyz'], isNull);
    });

    test('uç hata verirse hata durumu', () async {
      when(repo.mine).thenAnswer((_) async => const Failure(NotFoundException()));
      await vm.load();
      expect(vm.state, isA<ViewError<List<FavoriteItem>>>());
    });

    test('kaldır: satır düşer, geri al aynı yere koyar', () async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await vm.load();
      final (removed, error) = await vm.remove(_branch);
      expect(error, isNull);
      expect(removed?.index, 1);
      expect(vm.busy, isNull);
      expect(vm.state.dataOrNull, [_facility, _gone]);

      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(true));
      expect(await vm.undo(removed!), isNull);
      expect(vm.state.dataOrNull, [_facility, _branch, _gone]);
      verify(() => repo.toggle(_branch)).called(2);
    });

    test('son favori kaldırılınca boş durum', () async {
      when(repo.mine).thenAnswer((_) async => Success([_facility]));
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await vm.load();
      await vm.remove(_facility);
      expect(vm.state, isA<ViewEmpty<List<FavoriteItem>>>());
    });

    test('kaldırma hatası döner, liste aynen kalır', () async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'Olmadı')));
      await vm.load();
      final (removed, error) = await vm.remove(_facility);
      expect(removed, isNull);
      expect(error, isA<ConflictException>());
      expect(vm.busy, isNull);
      expect(vm.state.dataOrNull, hasLength(3));
    });

    test('sunucu hâlâ favoride sayarsa liste tazelenir', () async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(true));
      await vm.load();
      final (removed, error) = await vm.remove(_facility);
      expect((removed, error), (null, null));
      verify(repo.mine).called(2);
      expect(vm.state.dataOrNull, hasLength(3));
    });

    test('işlem sürerken ikinci kaldırma yok sayılır', () async {
      when(() => repo.toggle(any())).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return const Success(false);
      });
      await vm.load();
      final first = vm.remove(_facility);
      expect(vm.busy, 'f1');
      expect(await vm.remove(_branch), (null, null));
      await first;
      verify(() => repo.toggle(_facility)).called(1);
      verifyNever(() => repo.toggle(_branch));
    });

    test('ekran kapandıktan sonra geri al yine sunucuya yazar', () async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await vm.load();
      final (removed, _) = await vm.remove(_facility);
      vm.dispose();
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(true));
      expect(await vm.undo(removed!), isNull);
      verify(() => repo.toggle(_facility)).called(2);
    });
  });

  group('FavoritesEntryViewModel (profil satırı)', () {
    test('liste okunursa (boş da olsa) görünür, uç hata verirse gizli', () async {
      final repo = _MockFavorites();
      when(repo.mine).thenAnswer((_) async => const Success(<FavoriteItem>[]));
      final shown = FavoritesEntryViewModel(repo);
      await shown.load();
      expect(shown.visible, isTrue);

      when(repo.mine).thenAnswer((_) async => const Failure(NotFoundException()));
      final hidden = FavoritesEntryViewModel(repo);
      await hidden.load();
      expect(hidden.visible, isFalse);
    });
  });

  group('FavoritesView', () {
    late _MockFavorites repo;
    late CacheStore cache;

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      cache = await CacheStore.create();
      repo = _MockFavorites();
      sl.registerSingleton<FavoriteRepository>(repo);
    });

    tearDownAll(() => sl.unregister<FavoriteRepository>());

    setUp(() {
      reset(repo);
      when(repo.mine).thenAnswer((_) async => Success([_facility, _branch, _gone]));
    });

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: Routes.favorites,
        routes: [
          GoRoute(path: Routes.favorites, builder: (_, _) => const FavoritesView()),
          GoRoute(path: '/yer/:id', builder: (_, s) => Scaffold(body: Text('yer ${s.pathParameters['id']}'))),
          GoRoute(path: Routes.map, builder: (_, _) => const Scaffold(body: Text('harita'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<UiPrefsController>(
          create: (_) => UiPrefsController(cache),
          child: MaterialApp.router(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
    }

    Finder heart(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

    testWidgets('sekmeler, Tümü\'nde türe göre bölümler; ad, tür · alt bilgi; silinmiş hedef "Artık yayında değil"', (tester) async {
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Favorilerim'), findsOneWidget);
      expect(find.text('Tümü · 3'), findsOneWidget);
      expect(find.text('Tesisler · 1'), findsOneWidget);
      expect(find.text('Programlar · 1'), findsOneWidget);
      expect(find.text('Spor dalları · 1'), findsOneWidget);
      expect(find.text('Tesisler'), findsOneWidget); // bölüm başlığı
      expect(find.text('Millet Gençlik Spor Merkezi'), findsOneWidget);
      expect(find.text('Tesis · Millet Cd. Nilüfer'), findsOneWidget);
      expect(find.text('Branş'), findsOneWidget);
      expect(find.text('Artık yayında değil'), findsOneWidget);
      expect(heart('Millet Gençlik Spor Merkezi favorilerden çıkar'), findsOneWidget);
      expect(heart('Bu kaydı favorilerden çıkar'), findsOneWidget);
    });

    testWidgets('tür sekmesi yalnız o türü gösterir, bölüm başlığı yok', (tester) async {
      await pump(tester);
      await tester.ensureVisible(find.text('Spor dalları · 1')); // şerit yatay kayar
      await tester.pump();
      await tester.tap(find.text('Spor dalları · 1'));
      await tester.pump();
      expect(find.text('Voleybol'), findsOneWidget);
      expect(find.text('Millet Gençlik Spor Merkezi'), findsNothing);
      expect(find.text('Spor dalları'), findsNothing);
    });

    testWidgets('sayfası olan favori dokununca açılır', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Millet Gençlik Spor Merkezi'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('yer millet-gsm'), findsOneWidget);
    });

    testWidgets('kalp → favoriden çıkar, "Geri al" ile satır geri gelir', (tester) async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await pump(tester);
      await tester.tap(heart('Millet Gençlik Spor Merkezi favorilerden çıkar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Millet Gençlik Spor Merkezi'), findsNothing);
      expect(find.text('Millet Gençlik Spor Merkezi favorilerden çıkarıldı.'), findsOneWidget);

      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(true));
      await tester.tap(find.text('Geri al'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Millet Gençlik Spor Merkezi'), findsOneWidget);
      verify(() => repo.toggle(_facility)).called(2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Geri al" bildirimi çarpıyla kapanır; dokunulmazsa süre dolunca kendiliğinden kapanır', (tester) async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await pump(tester);
      const removed = 'Millet Gençlik Spor Merkezi favorilerden çıkarıldı.';

      await tester.tap(heart('Millet Gençlik Spor Merkezi favorilerden çıkar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(removed), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(heart('Bu kaydı favorilerden çıkar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('kaldırma hatası mesajla bildirilir, satır kalır', (tester) async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'Favori kaldırılamadı.')));
      await pump(tester);
      await tester.tap(heart('Millet Gençlik Spor Merkezi favorilerden çıkar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Favori kaldırılamadı.'), findsOneWidget);
      expect(find.text('Millet Gençlik Spor Merkezi'), findsOneWidget);
    });

    testWidgets('boş liste: boş durum ve tesislere giden düğme', (tester) async {
      when(repo.mine).thenAnswer((_) async => const Success(<FavoriteItem>[]));
      await pump(tester);
      expect(find.text('Henüz favorin yok'), findsOneWidget);
      await tester.tap(find.text('Tesislere göz at'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('harita'), findsOneWidget);
    });
  });
}
