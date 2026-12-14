// Cevapla Kazan ekranı (canlı akış, sözleşme §6.10): soru soru gösterim, sayaç, cevapta doğru/yanlış + doğru şık +
// açıklama, sonda sunucunun sonucu (geçti → kazanılan BUAN ve kalan hak; geçmedi → hak kullanılmadı, yeniden dene).
// Yarışma görevi yoksa ("uç yok") sayfa açık durmaz; hiçbir hâlde "Yakında" yazmaz. Ekran okuyucu ve Kolay Mod'da süre
// iki katı; Kolay Mod'da şıklar alt alta.
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/quiz.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/quiz/view/quiz_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/quiz/widgets/quiz_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements QuizRepository {}

const _quiz = Quiz(
  id: 'bilgi-yarismasi',
  title: 'Bursa bilgi turu',
  reward: 15,
  timeLimitSec: 20,
  weeklyLimit: 2,
  remainingThisWeek: 2,
  maxAnswerSec: 42,
  passThreshold: 1,
  questions: [
    QuizQuestion(
      id: 'k7Qx2',
      text: "Bursa'nın plaka kodu kaçtır?",
      options: [QuizOption(id: '0', label: '34'), QuizOption(id: '1', label: '16'), QuizOption(id: '2', label: '35'), QuizOption(id: '3', label: '06')],
    ),
    QuizQuestion(
      id: 'p2Lm9',
      text: 'Osmanlı’nın ilk başkenti?',
      options: [QuizOption(id: '0', label: 'Bursa'), QuizOption(id: '1', label: 'Edirne'), QuizOption(id: '2', label: 'İznik'), QuizOption(id: '3', label: 'Söğüt')],
    ),
  ],
);

void main() {
  late _Repo repo;
  late UiPrefsController prefs;

  Widget app(Widget child, {bool screenReader = false, bool easy = false}) => ChangeNotifierProvider<UiPrefsController>.value(
    value: prefs,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(accessibleNavigation: screenReader), child: child!),
      home: child,
    ),
  );

  Future<void> pump(WidgetTester tester, Widget view, {bool screenReader = false, bool easy = false}) async {
    await prefs.setEasyMode(easy);
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(view, screenReader: screenReader, easy: easy));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> clear(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  void answerWith(QuizAnswerResult Function(String? option) r) => when(
    () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
  ).thenAnswer((i) async => Success(r(i.namedArguments[#optionId] as String?)));

  setUpAll(() async {
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
  });

  setUp(() {
    repo = _Repo();
    sl.allowReassignment = true;
    sl.registerSingleton<QuizRepository>(repo);
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(_quiz));
    answerWith(
      (o) => o == '1'
          ? const QuizAnswerResult(correctOptionId: '1', correct: true, explanation: "Bursa'nın plaka kodu 16'dır.")
          : const QuizAnswerResult(correctOptionId: '0', correct: false),
    );
  });

  tearDown(sl.reset);

  testWidgets('soru soru: doğru cevapta açıklama (puan bandı yok), yanlışta doğru şık; geçti → BUAN ve kalan hak', (tester) async {
    when(() => repo.complete(any())).thenAnswer(
      (_) async => const Success(QuizResult(correct: 1, total: 2, passThreshold: 1, passed: true, awarded: 15)),
    );
    await pump(tester, const QuizView(taskId: 'bilgi-yarismasi'));
    verify(() => repo.active(taskId: 'bilgi-yarismasi')).called(1);
    expect(find.text('Bursa bilgi turu · Soru 1 / 2'), findsOneWidget);
    expect(find.text('Geçmek için 1 doğru'), findsOneWidget);
    expect(tester.widget<QuizTimerBar>(find.byType(QuizTimerBar)).seconds, 20);
    expect(find.byType(QuizOptionButton), findsNWidgets(4));

    await tester.tap(find.text('16'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("Doğru! Bursa'nın plaka kodu 16'dır."), findsOneWidget);
    expect(find.textContaining('+0'), findsNothing);
    expect(find.byWidgetPredicate((w) => w is AppIcon && w.semanticLabel == 'Doğru'), findsOneWidget);

    await tester.tap(find.text('Sonraki soru'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bursa bilgi turu · Soru 2 / 2'), findsOneWidget);
    await tester.tap(find.text('İznik'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('doğru cevap Bursa'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is AppIcon && w.semanticLabel == 'Yanlış'), findsOneWidget);

    await tester.tap(find.text('Sonuçları gör'));
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => repo.complete('bilgi-yarismasi')).called(1);
    expect(find.text('1 / 2 doğru'), findsOneWidget);
    expect(find.text('+15 BUAN'), findsOneWidget);
    expect(find.text('Geçtin! Geçmek için 1 doğru gerekiyordu.'), findsOneWidget);
    expect(find.text('Bu dönem 1 hakkın daha var.'), findsOneWidget);
    expect(find.text('Yeniden dene'), findsNothing);
    expect(find.textContaining('Yakında'), findsNothing);
    await clear(tester);
  });

  testWidgets('geçmedi → puan yok, "hakkın kullanılmadı"; "Yeniden dene" yeni yarışma başlatır', (tester) async {
    when(() => repo.complete(any())).thenAnswer(
      (_) async => const Success(QuizResult(correct: 0, total: 2, passThreshold: 1, passed: false)),
    );
    await pump(tester, const QuizView());
    await tester.tap(find.text('34'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Sonraki soru'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Edirne'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Sonuçları gör'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('0 / 2 doğru'), findsOneWidget);
    expect(find.textContaining('+15'), findsNothing, reason: 'geçemeyen denemede puan yok');
    expect(find.text('Geçmek için en az 1 doğru gerekiyor. Hakkın kullanılmadı, yeniden deneyebilirsin.'), findsOneWidget);
    await tester.tap(find.text('Yeniden dene'));
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => repo.active(taskId: any(named: 'taskId'))).called(2);
    expect(find.text('Bursa bilgi turu · Soru 1 / 2'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('ekran okuyucu açıkken süre iki katı', (tester) async {
    await pump(tester, const QuizView(), screenReader: true);
    expect(tester.widget<QuizTimerBar>(find.byType(QuizTimerBar)).seconds, 40);
    await clear(tester);
  });

  testWidgets('Kolay Mod: süre iki katı, şıklar alt alta ve yüksek, görsel yok', (tester) async {
    await pump(tester, const QuizView(), easy: true);
    expect(tester.widget<QuizTimerBar>(find.byType(QuizTimerBar)).seconds, 40);
    expect(find.byType(QuizIllustration), findsNothing);
    final first = tester.getRect(find.byType(QuizOptionButton).at(0));
    final second = tester.getRect(find.byType(QuizOptionButton).at(1));
    expect(second.top, greaterThan(first.bottom), reason: 'alt alta');
    expect(first.height, 72);
    expect(tester.takeException(), isNull);
    await clear(tester);
  });

  testWidgets('hak doldu: boş durum yeni hakkın açılacağı anı söyler; yaş kilidi kendi metniyle', (tester) async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer(
      (_) async => Success(
        Quiz(id: 'bilgi-yarismasi', title: 'Bursa bilgi turu', reward: 15, lock: BuanTaskLock.limit, availableAgainAt: DateTime(2026, 12, 14)),
      ),
    );
    await pump(tester, const QuizView());
    expect(find.text('Bu haftaki soruları bitirdin'), findsOneWidget);
    expect(find.text('Yeni hakkın 14 Aralık 00:00 açılıyor.'), findsOneWidget);
    expect(find.textContaining('akında'), findsNothing);
    await clear(tester);

    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer(
      (_) async => const Success(Quiz(id: 'y', title: 'Y', reward: 15, lock: BuanTaskLock.age)),
    );
    await pump(tester, const QuizView());
    expect(find.text('Bu yarışma senin yaş grubuna açık değil'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('başlatma hatası anlamlı metinle: günlük sınır; "Tekrar dene" yeniden başlatır', (tester) async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer(
      (_) async => const Failure(RateLimitException(code: QuizCodes.dailyLimit, serverMessage: 'Too many')),
    );
    await pump(tester, const QuizView());
    expect(find.text('Yarışma açılamadı'), findsOneWidget);
    expect(find.text('Bugünlük yarışma başlatma sınırına ulaştın. Yarın yeniden dene.'), findsOneWidget);
    await tester.tap(find.text('Tekrar dene'));
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => repo.active(taskId: any(named: 'taskId'))).called(2);
    await clear(tester);
  });

  testWidgets('oturum süresi doldu → "Yarışma yarıda kaldı" + "Yeniden başlat"', (tester) async {
    when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer((_) async => const Failure(ValidationException(code: QuizCodes.expired)));
    await pump(tester, const QuizView());
    await tester.tap(find.text('16'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Yarışma yarıda kaldı'), findsOneWidget);
    expect(find.textContaining('Yarışmanın süresi doldu.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Yeniden başlat'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bursa bilgi turu · Soru 1 / 2'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('cevap gönderilemedi: şıklar kilitli, seçim görünür; "Cevabı yeniden gönder" aynı şıkkı gönderir', (tester) async {
    var calls = 0;
    when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer(
      (_) async => ++calls == 1
          ? const Failure(NetworkException())
          : const Success(QuizAnswerResult(correctOptionId: '1', correct: true)),
    );
    await pump(tester, const QuizView());
    await tester.tap(find.text('16'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Cevabın gönderilemedi. Seçimin korunuyor; yeniden gönderebilirsin.'), findsOneWidget);
    expect(find.text('Sonraki soru'), findsNothing);
    expect(find.text('Yarışmayı bitir'), findsNothing, reason: 'yalnız yarışma kapandıysa');
    expect(tester.widget<QuizOptionButton>(find.widgetWithText(QuizOptionButton, '16')).selected, isTrue);
    expect(tester.widgetList<QuizOptionButton>(find.byType(QuizOptionButton)).every((b) => b.onTap == null), isTrue);
    expect(tester.widget<QuizTimerBar>(find.byType(QuizTimerBar)).stopped, isTrue, reason: 'sonuç beklenirken sayaç durur');

    await tester.tap(find.text('34'));
    await tester.pump();
    expect(calls, 1, reason: 'kilitli şık gönderilmez');
    await tester.tap(find.text('Cevabı yeniden gönder'));
    await tester.pump(const Duration(milliseconds: 400));
    verify(() => repo.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: any(named: 'elapsedMs'))).called(2);
    expect(find.text('Doğru!'), findsOneWidget);
    expect(find.text('Sonraki soru'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('soru zaten başka şıkla kayıtlı (409): nötr not, ilerlenebilir', (tester) async {
    when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer((_) async => const Failure(ConflictException(code: QuizCodes.alreadyAnswered)));
    await pump(tester, const QuizView());
    await tester.tap(find.text('16'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Bu soru zaten cevaplanmış. Sonucunu yarışmanın sonunda görürsün.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Sonraki soru'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bursa bilgi turu · Soru 2 / 2'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('yarışma soru ortasında kapandı (503): "Yarışmayı bitir" sonucu gösterir', (tester) async {
    when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer((_) async => const Failure(MaintenanceException(code: QuizCodes.closed)));
    when(() => repo.complete(any())).thenAnswer(
      (_) async => const Success(QuizResult(correct: 0, total: 2, passThreshold: 1, passed: false)),
    );
    await pump(tester, const QuizView());
    await tester.tap(find.text('16'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Bu soru şu an değerlendirilemiyor.'), findsOneWidget);
    expect(find.text('Cevabı yeniden gönder'), findsOneWidget);
    await tester.tap(find.text('Yarışmayı bitir'));
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => repo.complete('bilgi-yarismasi')).called(1);
    expect(find.text('0 / 2 doğru'), findsOneWidget);
    await clear(tester);
  });

  group('yarışma görevi yok ("uç yok"): sayfa açık durmaz, "Yakında" çizilmez', () {
    GoRouter router(String initial) => GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(onPressed: () => context.push(Routes.quiz), child: const Text('Görevler')),
          ),
        ),
        GoRoute(path: Routes.buan, builder: (_, _) => const Scaffold(body: Text('BUAN sayfası'))),
        GoRoute(path: Routes.quiz, builder: (_, s) => QuizView(taskId: s.uri.queryParameters['gorev'])),
      ],
    );

    Widget routerApp(GoRouter r) => ChangeNotifierProvider<UiPrefsController>.value(
      value: prefs,
      child: MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: r,
      ),
    );

    setUp(() => when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Failure(UnavailableException())));

    testWidgets('itilerek açıldıysa sessizce geri döner', (tester) async {
      final r = router('/');
      addTearDown(r.dispose);
      await tester.pumpWidget(routerApp(r));
      await tester.tap(find.text('Görevler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      verify(() => repo.active()).called(1);
      expect(find.byType(QuizView), findsNothing, reason: 'sayfa kapandı');
      expect(find.text('Görevler'), findsOneWidget);
      expect(find.textContaining('akında'), findsNothing);
      expect(find.byType(ErrorStateView), findsNothing);
    });

    testWidgets('derin bağlantıyla açıldıysa BU\'AN sayfasına gider', (tester) async {
      final r = router('${Routes.quiz}?gorev=bilgi-yarismasi');
      addTearDown(r.dispose);
      await tester.pumpWidget(routerApp(r));
      await tester.pump();
      await tester.pumpAndSettle();
      verify(() => repo.active(taskId: 'bilgi-yarismasi')).called(1);
      expect(find.text('BUAN sayfası'), findsOneWidget);
      expect(find.textContaining('akında'), findsNothing);
    });
  });
}
