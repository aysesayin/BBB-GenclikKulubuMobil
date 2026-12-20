import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/quiz_tour.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/quiz/widgets/quiz_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/games/quiz/view/bursa_quiz_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/quiz/view_model/bursa_quiz_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_closed_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../events/discover_test_app.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() async {
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    // Canlıda tur: varsayılan olarak havuz boş (503 `…_kapali`).
    when(
      () => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language')),
    ).thenAnswer((_) async => const Failure(MaintenanceException(code: 'icerik.bilgi_yarismasi_kapali')));
    await sl.reset();
    sl.registerSingleton<GamesRepository>(repo);
  });
  tearDown(sl.reset);

  BursaQuizViewModel vmOf(WidgetTester tester) => Provider.of<BursaQuizViewModel>(tester.element(find.byType(QuizOptionButton).first), listen: false);

  void live() {
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = ApiBackend.mock);
  }

  QuizTour tour() => QuizTour(
    id: 'tur-1',
    questions: [
      for (var i = 0; i < 3; i++)
        QuizTourQuestion(
          id: 'soru-$i',
          text: 'Bursa sorusu $i?',
          options: [for (final k in ['a', 'b', 'c', 'd']) QuizTourOption(id: 'sik-$i-$k', text: 'Şık $k')],
        ),
    ],
  );

  void checkWith(ApiResult<QuizCheck> r) => when(
    () => repo.checkQuizAnswer(tourId: any(named: 'tourId'), questionId: any(named: 'questionId'), optionId: any(named: 'optionId')),
  ).thenAnswer((_) async => r);

  Future<void> tapOption(WidgetTester tester, int i) async {
    final option = find.byType(QuizOptionButton).at(i);
    await tester.ensureVisible(option);
    await tester.pump();
    await tester.tap(option);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('canlı tur: şık seçilince sunucu denetler; doğru şık ve açıklama gösterilir', (tester) async {
    live();
    when(() => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language'))).thenAnswer((_) async => Success(tour()));
    checkWith(const Success(QuizCheck(correct: false, correctOptionId: 'sik-0-c', explanation: 'Bursa bilgisi.')));
    await pumpDiscoverScreen(tester, const BursaQuizView());
    await tester.pump();
    expect(find.text('Bursa sorusu 0?'), findsOneWidget);
    expect(find.text('Soru 1 / 3'), findsOneWidget);
    await tapOption(tester, 0);
    verify(() => repo.checkQuizAnswer(tourId: 'tur-1', questionId: 'soru-0', optionId: 'sik-0-a')).called(1);
    expect(find.text('Doğru cevap: Şık c. Bursa bilgisi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink()); // sayaçlar durur
  });

  testWidgets('canlı tur: denetim hatasında "Yeniden gönder" aynı şıkla; tur düşünce "Yeni tur"', (tester) async {
    live();
    when(() => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language'))).thenAnswer((_) async => Success(tour()));
    checkWith(const Failure(NetworkException()));
    await pumpDiscoverScreen(tester, const BursaQuizView());
    await tester.pump();
    await tapOption(tester, 1);
    expect(find.text('Yeniden gönder'), findsOneWidget);
    checkWith(const Failure(ValidationException(code: 'icerik.bilgi_yarismasi_tur_bitti')));
    await tester.ensureVisible(find.text('Yeniden gönder'));
    await tester.tap(find.text('Yeniden gönder'));
    await tester.pump();
    await tester.pump();
    verify(() => repo.checkQuizAnswer(tourId: 'tur-1', questionId: 'soru-0', optionId: 'sik-0-b')).called(2);
    expect(find.text('Yeni tur'), findsOneWidget);
    await tester.ensureVisible(find.text('Yeni tur'));
    await tester.tap(find.text('Yeni tur'));
    await tester.pump();
    await tester.pump();
    verify(() => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language'))).called(2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink()); // sayaçlar durur
  });

  testWidgets('canlı: günlük tur sınırı mesajı', (tester) async {
    live();
    when(
      () => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language')),
    ).thenAnswer((_) async => const Failure(RateLimitException(code: 'icerik.bilgi_yarismasi_tur_siniri')));
    await pumpDiscoverScreen(tester, const BursaQuizView());
    await tester.pump();
    expect(find.text('Bugünlük tur hakkın doldu. Yarın yeniden oynayabilirsin.'), findsOneWidget);
    expect(find.byType(QuizOptionButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('canlı: havuz boşsa (503) gömülü banka yerine "şu an kapalı"', (tester) async {
    live();
    await pumpDiscoverScreen(tester, const BursaQuizView());
    await tester.pump();
    expect(find.byType(GameClosedScreen), findsOneWidget);
    expect(find.byType(QuizOptionButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final easy in [false, true]) {
    testWidgets('360×640${easy ? ' Kolay Mod' : ''}: soru, cevap ve sonuç taşmadan çizilir', (tester) async {
      await pumpDiscoverScreen(tester, const BursaQuizView(), size: const Size(360, 640), easyMode: easy);
      expect(tester.takeException(), isNull);
      expect(find.byType(QuizOptionButton), findsNWidgets(4));
      expect(find.text('Soru 1 / 10'), findsOneWidget);
      expect(find.text(easy ? 'Kolay Mod: süre sınırı yok' : '15 sn'), findsOneWidget);

      final vm = vmOf(tester);
      for (var i = 0; i < 10; i++) {
        final option = find.byType(QuizOptionButton).at(vm.round.correctSlot);
        await tester.ensureVisible(option);
        await tester.pump();
        await tester.tap(option);
        await tester.pump(const Duration(milliseconds: 400));
        expect(vm.answered, isTrue);
        await tester.scrollUntilVisible(find.byType(QuizFeedback), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byType(QuizFeedback), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(i == 9 ? 'Sonucu gör' : 'Sonraki'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('10 / 10 doğru'), findsOneWidget);
      expect(find.text('Tekrar oyna'), findsOneWidget);
      expect(tester.takeException(), isNull);
      verify(() => repo.finish(GameIds.quiz, any())).called(1);
      // Kutlama animasyonu bitsin.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
