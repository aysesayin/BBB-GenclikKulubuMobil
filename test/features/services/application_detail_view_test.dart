import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view/application_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

const _app = Application(id: 'k1', title: 'Yüzme', status: ApplicationStatus.approved, sourceId: 'p1', paid: true);

/// İstek başarılıysa ayrıntı yeniden yüklenir; yükleme sürerken isteği başlatan satır ağaçtan düşer. Sonuç bildirimi
/// yine de gösterilmeli.
void main() {
  late MockApplicationRepository repo;
  late Duration reload;

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() {
    repo = MockApplicationRepository();
    reload = Duration.zero;
    when(() => repo.attendance('k1')).thenAnswer((_) async {
      await Future<void>.delayed(reload);
      return Success([AttendanceRecord(lessonId: 'd1', date: DateTime(2026, 12), status: AttendanceStatus.absent, makeUpAllowed: true)]);
    });
    when(() => repo.makeUpRequests()).thenAnswer((_) async => const Success(<MakeUpRequest>[]));
    when(() => repo.refundRequests()).thenAnswer((_) async => const Success(<RefundRequest>[]));
    when(() => repo.remainingQuota('p1')).thenAnswer((_) async => const Success(<RemainingQuota>[]));
    when(() => repo.consents('k1')).thenAnswer((_) async => const Success(<AcceptedConsent>[]));
    sl.registerSingleton<ApplicationRepository>(repo);
    addTearDown(sl.reset);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const ApplicationDetailView(app: _app),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('iade: "İade iste" yok (iade iptal talebiyle istenir); var olan iade talebi listelenir', (tester) async {
    when(() => repo.refundRequests()).thenAnswer(
      (_) async => const Success([RefundRequest(registrationId: 'k1', status: RequestStatus.pending, couponCode: 'K-77')]),
    );
    await pump(tester);

    expect(find.text('İade iste'), findsNothing);
    expect(find.textContaining('K-77'), findsOneWidget);
  });

  testWidgets('iade tutarı: karar verilmeden ve rette gösterilmez, onaylanınca onaylanan tutar (site iadeTutari)', (tester) async {
    when(() => repo.refundRequests()).thenAnswer(
      (_) async => const Success([
        RefundRequest(registrationId: 'k1', status: RequestStatus.pending, requested: 450),
        RefundRequest(registrationId: 'k1', status: RequestStatus.rejected, requested: 320),
        RefundRequest(registrationId: 'k1', status: RequestStatus.completed, requested: 200, approved: 150),
      ]),
    );
    await pump(tester);

    expect(find.textContaining('450'), findsNothing);
    expect(find.textContaining('320'), findsNothing);
    expect(find.textContaining('150'), findsOneWidget);
  });

  test('iade tutarı: TALEP, ONAY_BEKLIYOR, RED → yok; ONAYLANDI → istenen (onaylanan yoksa)', () {
    for (final s in [RequestStatus.requested, RequestStatus.pending, RequestStatus.rejected]) {
      expect(RefundRequest(registrationId: 'k', status: s, requested: 100).shownAmount, isNull, reason: '$s');
    }
    expect(const RefundRequest(registrationId: 'k', status: RequestStatus.approved, requested: 100).shownAmount, 100);
  });

  testWidgets('telafi: yeniden yükleme uzun sürse de "alındı" bildirimi gösterilir', (tester) async {
    when(
      () => repo.requestMakeUp('k1', lessonId: 'd1', reason: MakeUpReason.excuse, note: any(named: 'note')),
    ).thenAnswer((_) async {
      reload = const Duration(seconds: 2);
      return const Success<void>(null);
    });
    await pump(tester);

    await tester.tap(find.text('Telafi iste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gönder'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('Telafi talebin alındı.'), findsOneWidget);
  });
}
