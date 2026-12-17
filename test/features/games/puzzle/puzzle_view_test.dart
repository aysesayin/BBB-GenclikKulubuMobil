import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/puzzle/data/puzzle_scenes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/puzzle/view/puzzle_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/puzzle/view_model/puzzle_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart' show dayKeyOf, dayNumberOf;
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Bursa Yapbozu ekranı: fotoğraf listesi boş → çizim (ağdan resim yüklenmez). Tanıtım önceden görülmüş sayılır
/// (yoksa alt sayfa oyunu örter); tanıtım testi bunu siler.
void main() {
  late _Repo repo;
  late CacheStore store;
  late UiPrefsController prefs;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.puzzle): true});
    store = await CacheStore.create();
    prefs = UiPrefsController(store);
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([]));
  });

  /// [reduce] verilmezse "Hareketi azalt" Kolay Mod'la birlikte açılır (uygulamadaki gibi).
  Future<void> pumpView(
    WidgetTester t, {
    bool easy = false,
    bool? reduce,
    double scale = 1,
    Size size = const Size(360, 640),
    Locale locale = const Locale('tr'),
    bool dark = false,
  }) async {
    await prefs.setEasyMode(easy);
    t.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduce ?? easy),
            child: child!,
          ),
          // Her çağrıda yeni ekran (yeni VM): döngüdeki testlerde Kolay Mod değişikliği görünsün.
          home: PuzzleView(key: UniqueKey(), repository: repo, store: store),
        ),
      ),
    );
    // Fotoğraf listesi (boş) gelir, çizimli tahta kurulur.
    await t.pump();
    await t.pump();
  }

  final loosePiece = RegExp(r'^Parça \d+$');
  final donePiece = RegExp(r'^Parça \d+, yerinde$');
  Finder piece(int n) => find.bySemanticsLabel('Parça $n');
  Finder donePieceAt(int n) => find.bySemanticsLabel('Parça $n, yerinde');
  Rect boardOf(WidgetTester t, Finder f) => t.getRect(find.ancestor(of: f, matching: find.byType(Stack)).first);
  PuzzleViewModel vmOf(WidgetTester t) => Provider.of<PuzzleViewModel>(t.element(find.byType(Scaffold)), listen: false);
  /// "Göz at" resminin o anki (canlandırılmış) saydamlığı.
  double peekOpacity(WidgetTester t) =>
      t.widget<FadeTransition>(find.descendant(of: find.byKey(PuzzleView.peekKey), matching: find.byType(FadeTransition)).first).opacity.value;

  /// Her konumu sırayla yerine oturtur (ekran çizilmeden).
  Future<void> solve(PuzzleViewModel vm) async {
    for (var pos = 0; pos < vm.pieceCount; pos++) {
      if (!vm.isPlaced(pos)) await vm.swap(vm.order.indexOf(pos), pos);
    }
  }

  testWidgets('n² parça çizilir; iki parçaya dokununca yer değişir, hamle artar', (t) async {
    await pumpView(t);
    expect(t.takeException(), isNull);
    expect(find.text('Bursa Yapbozu'), findsOneWidget);
    expect(find.bySemanticsLabel(loosePiece), findsNWidgets(16));
    expect(find.text('0/16 parça yerinde'), findsOneWidget);
    expect(find.text('0 hamle'), findsOneWidget);
    expect(find.bySemanticsLabel('Örnek resim'), findsOneWidget);

    // Parçalar tahtanın içinde, kenarda ve aralarında aynı ince boşlukla: son satır ve sütun kırpılmaz, hepsi aynı boyda.
    final board = boardOf(t, piece(1));
    final first = t.getRect(piece(1));
    final second = t.getRect(piece(2));
    final last = t.getRect(piece(16));
    final inset = first.left - board.left;
    expect(inset, inInclusiveRange(1, 6));
    expect(first.top - board.top, closeTo(inset, .01));
    expect(second.left - first.right, closeTo(inset, .01));
    expect(board.right - last.right, closeTo(inset, .01));
    expect(board.bottom - last.bottom, closeTo(inset, .01));
    expect(last.size, first.size);

    await t.tap(piece(1));
    await t.pump();
    expect(find.bySemanticsLabel('Parça 1, seçili'), findsOneWidget);
    expect(find.text('0 hamle'), findsOneWidget);

    await t.tap(piece(2));
    await t.pump();
    expect(find.text('1 hamle'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'seçili$')), findsNothing);
    expect(t.takeException(), isNull);
    verifyNever(() => repo.finish(any(), any()));
  });

  testWidgets('yer değiştiren iki parça zıplamaz, ~220 ms’de kayarak birbirinin yerine geçer', (t) async {
    await pumpView(t);
    final slot1 = t.getRect(piece(1));
    final slot2 = t.getRect(piece(2));
    await t.tap(piece(1));
    await t.pump();
    await t.tap(piece(2));
    await t.pump();
    // Konum 1'e gelen parça yoldadır: iki yuvanın arasında.
    await t.pump(const Duration(milliseconds: 110));
    final mid = t.getRect(piece(1));
    expect(mid.left, greaterThan(slot1.left + 1));
    expect(mid.left, lessThan(slot2.left - 1));
    await t.pump(const Duration(milliseconds: 150));
    expect(t.getRect(piece(1)), slot1);
    expect(t.getRect(piece(2)), slot2);
  });

  testWidgets('sürüklenen parça parmağı izler; başka parçanın üstüne bırakınca yer değişir', (t) async {
    await pumpView(t);
    final g = await t.startGesture(t.getCenter(piece(1)));
    await g.moveBy(const Offset(20, 0));
    await t.pump();
    final target = t.getCenter(piece(3));
    await g.moveTo(target);
    await t.pump();
    // Hamle henüz yok; sürüklenen parça (hâlâ konum 1'in parçası) parmağın altında.
    expect(find.text('0 hamle'), findsOneWidget);
    expect((t.getCenter(piece(1)) - target).distance, lessThan(1));
    await g.up();
    await t.pump();
    expect(find.text('1 hamle'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('"Göz at" basılıyken tam resim tahtanın üstünde, bırakınca kaybolur; hamle sayılmaz', (t) async {
    await pumpView(t);
    final peek = find.bySemanticsLabel('Göz at');
    expect(peek, findsOneWidget);
    expect(peekOpacity(t), 0);

    final g = await t.startGesture(t.getCenter(peek));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(peekOpacity(t), greaterThan(.8));

    await g.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(peekOpacity(t), 0);
    expect(find.text('0 hamle'), findsOneWidget);
    expect(find.bySemanticsLabel(loosePiece), findsNWidgets(16));
    verifyNever(() => repo.finish(any(), any()));
    expect(t.takeException(), isNull);
  });

  testWidgets('çözülünce aralıklar kapanır, resim tek parça görünür; biraz sonra sonuç gelir', (t) async {
    await pumpView(t);
    final vm = vmOf(t);
    final cellGapped = t.getRect(piece(1)).width;
    await solve(vm);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('16/16 parça yerinde'), findsOneWidget);
    expect(find.bySemanticsLabel(donePiece), findsNWidgets(16));
    expect(find.text('Tebrikler!'), findsNothing);
    // Önce aralıklar yerinde.
    expect(t.getRect(donePieceAt(1)).width, closeTo(cellGapped, .01));

    // Aralıklar kapanınca parçalar tahtayı boşluksuz döşer.
    await t.pump(const Duration(milliseconds: 900));
    final board = boardOf(t, donePieceAt(1));
    final cell = board.width / 4;
    for (var pos = 0; pos < 16; pos++) {
      final r = t.getRect(donePieceAt(pos + 1));
      expect(r.left, closeTo(board.left + (pos % 4) * cell, .01));
      expect(r.top, closeTo(board.top + (pos ~/ 4) * cell, .01));
      expect(r.width, closeTo(cell, .01));
    }
    expect(find.text('Tebrikler!'), findsNothing);

    // Bütün resim bir an görünür, sonra sonuç.
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    // Gösteri bitti → çerçevenin gövde geçişi (bir kare sonra başlar).
    await t.pump(GameScaffold.switchDuration);
    await t.pump(GameScaffold.switchDuration);
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Hamle: \d+$')), findsOneWidget);
    expect(find.bySemanticsLabel(donePiece), findsNothing);
    verify(() => repo.finish(GameIds.puzzle, any())).called(1);
    expect(t.takeException(), isNull);
  });

  testWidgets('hareketi azalt: yer değiştirme ve çözüm anında son hâlinde', (t) async {
    await pumpView(t, reduce: true);
    final slot1 = t.getRect(piece(1));
    final slot2 = t.getRect(piece(2));
    await t.tap(piece(1));
    await t.pump();
    await t.tap(piece(2));
    await t.pump();
    expect(find.text('1 hamle'), findsOneWidget);
    expect(t.getRect(piece(1)), slot1);
    expect(t.getRect(piece(2)), slot2);

    // "Göz at" da anında.
    final g = await t.startGesture(t.getCenter(find.bySemanticsLabel('Göz at')));
    await t.pump();
    expect(peekOpacity(t), greaterThan(.8));
    await g.up();
    await t.pump();
    expect(peekOpacity(t), 0);

    await solve(vmOf(t));
    await t.pump();
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Parça \d+')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Kolay Mod 3×3; 320×568 yazı 1.35 taşmaz', (t) async {
    await pumpView(t, easy: true, scale: 1.35, size: const Size(320, 568));
    expect(t.takeException(), isNull);
    expect(find.bySemanticsLabel(loosePiece), findsNWidgets(9));
    expect(find.text('0/9 parça yerinde'), findsOneWidget);
  });

  testWidgets('320 px, yazı 2.0: tr/en, açık/koyu, 4×4 ve 3×3 taşmaz', (t) async {
    for (final locale in const [Locale('tr'), Locale('en')]) {
      for (final dark in const [false, true]) {
        for (final easy in const [false, true]) {
          await pumpView(t, easy: easy, scale: 2, size: const Size(320, 568), locale: locale, dark: dark);
          expect(t.takeException(), isNull, reason: '$locale dark=$dark easy=$easy');
          expect(find.bySemanticsLabel(RegExp(r'^(Parça|Piece) \d+$')), findsNWidgets(easy ? 9 : 16));
          expect(find.bySemanticsLabel(locale.languageCode == 'tr' ? 'Göz at' : 'Peek'), findsOneWidget);
        }
      }
    }
  });

  /// Bugünün bitmiş kaydı: 21 hamle, 1:05.
  Future<void> seedFinishedDay() async {
    final now = DateTime.now();
    await store.writeJson('${PuzzleViewModel.storagePrefixValue}${dayKeyOf(now)}', {
      'v': 1,
      'size': 4,
      'order': List.generate(16, (i) => i),
      'moves': 21,
      'startedAt': now.millisecondsSinceEpoch,
      'durationMs': 65000,
      'result': const GameScoreResult().toJson(),
    });
  }

  Finder tourButton() => find.descendant(of: find.byType(TourNextButton), matching: find.byType(AppButton));

  testWidgets('bitmiş gün açılınca sonuç paneli: hamle ve süre, resim, yerin adı, geri sayım, paylaşım; yeniden gönderilmez', (t) async {
    await seedFinishedDay();
    await pumpView(t, scale: 1.35);
    expect(t.takeException(), isNull);
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.bySemanticsLabel('Hamle: 21'), findsOneWidget);
    expect(find.bySemanticsLabel('Süre: 1:05'), findsOneWidget);
    await t.pump(AppDurations.countUp);
    expect(find.text('21'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
    final place = PuzzleScene.ofDay(dayNumberOf(DateTime.now())) == PuzzleScene.mountain ? 'Uludağ ve teleferik' : 'Bursa silueti';
    expect(find.text('Bugünün yeri: $place'), findsOneWidget);
    expect(find.bySemanticsLabel(place), findsOneWidget);
    expect(find.textContaining('Yeni bulmaca'), findsOneWidget);
    expect(find.bySemanticsLabel(loosePiece), findsNothing);
    expect(find.bySemanticsLabel('Göz at'), findsNothing);
    // Tur kayıtlı değil: "sıradaki oyun" düğmesi yok.
    expect(find.byType(TourNextButton), findsOneWidget);
    expect(tourButton(), findsNothing);
    await t.scrollUntilVisible(find.text('Sonucu paylaş'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    verifyNever(() => repo.finish(any(), any()));
    verifyNever(() => repo.puzzlePhotos());
  });

  group('Günün Turu düğmesi', () {
    /// Bugünden başlayarak yapbozun turda olduğu (ya da olmadığı) ilk gün.
    DateTime dayWhere({required bool inTour}) {
      var d = DateTime.now();
      while (DailyTourController.pick(d, DailyTourController.pool).contains(GameIds.puzzle) != inTour) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }

    Future<DailyTourController> registerTour(DateTime day) async {
      final tour = DailyTourController(store, clock: () => day);
      sl.registerSingleton<DailyTourController>(tour);
      addTearDown(() => sl.unregister<DailyTourController>());
      return tour;
    }

    testWidgets('yapboz bugünün turunda değilse görünmez', (t) async {
      final tour = await registerTour(dayWhere(inTour: false));
      await tour.markFinished(GameIds.puzzle, const GameFinish(sessionId: 'puzzle', durationMs: 0));
      await seedFinishedDay();
      await pumpView(t);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(tourButton(), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('turdaysa ve bittiyse sıradaki oyuna götüren düğme görünür', (t) async {
      final tour = await registerTour(dayWhere(inTour: true));
      await tour.markFinished(GameIds.puzzle, const GameFinish(sessionId: 'puzzle', durationMs: 0));
      await seedFinishedDay();
      await pumpView(t);
      expect(tourButton(), findsOneWidget);
      expect(find.textContaining('Sıradaki'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('"Nasıl oynanır?" ilk açılışta bir kez çıkar; "?" yeniden açar', (t) async {
    await store.remove(GameIntro.storeKey(GameIds.puzzle));
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsOneWidget);
    expect(find.text('Günün Bursa fotoğrafı karışık parçalara bölündü.'), findsOneWidget);
    expect(find.textContaining('Göz at”a basılı tut'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.puzzle)), isTrue);
    // Test yazı tipi geniş: sayfa kayar.
    await t.ensureVisible(find.text('Anladım'));
    await t.pumpAndSettle();
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);

    // Yeniden açılışta çıkmaz.
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);
    expect(find.bySemanticsLabel(loosePiece), findsNWidgets(16));

    // "?" aynı adımları açar.
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
