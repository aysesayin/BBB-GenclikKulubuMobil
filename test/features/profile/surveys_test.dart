import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/survey_repository.dart';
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

  group('ekranlar', () {
    setUp(() {
      if (sl.isRegistered<SurveyRepository>()) sl.unregister<SurveyRepository>();
      sl.registerSingleton<SurveyRepository>(repo);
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
  });
}
