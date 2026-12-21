import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/app_login_reporter.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view_model/buan_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/view_model/support_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../profile/helpers.dart';
import '../services/svc_fixtures.dart';

const _child = ChildAccess(isChild: true, permissions: {ChildPermission.buan, ChildPermission.game});

/// B1 izleri (B2 ile): başvurular salt okunur, destek sayfası yalnız SSS + yasal metin, çocukta davet/anket görevi yok,
/// BUAN izni kapalıyken arka plan BU'AN isteği yok.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('(c) Başvurularım çocukta salt okunur', () {
    test('VM: teklif ve iade listeleri istenmez', () async {
      final repo = MockApplicationRepository();
      when(() => repo.list()).thenAnswer((_) async => const Success(<Application>[]));
      final vm = ApplicationsViewModel(repo, payment: MockPaymentLauncher(), readOnly: true);
      addTearDown(vm.dispose);
      await vm.load();
      verify(() => repo.list()).called(1);
      verifyNever(() => repo.offers());
      verifyNever(() => repo.refundRequests());
    });

    Future<void> pumpCard(WidgetTester tester, Application app, {required bool readOnly}) async {
      final vm = ApplicationsViewModel(MockApplicationRepository(), payment: MockPaymentLauncher(), readOnly: readOnly);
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

    const pending = Application(
      id: 'k1',
      title: 'Yüzme Kursu',
      status: ApplicationStatus.pendingPayment,
      canCancel: true,
    );

    testWidgets('kartta ödeme ve iptal yok (yetişkinde var)', (tester) async {
      await pumpCard(tester, pending, readOnly: false);
      expect(find.text('Ödemeyi tamamla'), findsOneWidget);
      expect(find.text('İptal'), findsOneWidget);
      await pumpCard(tester, pending, readOnly: true);
      expect(find.text('Ödemeyi tamamla'), findsNothing);
      expect(find.text('İptal'), findsNothing);
    });
  });

  group('(d) Destek: çocukta yalnız SSS ve yasal metinler', () {
    test('talep listesi ve konular istenmez', () async {
      final support = MockSupportRepository();
      when(support.faq).thenAnswer((_) async => const Success([FaqItem(id: 'f', question: 'Soru?', answer: 'Cevap.')]));
      final vm = SupportViewModel(support, MockProfileRepository(), legalOnly: true);
      addTearDown(vm.dispose);
      await vm.load();
      expect(vm.state.dataOrNull?.faq, hasLength(1));
      expect(vm.state.dataOrNull?.tickets, isEmpty);
      verifyNever(support.tickets);
      verifyNever(support.categories);
    });
  });

  group('(e) BU\'AN görevleri: çocukta davet ve anket yok', () {
    BuanTask task(BuanTaskType type) => BuanTask(id: type.name, type: type, title: type.name, points: 10);

    test('yetişkinde hepsi, çocukta davet/anket ve kapalı yollu görev gizli', () {
      for (final t in BuanTaskType.values) {
        expect(BuanViewModel.visibleFor(ChildAccess.adult, task(t)), isTrue, reason: t.name);
      }
      expect(BuanViewModel.visibleFor(_child, task(BuanTaskType.invite)), isFalse);
      expect(BuanViewModel.visibleFor(_child, task(BuanTaskType.survey)), isFalse);
      expect(BuanViewModel.visibleFor(_child, task(BuanTaskType.watch)), isTrue);
      expect(BuanViewModel.visibleFor(_child, task(BuanTaskType.steps)), isTrue);
      expect(BuanViewModel.visibleFor(_child, task(BuanTaskType.qr)), isTrue);
    });
  });

  group('(f) BUAN izni kapalıyken arka plan BU\'AN isteği yok', () {
    test('uygulama girişi: izin kapalıyken gönderilmez, izin açılınca (erişim değişince) gönderilir', () async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final cache = await CacheStore.create();
      final session = SessionController(secure: SecureStorage(), cache: cache);
      await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
      final gate = ValueNotifier(false);
      addTearDown(gate.dispose);
      var sent = 0;
      final reporter = BuanAppLoginReporter(
        session: session,
        cache: cache,
        send: () async {
          sent++;
          return const Success(10);
        },
        clock: () => DateTime(2026, 12, 21, 9),
        allowed: () => gate.value,
        allowedChanges: gate,
      )..start();
      addTearDown(reporter.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(sent, 0);
      gate.value = true;
      await Future<void>.delayed(Duration.zero);
      expect(sent, 1);
    });
  });
}
