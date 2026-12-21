import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'svc_fixtures.dart';

/// Ödemesi tamamlanmayan başvurunun kartı: "iptal" yazmaz, ücret çekilmediğini söyler; program kayıt alıyorsa
/// "Yeniden dene" programın sayfasını açar.
void main() {
  Future<void> pump(WidgetTester tester, Application app) async {
    final vm = ApplicationsViewModel(MockApplicationRepository(), payment: MockPaymentLauncher());
    addTearDown(vm.dispose);
    void none() {}
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: ApplicationCard(app: app, vm: vm, onCancel: none, onWithdrawRequest: none, onPay: none, onToggleTicket: none),
          ),
        ),
        GoRoute(path: '/seans/:id', builder: (_, s) => Scaffold(body: Text('seans ${s.pathParameters['id']}'))),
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
    await tester.pump();
  }

  const half = Application(id: 'y1', title: 'Bayan Günlük Giriş', status: ApplicationStatus.paymentIncomplete, canCancel: false);

  testWidgets('rozet, not ve Yeniden dene', (tester) async {
    await pump(tester, half.copyWith(retryLink: const AppLink(type: 'sessions', id: 'bayan-gunluk')));
    expect(find.text('Ödeme tamamlanmadı'), findsOneWidget);
    expect(find.text('Kayıt oluşmadı, ücret çekilmedi.'), findsOneWidget);
    expect(find.textContaining('ptal'), findsNothing);
    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();
    expect(find.text('seans bayan-gunluk'), findsOneWidget);
  });

  testWidgets('program kayıt almıyorsa düğme yok', (tester) async {
    await pump(tester, half);
    expect(find.text('Ödeme tamamlanmadı'), findsOneWidget);
    expect(find.text('Yeniden dene'), findsNothing);
  });
}
