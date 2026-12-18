import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view/applications_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'svc_fixtures.dart';

/// Başvurularım açıkken gelen bağlantı (`?durum=iptal-iade`) aynı sayfayı yeniden kullanır (go_router sayfa anahtarı
/// sorguyu içermez): yeni sekme yine de açılmalı.
void main() {
  late MockApplicationRepository repo;

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() {
    repo = MockApplicationRepository();
    when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => const Success(<Application>[]));
    when(() => repo.offers()).thenAnswer((_) async => const Success(<WaitlistOffer>[]));
    when(() => repo.refundRequests()).thenAnswer((_) async => const Success(<RefundRequest>[]));
    sl
      ..registerSingleton<ApplicationRepository>(repo)
      ..registerSingleton<PaymentLauncher>(MockPaymentLauncher());
    addTearDown(sl.reset);
  });

  // Boş liste ekranında sürekli oynayan çizim var: pumpAndSettle bitmez, birkaç kare yeter.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('açık sayfada bağlantı başka sekme isterse o sekmeye geçer', (tester) async {
    final tab = ValueNotifier(ApplicationsTab.active);
    addTearDown(tab.dispose);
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
        home: ValueListenableBuilder(valueListenable: tab, builder: (_, t, _) => ApplicationsView(initialTab: t)),
      ),
    );
    await settle(tester);
    ApplicationsViewModel vm() => Provider.of<ApplicationsViewModel>(tester.element(find.byType(Scaffold).first), listen: false);
    final first = vm();
    expect(first.tab, ApplicationsTab.active);

    tab.value = ApplicationsTab.cancelRefund;
    await settle(tester);

    expect(identical(vm(), first), isTrue, reason: 'görünüm modeli yeniden kurulmaz');
    expect(vm().tab, ApplicationsTab.cancelRefund);
    // Bağlantı yeni bir olay bildirir (ör. iptal onaylandı): liste de tazelenir.
    verify(() => repo.list()).called(2);
  });
}
