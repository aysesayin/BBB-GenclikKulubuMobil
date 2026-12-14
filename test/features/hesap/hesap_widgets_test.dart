import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/consent.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/my_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/models/ratings/public_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/consent_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/rating_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/consents/view/consents_view.dart';
import 'package:bbb_genclik_kulubu_app/features/ratings/widgets/ratings_section.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

class _Ratings extends Mock implements RatingRepository {}

class _Consents extends Mock implements ConsentRepository {}

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('tr'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: child,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(RatingTarget.program);
  });

  group('RatingsSection', () {
    late _Ratings repo;

    setUp(() {
      repo = _Ratings();
      if (sl.isRegistered<RatingRepository>()) sl.unregister<RatingRepository>();
      sl.registerSingleton<RatingRepository>(repo);
    });

    tearDown(() => sl.unregister<RatingRepository>());

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: SingleChildScrollView(child: RatingsSection(target: RatingTarget.program, targetId: 'p1')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('ortalama, sayı, anonim yazar ve "Daha fazla göster"', (tester) async {
      when(() => repo.list(any(), any(), page: any(named: 'page'), size: any(named: 'size'))).thenAnswer(
        (_) async => Success(
          RatingPage(
            average: 4.5,
            total: 12,
            items: [
              PublicRating(id: 'd1', score: 5, author: 'Ayşe K.', comment: 'Harika', helpfulCount: 3, createdAt: DateTime(2026, 12, 1)),
              const PublicRating(id: 'd2', score: 4, anonymous: true),
            ],
          ),
        ),
      );
      await pump(tester);
      expect(find.text('Değerlendirmeler'), findsOneWidget);
      expect(find.text('4,5'), findsOneWidget);
      expect(find.text('12 değerlendirme'), findsOneWidget);
      expect(find.text('Ayşe K.'), findsOneWidget);
      expect(find.text('Anonim'), findsOneWidget);
      expect(find.text('Faydalı (3)'), findsOneWidget);
      expect(find.text('Daha fazla göster'), findsOneWidget);
    });

    testWidgets('uç yoksa hiçbir şey çizilmez', (tester) async {
      when(
        () => repo.list(any(), any(), page: any(named: 'page'), size: any(named: 'size')),
      ).thenAnswer((_) async => const Failure(UnavailableException()));
      await pump(tester);
      expect(find.text('Değerlendirmeler'), findsNothing);
    });
  });

  testWidgets('ConsentsView: bekleyen metin işaretlenince "Onayla" açılır', (tester) async {
    final repo = _Consents();
    if (sl.isRegistered<ConsentRepository>()) sl.unregister<ConsentRepository>();
    sl.registerSingleton<ConsentRepository>(repo);
    addTearDown(() => sl.unregister<ConsentRepository>());
    when(() => repo.consents()).thenAnswer(
      (_) async => Success([
        const ConsentStatus(type: ConsentType.kvkk, current: false, textId: 'm1', title: 'KVKK Açık Rıza', content: 'Metin içeriği'),
        ConsentStatus(type: ConsentType.disclosure, current: true, textId: 'm2', title: 'Aydınlatma', approvedAt: DateTime(2026, 3, 4)),
      ]),
    );
    await tester.pumpWidget(_app(const ConsentsView()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Metin içeriği'), findsOneWidget);
    expect(find.text('Aydınlatma'), findsOneWidget);
    AppButton button() => tester.widget<AppButton>(find.widgetWithText(AppButton, 'Onayla'));
    expect(button().onPressed, isNull, reason: 'okundu işaretlenmeden onaylanamaz');
    await tester.tap(find.text('KVKK Açık Rıza metnini okudum, onaylıyorum'));
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });
}
