import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/survey_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/surveys/view/survey_form_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/surveys/view/surveys_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/surveys/view_model/survey_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/surveys/view_model/surveys_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

class _MockSurveyRepository extends Mock implements SurveyRepository {}

class _MockBuanRepository extends Mock implements BuanRepository {}

/// ANKET görevleri: şablona bağlı yapılabilir (iki kural aynı şablonda), bitmiş, koşulsuz.
const _surveyTasks = [
  BuanTaskGroup(
    id: 'g',
    title: 'Görevler',
    tasks: [
      BuanTask(id: 'A1', type: BuanTaskType.survey, title: 'Anket', points: 20, automatic: true, surveyTemplateId: '7'),
      BuanTask(id: 'A2', type: BuanTaskType.survey, title: 'Anket 2', points: 5, automatic: true, surveyTemplateId: '7'),
      BuanTask(id: 'A3', type: BuanTaskType.survey, title: 'Bitti', points: 30, automatic: true, surveyTemplateId: '8', status: BuanTaskStatus.done),
      BuanTask(id: 'A4', type: BuanTaskType.survey, title: 'Koşulsuz', points: 15, automatic: true),
      BuanTask(id: 'D1', type: BuanTaskType.declare, title: 'Beyan', points: 50, surveyTemplateId: '9'),
    ],
  ),
];

final _form = SurveyForm(
  id: 'g-1',
  title: 'Memnuniyet Anketi',
  description: 'Görüşleriniz hizmetlerimizi geliştirmemize yardımcı olur.',
  programName: 'Yetişkin Yüzme Kursu',
  deadline: DateTime(2026, 12, 16),
  questions: const [
    SurveyQuestion(id: 's1', text: 'Genel olarak ne kadar memnun kaldınız?', type: SurveyQuestionType.rating, mandatory: true),
    SurveyQuestion(id: 's2', text: 'En çok neyi geliştirelim?', type: SurveyQuestionType.choice, options: ['Saatler', 'Tesis']),
    SurveyQuestion(id: 's3', text: 'Tekrar katılır mısınız?', type: SurveyQuestionType.yesNo, mandatory: true),
    SurveyQuestion(id: 's4', text: 'Görüş ve önerileriniz', type: SurveyQuestionType.text),
  ],
);

void main() {
  late _MockSurveyRepository repo;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(<SurveyAnswer>[]);
  });

  setUp(() => repo = _MockSurveyRepository());

  group('SurveyFormViewModel', () {
    test('zorunlular dolmadan gönderilmez; yalnız doldurulan sorular kırpılarak gider', () async {
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(null));
      final vm = SurveyFormViewModel(repo, 'g-1');
      await vm.load();
      expect(vm.missingRequired, 2);
      expect(vm.canSubmit, isFalse);
      expect(await vm.submit(), isFalse);
      verifyNever(() => repo.submit(any(), any()));

      final q = _form.questions;
      vm
        ..setRating(q[0], 9) // 1–5 aralığına çekilir
        ..setText(q[2], SurveyAnswer.no)
        ..setText(q[3], '   '); // boş metin yanıt sayılmaz
      expect(vm.missingRequired, 0);
      vm.setText(q[3], '  Saatler erken olsun  ');
      expect(await vm.submit(), isTrue);
      final sent = verify(() => repo.submit('g-1', captureAny())).captured.single as List<SurveyAnswer>;
      expect(sent, const [
        SurveyAnswer(questionId: 's1', rating: 5),
        SurveyAnswer(questionId: 's3', text: 'HAYIR'),
        SurveyAnswer(questionId: 's4', text: 'Saatler erken olsun'),
      ]);
    });

    test('sunucu hatası formda kalır; yeni seçim hatayı temizler', () async {
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Failure(ValidationException(code: 'anket.suresi_doldu')));
      final vm = SurveyFormViewModel(repo, 'g-1');
      await vm.load();
      vm
        ..setRating(_form.questions[0], 3)
        ..setText(_form.questions[2], SurveyAnswer.yes);
      expect(await vm.submit(), isFalse);
      expect(vm.error, isA<ValidationException>());
      expect(vm.sending, isFalse);
      vm.setRating(_form.questions[0], 4);
      expect(vm.error, isNull);
    });

    test('şablon kimliğiyle açılan anket genel anketlerde yoksa liste açılır; program anketi ve ağ hatası öyle değil', () async {
      when(() => repo.form(any())).thenAnswer((_) async => const Failure(NotFoundException(code: 'anket.bulunamadi')));
      final template = SurveyFormViewModel(repo, 'genel-0193b2c4');
      await template.load();
      expect(template.showListInstead, isTrue);

      final program = SurveyFormViewModel(repo, 'g-9');
      await program.load();
      expect(program.showListInstead, isFalse, reason: 'program anketinde hata ekranı kalır');

      when(() => repo.form(any())).thenAnswer((_) async => const Failure(NetworkException()));
      final offline = SurveyFormViewModel(repo, 'genel-0193b2c4');
      await offline.load();
      expect(offline.showListInstead, isFalse, reason: 'ağ hatasında yeniden denenebilir');
    });

    test('yanıtlanamayan form gönderilemez', () async {
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form.copyWith(answerable: false)));
      final vm = SurveyFormViewModel(repo, 'g-1');
      await vm.load();
      vm
        ..setRating(_form.questions[0], 5)
        ..setText(_form.questions[2], SurveyAnswer.yes);
      expect(vm.canSubmit, isFalse);
    });
  });

  test('SurveysViewModel: boş liste → boş durum; yanıtlanan işaretlenir', () async {
    when(() => repo.pending()).thenAnswer((_) async => const Success(<SurveySummary>[]));
    final vm = SurveysViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewEmpty>());
    vm.markAnswered('g-1');
    expect(vm.isAnswered('g-1'), isTrue);
  });

  group('BU\'AN ödüllü anket', () {
    test('rozet yalnız şablona bağlı yapılabilir ANKET görevinden (toplam); bitmiş, koşulsuz ve program anketi rozetsiz', () async {
      final buan = _MockBuanRepository();
      when(buan.tasks).thenAnswer((_) async => const Success(_surveyTasks));
      when(() => repo.pending()).thenAnswer(
        (_) async => const Success([
          SurveySummary(id: 'genel-7', general: true, title: 'Gençlik anketi'),
          SurveySummary(id: 'genel-8', general: true, title: 'Bitmiş'),
          SurveySummary(id: 'genel-9', general: true, title: 'Beyanlı'),
          SurveySummary(id: 'g-1', programName: 'Kurs'),
          SurveySummary(id: 'genel-7b', general: true, answered: true),
        ]),
      );
      final vm = SurveysViewModel(repo, buan: buan);
      await vm.load();
      final [s7, s8, s9, program, answered] = vm.state.dataOrNull!;
      expect(vm.rewardOf(s7), 25);
      expect(vm.rewardOf(s8), isNull);
      expect(vm.rewardOf(s9), isNull, reason: 'ANKET olmayan görev sayılmaz');
      expect(vm.rewardOf(program), isNull);
      expect(vm.rewardOf(answered), isNull);
      vm.markAnswered('genel-7');
      expect(vm.rewardOf(s7), isNull, reason: 'yanıtlanınca rozet kalkar');
    });

    test('görevler okunamazsa rozet yok, liste yine açılır', () async {
      final buan = _MockBuanRepository();
      when(buan.tasks).thenAnswer((_) async => const Failure(NetworkException()));
      when(() => repo.pending()).thenAnswer((_) async => const Success([SurveySummary(id: 'genel-7', general: true)]));
      final vm = SurveysViewModel(repo, buan: buan);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<SurveySummary>>>());
      expect(vm.rewardOf(vm.state.dataOrNull!.single), isNull);
    });

    test('form: kazanım saklanır ve BU\'AN listesi yenilenir; kazanımsızda yenilenmez', () async {
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(SurveyBuanReward(amount: 25, pending: true)));
      final events = BuanTaskEvents.changes.value;
      final vm = SurveyFormViewModel(repo, 'g-1');
      await vm.load();
      vm
        ..setRating(_form.questions[0], 4)
        ..setText(_form.questions[2], SurveyAnswer.yes);
      expect(await vm.submit(), isTrue);
      expect((vm.reward?.amount, vm.reward?.pending), (25, true));
      expect(BuanTaskEvents.changes.value, events + 1);

      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(null));
      final plain = SurveyFormViewModel(repo, 'g-1');
      await plain.load();
      plain
        ..setRating(_form.questions[0], 4)
        ..setText(_form.questions[2], SurveyAnswer.yes);
      expect(await plain.submit(), isTrue);
      expect(plain.reward, isNull);
      expect(BuanTaskEvents.changes.value, events + 1);
    });
  });

  group('ekranlar', () {
    setUp(() {
      if (sl.isRegistered<SurveyRepository>()) sl.unregister<SurveyRepository>();
      sl.registerSingleton<SurveyRepository>(repo);
      if (sl.isRegistered<BuanRepository>()) sl.unregister<BuanRepository>();
    });

    Future<void> settle(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> pump(WidgetTester tester, {String initial = Routes.surveys}) async {
      tester.view.physicalSize = const Size(393, 852) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(
            path: Routes.surveys,
            builder: (_, _) => const SurveysView(),
            routes: [GoRoute(path: ':id', builder: (_, s) => SurveyFormView(id: s.pathParameters['id']!))],
          ),
          GoRoute(path: Routes.applications, builder: (_, _) => const Scaffold(body: Text('Başvurularım sayfası'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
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
      );
      await settle(tester);
    }

    testWidgets('liste → form → gönder → listede "Yanıtlandı" ve teşekkür notu', (tester) async {
      when(() => repo.pending()).thenAnswer(
        (_) async => Success([
          SurveySummary(id: 'g-1', programName: 'Yetişkin Yüzme Kursu', deadline: DateTime(2026, 12, 16)),
          const SurveySummary(id: 'g-2'),
        ]),
      );
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(null));
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Yetişkin Yüzme Kursu'), findsOneWidget);
      expect(find.text('Program anketi'), findsOneWidget, reason: 'program silinmişse');
      expect(find.text('Son gün 16 Aralık'), findsOneWidget);

      await tester.tap(find.text('Yanıtla').first);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Memnuniyet Anketi'), findsOneWidget);
      expect(find.text('2 zorunlu soru kaldı'), findsOneWidget);

      await tester.tap(find.text('4'));
      await tester.pump();
      expect(find.text('1 zorunlu soru kaldı'), findsOneWidget);
      await tester.ensureVisible(find.text('Evet'));
      await tester.tap(find.text('Evet'));
      await tester.pump();
      expect(find.text('Gönder'), findsOneWidget);

      await tester.tap(find.text('Gönder'));
      await settle(tester);
      final sent = verify(() => repo.submit('g-1', captureAny())).captured.single as List<SurveyAnswer>;
      expect(sent, const [SurveyAnswer(questionId: 's1', rating: 4), SurveyAnswer(questionId: 's3', text: 'EVET')]);
      expect(find.text('Yanıtlandı'), findsOneWidget);
      expect(find.text('Teşekkürler, yanıtın kaydedildi.'), findsOneWidget);
      expect(find.text('Yanıtla'), findsOneWidget, reason: 'diğer anket hâlâ yanıtlanabilir');
    });

    testWidgets('boş liste: "Yanıtlanacak anket yok" ve Başvurularım\'a geçiş', (tester) async {
      when(() => repo.pending()).thenAnswer((_) async => const Success(<SurveySummary>[]));
      await pump(tester);
      expect(find.text('Yanıtlanacak anket yok'), findsOneWidget);
      await tester.tap(find.text('Başvurularım'));
      await settle(tester);
      expect(find.text('Başvurularım sayfası'), findsOneWidget);
    });

    // Uygulamadaki gibi: Anketler kök navigator'da tam ekran, Başvurularım Profil sekmesinin içinde. Tam ekran sayfadan
    // sekme içi sayfayı `push` etmek kök yığına sekme kabuğunun ikinci kopyasını (aynı sayfa anahtarıyla) koyuyordu:
    // navigator.dart `!keyReservation.contains(key)` assert'i.
    testWidgets('boş liste: Başvurularım sekme içinde açılır, kabuk ikinci kez kurulmaz', (tester) async {
      when(() => repo.pending()).thenAnswer((_) async => const Success(<SurveySummary>[]));
      final root = GlobalKey<NavigatorState>();
      final router = GoRouter(
        navigatorKey: root,
        initialLocation: Routes.surveys,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => shell,
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/profil',
                    builder: (_, _) => const Scaffold(body: Text('Profil')),
                    routes: [
                      GoRoute(path: 'basvurularim', builder: (_, _) => const Scaffold(body: Text('Başvurularım sayfası'))),
                      GoRoute(parentNavigatorKey: root, path: 'anketler', builder: (_, _) => const SurveysView()),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      tester.view.physicalSize = const Size(393, 852) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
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
      );
      await settle(tester);
      expect(find.text('Yanıtlanacak anket yok'), findsOneWidget);
      await tester.tap(find.text('Başvurularım'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Başvurularım sayfası'), findsOneWidget);
      expect(find.byType(SurveysView), findsNothing);
      expect(router.routerDelegate.currentConfiguration.uri.path, Routes.applications);
    });

    testWidgets('yanıtlanamayan anket: not gösterilir, gönder düğmesi yok', (tester) async {
      // Bağlantıyla doğrudan forma gelince altında liste de kurulur (geri → Anketler).
      when(() => repo.pending()).thenAnswer((_) async => const Success(<SurveySummary>[]));
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form.copyWith(answerable: false)));
      await pump(tester, initial: Routes.survey('g-1'));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('artık yanıtlanamıyor'), findsOneWidget);
      expect(find.text('Gönder'), findsNothing);
      expect(find.textContaining('zorunlu soru kaldı'), findsNothing);
    });
      testWidgets('BU\'AN ödüllü anket: listede "+N BUAN" rozeti; gönderince "24 saat içinde hesabına yüklenecek"', (tester) async {
      final buan = _MockBuanRepository();
      when(buan.tasks).thenAnswer((_) async => const Success(_surveyTasks));
      sl.registerSingleton<BuanRepository>(buan);
      addTearDown(() => sl.unregister<BuanRepository>());
      when(() => repo.pending()).thenAnswer(
        (_) async => const Success([SurveySummary(id: 'genel-7', general: true, title: 'Gençlik anketi'), SurveySummary(id: 'g-2')]),
      );
      when(() => repo.form('genel-7')).thenAnswer((_) async => Success(_form.copyWith(id: 'genel-7')));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(SurveyBuanReward(amount: 25)));
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('+25 BUAN'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Yanıtlarsan 25 BUAN')), findsOneWidget);

      await tester.tap(find.text('Yanıtla').first);
      await settle(tester);
      await tester.tap(find.text('4'));
      await tester.pump();
      await tester.ensureVisible(find.text('Evet'));
      await tester.tap(find.text('Evet'));
      await tester.pump();
      await tester.tap(find.text('Gönder'));
      await settle(tester);
      expect(find.text('+25 BUAN · 24 saat içinde hesabına yüklenecek'), findsOneWidget);
      expect(find.text('Teşekkürler, yanıtın kaydedildi.'), findsNothing);
      expect(find.text('Yanıtlandı'), findsOneWidget);
      expect(find.text('+25 BUAN'), findsNothing, reason: 'yanıtlanan anketin rozeti kalkar');
      semantics.dispose();
    });

    group('şablonlu ANKET görevi genel anketlerde olmayan şablonu açarsa anket listesi açılır (§6.4)', () {
      var returned = 0;
      setUp(() {
        returned = 0;
        when(() => repo.pending()).thenAnswer((_) async => const Success([SurveySummary(id: 'g-2', programName: 'Yüzme Kursu')]));
        when(() => repo.form('genel-p1')).thenAnswer((_) async => const Failure(NotFoundException(code: 'anket.bulunamadi')));
      });

      GoRouter router(String initial) => GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(
            path: '/gorev',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  await context.push(Routes.survey('genel-p1'));
                  returned++;
                },
                child: const Text('Anketi doldur'),
              ),
            ),
          ),
          GoRoute(
            path: Routes.surveys,
            builder: (_, _) => const SurveysView(),
            routes: [GoRoute(path: ':id', builder: (_, s) => SurveyFormView(id: s.pathParameters['id']!))],
          ),
        ],
      );

      Future<void> start(WidgetTester tester, GoRouter r) async {
        tester.view.physicalSize = const Size(393, 852) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        addTearDown(r.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: r,
          ),
        );
        await settle(tester);
      }

      testWidgets('görev detayından itilerek: form sayfası listeyle değişir, geri görev sayfasına döner', (tester) async {
        final r = router('/gorev');
        await start(tester, r);
        await tester.tap(find.text('Anketi doldur'));
        await settle(tester);
        await settle(tester);
        verify(() => repo.form('genel-p1')).called(1);
        expect(find.byType(SurveyFormView), findsNothing);
        expect(find.byType(SurveysView), findsOneWidget);
        expect(find.text('Yüzme Kursu'), findsOneWidget);
        expect(find.byType(ErrorStateView), findsNothing);
        expect(returned, 0);
        r.pop();
        await settle(tester);
        expect(find.text('Anketi doldur'), findsOneWidget, reason: 'liste formun yerini aldı');
        expect(returned, 1, reason: 'iten sayfa dönüşü öğrenir (görev detayı görevi yeniler)');
      });

      testWidgets('bağlantıyla açıldıysa listeye gidilir (liste iki kez açılmaz)', (tester) async {
        final r = router(Routes.survey('genel-p1'));
        await start(tester, r);
        await settle(tester);
        expect(find.byType(SurveyFormView), findsNothing);
        expect(find.byType(SurveysView), findsOneWidget);
        expect(r.routerDelegate.currentConfiguration.uri.path, Routes.surveys);
        expect(r.canPop(), isFalse);
      });
    });

    testWidgets('onaya düşen kazanım: "incelemede" yazar, "+N" kutlaması yok', (tester) async {
      when(() => repo.pending()).thenAnswer((_) async => const Success(<SurveySummary>[]));
      when(() => repo.form('g-1')).thenAnswer((_) async => Success(_form));
      when(() => repo.submit(any(), any())).thenAnswer((_) async => const Success(SurveyBuanReward(amount: 40, pending: true)));
      await pump(tester);
      await pump(tester, initial: Routes.survey('g-1'));
      await tester.tap(find.text('4'));
      await tester.pump();
      await tester.ensureVisible(find.text('Evet'));
      await tester.tap(find.text('Evet'));
      await tester.pump();
      await tester.tap(find.text('Gönder'));
      await settle(tester);
      expect(find.text('Yanıtın alındı · 40 BUAN incelemede'), findsOneWidget);
      expect(find.textContaining('+40'), findsNothing);
    });
  });
}
