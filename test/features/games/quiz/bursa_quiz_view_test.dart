import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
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
    when(
      () => repo.quizQuestions(
        count: any(named: 'count'),
        language: any(named: 'language'),
      ),
    ).thenAnswer((_) async => const Success([]));
    await sl.reset();
    sl.registerSingleton<GamesRepository>(repo);
  });
  tearDown(sl.reset);

  BursaQuizViewModel vmOf(WidgetTester tester) => Provider.of<BursaQuizViewModel>(tester.element(find.byType(QuizOptionButton).first), listen: false);

  testWidgets('canlı: sunucu soru vermezse gömülü banka yerine "şu an kapalı"', (tester) async {
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = ApiBackend.mock);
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
