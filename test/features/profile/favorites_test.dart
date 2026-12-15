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

    test('silinmiş hedef: ad null, satır açılmaz', () {
      final f = FavoriteMappers.item(const {'id': 'fav', 'hedefTipi': 'egitmen', 'hedefId': 'g', 'hedefAdi': null, 'hedefYolu': null});
      expect(f.type, FavoriteType.instructor);
      expect(f.name, isNull);
      expect(f.link, isNull);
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

    testWidgets('ad, tür · tarih; silinmiş hedef "Artık yayında değil"', (tester) async {
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Favorilerim'), findsOneWidget);
      expect(find.text('Millet Gençlik Spor Merkezi'), findsOneWidget);
      expect(find.text('Tesis · 12 Ara 2026'), findsOneWidget);
      expect(find.text('Branş · 20 Kas 2026'), findsOneWidget);
      expect(find.text('Artık yayında değil'), findsOneWidget);
      expect(find.text('Kaldır'), findsNWidgets(3));
    });

    testWidgets('sayfası olan favori dokununca açılır', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Millet Gençlik Spor Merkezi'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('yer millet-gsm'), findsOneWidget);
    });

    testWidgets('Kaldır → "Geri al" ile satır geri gelir', (tester) async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Success(false));
      await pump(tester);
      await tester.tap(find.text('Kaldır').first);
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

    testWidgets('kaldırma hatası mesajla bildirilir, satır kalır', (tester) async {
      when(() => repo.toggle(any())).thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'Favori kaldırılamadı.')));
      await pump(tester);
      await tester.tap(find.text('Kaldır').first);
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
