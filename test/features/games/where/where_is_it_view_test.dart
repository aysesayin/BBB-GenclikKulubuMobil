import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/view/where_is_it_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/widgets/where_map.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Harita merkezine yakın tek tur (karo yok → ağ yok).
const _round = WhereRound(id: 'r1', title: 'Ulu Cami', lat: 40.19, lng: 29.06, hint: 'Kapalıçarşı yanında');

Future<void> _pump(WidgetTester tester, GamesRepository repo, {double textScale = 1, bool easy = false}) async {
  tester.view
    ..physicalSize = const Size(360 * 3, 640 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final store = await CacheStore.create();
  final prefs = UiPrefsController(store);
  if (easy) await prefs.setEasyMode(true);
  await tester.pumpWidget(
    ChangeNotifierProvider<UiPrefsController>.value(
      value: prefs,
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: WhereIsItView(repository: repo, store: store, showMapTiles: false),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  late _Repo repo;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() {
    repo = _Repo();
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_round]));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
  });

  testWidgets('360×640: iğne → tahmin → sonuç ekranı', (tester) async {
    await _pump(tester, repo);
    expect(tester.takeException(), isNull);
    expect(find.text('«Ulu Cami» nerede?'), findsOneWidget);
    expect(find.text('İpucunu göster'), findsOneWidget);
    expect(find.text('Tur 1/1'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Bursa haritası')), findsOneWidget);

    await tester.tap(find.text('İpucunu göster'));
    await tester.pump();
    expect(find.text('İpucu: Kapalıçarşı yanında'), findsOneWidget);

    // Harita ortasına dokun → iğne (çift dokunuş beklemesi için süre ver).
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Tahmin et'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('uzaktaydın'), findsOneWidget);
    expect(find.text('Sonucu gör'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Sonucu gör'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Toplam puan'), findsOneWidget);
    expect(find.textContaining('Bugünkü yerleri gördün'), findsNothing, reason: 'günün ilk oyunu puanlı');
    expect(find.text('+50 BUAN'), findsOneWidget);
    // Cevaplar görüldü: tekrar oynamak bugün pratik.
    expect(find.text('Pratik yap'), findsOneWidget);
    verify(() => repo.finish(GameIds.whereIsIt, any())).called(1);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('tekrar oyna → pratik: notu gösterir, puan istemez', (tester) async {
    await _pump(tester, repo);
    Future<void> playRound() async {
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Tahmin et'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('Sonucu gör'));
      await tester.tap(find.text('Sonucu gör'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.textContaining('Bugünkü yerleri gördün'), findsNothing);
    await playRound();
    verify(() => repo.finish(GameIds.whereIsIt, any())).called(1);

    await tester.ensureVisible(find.text('Pratik yap'));
    await tester.tap(find.text('Pratik yap'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bugünkü yerleri gördün: bu tur pratik, puan yok. Yarın yeni yerler.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await playRound();
    expect(find.text('Toplam puan'), findsOneWidget);
    expect(find.text('Bugünkü yerleri gördün: bu tur pratik, puan yok. Yarın yeni yerler.'), findsOneWidget);
    expect(find.text('+50 BUAN'), findsNothing);
    expect(find.text('Tekrar dene'), findsNothing);
    verifyNever(() => repo.finish(any(), any()));
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('360×640 büyük yazı + Kolay Mod: taşma yok, ipucu açık', (tester) async {
    await _pump(tester, repo, textScale: 1.35 * 1.2, easy: true);
    expect(tester.takeException(), isNull);
    expect(find.text('İpucu: Kapalıçarşı yanında'), findsOneWidget);
    expect(find.bySemanticsLabel('Yakınlaştır'), findsOneWidget);
    expect(tester.getSize(find.byType(WhereMap)).height, greaterThan(150));
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Tahmin et'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(WhereMap)).height, greaterThan(80));
    await tester.ensureVisible(find.text('Sonucu gör'));
    await tester.tap(find.text('Sonucu gör'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Toplam puan'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('tur yoksa boş durum', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(<WhereRound>[]));
    await _pump(tester, repo);
    expect(find.text('Şu an tur yok'), findsOneWidget);
    await _dispose(tester);
  });
}
