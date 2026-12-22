import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/view/where_is_it_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/view_model/where_game_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/widgets/where_map.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/widgets/where_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/widgets/where_photo.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/map/widgets/map_markers.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Harita merkezine yakın tek tur (karo yok → ağ yok).
const _round = WhereRound(id: 'r1', title: 'Ulu Cami', lat: 40.19, lng: 29.06, hint: 'Kapalıçarşı yanında');

/// Harita merkezinden ~1,7 km uzakta: cevapta iki iğne ve aradaki çizgi ayrı görünür.
const _far = WhereRound(id: 'r2', title: 'Koza Han', lat: 40.20, lng: 29.075);

/// Harita merkezinden ~12 km kuzeyde: merkeze bırakılan tahmin puansız.
const _zero = WhereRound(id: 'r4', title: 'Uludağ', lat: 40.30, lng: 29.06);

/// Fotoğraflı tur: testte görsel hiç yüklenmez (iskelet kalır).
const _photo = WhereRound(id: 'r3', title: 'Teleferik', lat: 40.195, lng: 29.08, imageUrl: 'https://live.test/medya/teleferik');

/// Hiç yüklenmeyen görsel: büyük fotoğraf görünümü ağsız, çözmesiz sınansın.
class _PendingImage extends ImageProvider<_PendingImage> {
  const _PendingImage();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_PendingImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

/// Harita ortasına iğne bırakıp "Tahmin et"e basar (çift dokunuş beklemesi için süre verir).
Future<void> _guessAtCenter(WidgetTester tester) async {
  await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.text('Tahmin et'));
}

Finder _answerPin(String title) => find.byWidgetPredicate((w) => w is TeardropPin && w.label == 'Doğru konum: $title');

/// Doğru konum iğnesinin büyüme oranı (1 → tam boy).
double _pinScale(WidgetTester tester, String title) =>
    tester.widget<ScaleTransition>(find.ancestor(of: _answerPin(title), matching: find.byType(ScaleTransition)).first).scale.value;

/// Tahmin iğnesinin yerden yüksekliği (düşerken < 0, oturunca 0).
double _guessLift(WidgetTester tester) => tester
    .widget<Transform>(find.ancestor(of: find.byWidgetPredicate((w) => w is TeardropPin && w.label == 'Tahminin'), matching: find.byType(Transform)).first)
    .transform
    .getTranslation()
    .y;

/// Tahmin → cevap çizgisinin şu anki ucu.
LatLng _lineEnd(WidgetTester tester) =>
    tester.widget<PolylineLayer>(find.byWidgetPredicate((w) => w is PolylineLayer)).polylines.single.points.last;

/// Turun gerçek uzaklık metni (sayacın varacağı son değer).
String _distance(WidgetTester tester) {
  final context = tester.element(find.byType(WhereMap));
  final m = context.read<WhereGameViewModel>().currentResult!.meters;
  return context.l10n.gameWhereDistance(whereDistanceText(context.l10n, m));
}

/// Ekranı açar; deposunu döndürür (aynı depoyla yeniden açmak için [store]). Tanıtım varsayılan olarak görülmüş.
Future<CacheStore> _pump(
  WidgetTester tester,
  GamesRepository repo, {
  CacheStore? store,
  bool introSeen = true,
  double textScale = 1,
  bool easy = false,
  bool reduceMotion = false,
  Size size = const Size(360, 640),
  String lang = 'tr',
  bool dark = false,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  if (store == null) SharedPreferences.setMockInitialValues({});
  final s = store ?? await CacheStore.create();
  if (introSeen) await s.writeBool(GameIntro.storeKey(GameIds.whereIsIt), value: true);
  final prefs = UiPrefsController(s);
  if (easy) await prefs.setEasyMode(true);
  await tester.pumpWidget(
    ChangeNotifierProvider<UiPrefsController>.value(
      value: prefs,
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reduceMotion),
          child: child!,
        ),
        home: WhereIsItView(repository: repo, store: s, showMapTiles: false),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return s;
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

    // 360×640'ta soru bölümü kaydırılır (yüksekliği ekranın %34'ü): ipucu düğmesi görünür alana getirilir.
    await tester.ensureVisible(find.text('İpucunu göster'));
    await tester.pump();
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

  testWidgets('cevap: doğru konum iğnesi belirir, çizgi cevaba uzanır, uzaklık sayarak gelir', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_far]));
    await _pump(tester, repo);
    expect(_answerPin('Koza Han'), findsNothing);

    // İğne yukarıdan düşer, sekip yere oturur.
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_guessLift(tester), lessThan(0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_guessLift(tester), 0);

    await tester.tap(find.text('Tahmin et'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    // Açılışın başı: iğne henüz büyümedi, sayaç 0'da, çizgi başlamadı.
    expect(_answerPin('Koza Han'), findsOneWidget);
    expect(_pinScale(tester, 'Koza Han'), lessThan(1));
    expect(find.text(_distance(tester)), findsNothing, reason: 'uzaklık henüz sayıyor');
    expect(find.textContaining('uzaktaydın'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(_distance(tester)), findsOneWidget);
    expect(_distance(tester), contains('km'));
    expect(_pinScale(tester, 'Koza Han'), 1);
    expect(_lineEnd(tester), const LatLng(40.20, 29.075));
    expect(find.byWidgetPredicate((w) => w is TeardropPin && w.label == 'Tahminin'), findsOneWidget);
    expect(find.text('Sonucu gör'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('hareket azaltılınca cevabın son hâli hemen görünür', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_far]));
    await _pump(tester, repo, reduceMotion: true);
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_guessLift(tester), 0, reason: 'iğne düşmeden yerinde');
    await tester.tap(find.text('Tahmin et'));
    await tester.pump();
    expect(find.text(_distance(tester)), findsOneWidget);
    expect(_pinScale(tester, 'Koza Han'), 1);
    expect(_lineEnd(tester), const LatLng(40.20, 29.075));
    expect(find.text('Sonucu gör'), findsOneWidget);
    expect(find.text('Tahmin et'), findsNothing, reason: 'alt çubuk geçişsiz değişir');
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('320 px, yazı 2.0, Kolay Mod: fotoğraf iskeletle açılır, turlar arası taşma yok', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_photo, _far]));
    await _pump(tester, repo, textScale: 2, easy: true, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    expect(find.text('Tur 1/2'), findsOneWidget);
    expect(find.text("Bu fotoğraf Bursa'nın neresinde?"), findsOneWidget);
    expect(find.descendant(of: find.byType(WherePhoto), matching: find.byType(SkeletonBox)), findsOneWidget);
    expect(tester.getSize(find.byType(WhereMap)).height, greaterThan(60));

    await _guessAtCenter(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('Teleferik'), findsOneWidget, reason: 'cevaptan sonra yerin adı');

    await tester.ensureVisible(find.text('Sonraki tur'));
    await tester.tap(find.text('Sonraki tur'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Tur 2/2'), findsOneWidget);
    expect(find.text('«Koza Han» nerede?'), findsOneWidget);
    expect(find.byType(WherePhoto), findsNothing);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('320 px, yazı 2.0, İngilizce + koyu tema: taşma yok', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_photo, _far]));
    await _pump(tester, repo, textScale: 2, size: const Size(320, 568), lang: 'en', dark: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Round 1/2'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Guess'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Next round'));
    await tester.tap(find.text('Next round'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Where is “Koza Han”?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Sonuç paneli de sığar.
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Guess'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('See result'));
    await tester.pump();
    await tester.pump(GameScaffold.switchDuration);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Total score'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('oynamadan çıkınca hata yok', (tester) async {
    await _pump(tester, repo);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('"Nasıl oynanır?" ilk açılışta bir kez çıkar; "?" yeniden açar', (tester) async {
    final store = await _pump(tester, repo, introSeen: false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Haritada yerini bul, dokunup iğneni bırak, sonra «Tahmin et»e bas.'), findsOneWidget);
    expect(find.text('Ne kadar yakınsan o kadar puan: 250 m içinde tam 1.000 puan.'), findsOneWidget);
    await tester.ensureVisible(find.text('Anladım'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Anladım'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Anladım'), findsNothing);
    await _dispose(tester);

    await _pump(tester, repo, store: store, introSeen: false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Anladım'), findsNothing, reason: 'ikinci açılışta tanıtım yok');
    await tester.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Anladım'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Anladım'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Anladım'));
    await tester.pump(const Duration(milliseconds: 600));
    await _dispose(tester);
  });

  testWidgets('sonuç paneli: toplam puan, en yakın, ortalama uzaklık ve tur listesi', (tester) async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_round, _far]));
    await _pump(tester, repo);
    for (final last in [false, true]) {
      await _guessAtCenter(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(last ? 'Sonucu gör' : 'Sonraki tur'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pump(GameScaffold.switchDuration);
    await tester.pump(const Duration(seconds: 1));
    final context = tester.element(find.byType(GameResultPanel));
    final vm = context.read<WhereGameViewModel>();
    final l = context.l10n;
    expect(vm.finished, isTrue);
    expect(find.text('Toplam puan'), findsOneWidget);
    expect(find.text('En yakın'), findsOneWidget);
    expect(find.text('Ortalama uzaklık'), findsOneWidget);
    expect(find.text(whereDistanceText(l, vm.closestMeters!)), findsWidgets);
    expect(find.text(whereDistanceText(l, vm.averageMeters!)), findsOneWidget);
    expect(find.text('Turlar'), findsOneWidget);
    expect(find.text(l.gameWhereRoundLine('Koza Han', whereDistanceText(l, vm.results.last.meters))), findsOneWidget);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect(find.text('+50 BUAN'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  group('Günün Turu düğmesi', () {
    /// Bugünden başlayarak Nerede Bu?'nun turda olduğu (ya da olmadığı) ilk gün.
    DateTime dayWhere({required bool inTour}) {
      var d = DateTime.now();
      while (DailyTourController.pick(d, DailyTourController.pool).contains(GameIds.whereIsIt) != inTour) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }

    /// Tek turluk oyunu bitirir (tur denetleyicisi verilirse oyunu turda "bitti" yapar).
    Future<void> finishGame(WidgetTester tester, {DailyTourController? tour}) async {
      await _guessAtCenter(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Sonucu gör'));
      await tour?.markFinished(GameIds.whereIsIt, const GameFinish(sessionId: 'where', durationMs: 0));
      await tester.pump();
      await tester.pump(GameScaffold.switchDuration);
    }

    /// Metni taşıyan düğmenin kutusu.
    Rect button(WidgetTester tester, Finder text) =>
        tester.getRect(find.ancestor(of: text, matching: find.byType(AppButton)));

    testWidgets('tur kayıtlı değilse görünmez', (tester) async {
      await _pump(tester, repo);
      await finishGame(tester);
      expect(find.byType(TourNextButton), findsOneWidget);
      expect(find.textContaining('Sıradaki'), findsNothing);
      expect(find.text('Pratik yap'), findsOneWidget);
      await _dispose(tester);
    });

    testWidgets('tur düğmesi gizliyken boşluğu da kalmaz: Pratik yap tur listesinin tam 20 px altında', (tester) async {
      await _pump(tester, repo);
      await finishGame(tester);
      expect(tester.getSize(find.byType(TourNextButton)).height, 0);
      expect(button(tester, find.text('Pratik yap')).top - tester.getRect(find.byType(WhereRoundList)).bottom, 20);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    });

    testWidgets('oyun bugünün turunda değilse görünmez', (tester) async {
      final store = await _pump(tester, repo);
      final tour = DailyTourController(store, clock: () => dayWhere(inTour: false));
      sl.registerSingleton<DailyTourController>(tour);
      addTearDown(() => sl.unregister<DailyTourController>());
      await finishGame(tester, tour: tour);
      expect(find.byType(TourNextButton), findsOneWidget);
      expect(find.textContaining('Sıradaki'), findsNothing);
      expect(find.text('Tur tamam · Özeti gör'), findsNothing);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    });

    testWidgets('turdaysa ve bittiyse sıradaki oyuna götüren düğme görünür', (tester) async {
      final store = await _pump(tester, repo);
      final tour = DailyTourController(store, clock: () => dayWhere(inTour: true));
      sl.registerSingleton<DailyTourController>(tour);
      addTearDown(() => sl.unregister<DailyTourController>());
      await finishGame(tester, tour: tour);
      expect(find.textContaining('Sıradaki'), findsOneWidget);
      // Tur bloğu (tur notu + Sıradaki düğmesi): listeye 20, altındaki Pratik yap'a 10 boşluk.
      final tourBlock = tester.getRect(find.byType(TourNextButton));
      expect(tourBlock.top - tester.getRect(find.byType(WhereRoundList)).bottom, 20);
      expect(button(tester, find.text('Pratik yap')).top - tourBlock.bottom, 10);
      expect(button(tester, find.textContaining('Sıradaki')).bottom, tourBlock.bottom);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    });
  });

  group('Günün Turu şartı', () {
    /// Bugünden başlayarak Nerede Bu?'nun turda olduğu (ya da olmadığı) ilk gün.
    DateTime tourDay({required bool inTour}) {
      var d = DateTime.now();
      while (DailyTourController.pick(d, DailyTourController.pool).contains(GameIds.whereIsIt) != inTour) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }

    /// Ekranı tur (ve verilirse panel şartı) kayıtlıyken açar.
    Future<void> pumpWith(WidgetTester tester, {bool? inTour, int? threshold, double textScale = 1, Size size = const Size(360, 640)}) async {
      SharedPreferences.setMockInitialValues({});
      final store = await CacheStore.create();
      if (inTour != null) {
        sl.registerSingleton<DailyTourController>(DailyTourController(store, clock: () => tourDay(inTour: inTour)));
        addTearDown(() => sl.unregister<DailyTourController>());
      }
      if (threshold != null) {
        sl.registerSingleton<GameSettingsController>(
          GameSettingsController()..settings = GameSettings.of([GameSetting(gameId: GameIds.whereIsIt, threshold: threshold)]),
        );
        addTearDown(() => sl.unregister<GameSettingsController>());
      }
      await _pump(tester, repo, store: store, textScale: textScale, size: size);
    }

    /// Tek turluk oyunu merkeze tahminle bitirir, sonuç ekranına geçer.
    Future<void> finish(WidgetTester tester) async {
      await _guessAtCenter(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.text('Sonucu gör'));
      await tester.tap(find.text('Sonucu gör'));
      await tester.pump();
      await tester.pump(GameScaffold.switchDuration);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('şart tutmadı: sonuçta nazik not (gereken ve alınan puan), gönderim success:false', (tester) async {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_zero]));
      await pumpWith(tester);
      await finish(tester);
      expect(find.byType(GameThresholdNote), findsOneWidget);
      expect(find.text('Günün Turu için en az 500 puan gerekiyordu, sen 0 puan aldın.'), findsOneWidget);
      expect(find.text('Yarın yine dene'), findsOneWidget);
      final f = verify(() => repo.finish(GameIds.whereIsIt, captureAny())).captured.single as GameFinish;
      expect(f.success, isFalse);
      expect(f.contentKey, 'r4');
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    });

    testWidgets('şart tuttu: not yok, kutlama başlığı', (tester) async {
      await pumpWith(tester);
      await finish(tester);
      expect(find.byType(GameThresholdNote), findsNothing);
      expect(find.text('Tebrikler!'), findsOneWidget);
      await _dispose(tester);
    });

    testWidgets('panelin şartı ekrana gelir: aynı tahmin %50 ile doğru, %80 ile kaçtı', (tester) async {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_far]));
      await pumpWith(tester, threshold: 80);
      await finish(tester);
      final context = tester.element(find.byType(GameResultPanel));
      final vm = context.read<WhereGameViewModel>();
      expect(vm.threshold, 80);
      expect(vm.total, inExclusiveRange(500, 800), reason: '~1,7 km');
      expect(vm.success, isFalse);
      expect(find.text(context.l10n.gameWhereGoalMissed('800', Fmt.number(vm.total))), findsOneWidget);
      final f = verify(() => repo.finish(GameIds.whereIsIt, captureAny())).captured.single as GameFinish;
      expect(f.success, isFalse);
      expect(f.score, vm.total);
      await _dispose(tester);
    });

    testWidgets('pratikte not yok', (tester) async {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_zero]));
      await pumpWith(tester);
      await finish(tester);
      await tester.ensureVisible(find.text('Pratik yap'));
      await tester.tap(find.text('Pratik yap'));
      await tester.pump(const Duration(milliseconds: 300));
      await finish(tester);
      expect(find.text('Bugünkü yerleri gördün: bu tur pratik, puan yok. Yarın yeni yerler.'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
      await _dispose(tester);
    });

    testWidgets('oyun turdaysa oynarken şart satırı: hedef → tamam', (tester) async {
      await pumpWith(tester, inTour: true);
      expect(find.text('Tur için en az 500 puan'), findsOneWidget);
      expect(tester.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isFalse);
      await _guessAtCenter(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tur hedefi tamam: 500 puan'), findsOneWidget);
      expect(tester.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isFalse);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    });

    testWidgets('kalan turlar hedefe yetmezse çarpı ve "yine bitirebilirsin"', (tester) async {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success([_zero]));
      await pumpWith(tester, inTour: true);
      await _guessAtCenter(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tur için 500 puana bu sefer yetişemezsin; oyunu yine bitirebilirsin.'), findsOneWidget);
      expect(tester.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isTrue);
      await _dispose(tester);
    });

    testWidgets('oyun bugünün turunda değilse ya da tur yoksa şart satırı yok', (tester) async {
      await pumpWith(tester, inTour: false);
      expect(find.byType(GameRuleHint), findsNothing);
      await _dispose(tester);
      await pumpWith(tester);
      expect(find.byType(GameRuleHint), findsNothing);
      await _dispose(tester);
    });

    testWidgets('320 px, yazı 2.0: şart satırıyla taşma yok, harita yer bulur', (tester) async {
      await pumpWith(tester, inTour: true, textScale: 2, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      expect(find.byType(GameRuleHint), findsOneWidget);
      expect(tester.getSize(find.byType(WhereMap)).height, greaterThan(150));
      await _dispose(tester);
    });
  });

  testWidgets('büyük fotoğraf açılır, Kapat ile kapanır', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = UiPrefsController(await CacheStore.create());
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
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => WherePhotoViewer.open(context, heroTag: 'foto', image: const _PendingImage(), aspectRatio: 4 / 3),
                child: const Text('Aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Aç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WherePhotoViewer), findsOneWidget);
    expect(find.bySemanticsLabel('Tahmin edilecek yerin fotoğrafı'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Fotoğrafı kapat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WherePhotoViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
